"""Pruebas del enrutamiento y aislamiento de conexiones por campus (Issue #26)."""

from collections.abc import Iterator
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from types import SimpleNamespace
from typing import Annotated

import pytest
from fastapi import Depends, FastAPI
from fastapi.testclient import TestClient
from src.core.config import Settings, get_settings
from src.core.sharding import CampusShardMiddleware, ShardingRouter, get_shard_connection
from src.security.auth import create_access_token


def test_router_resuelve_campus_central() -> None:
    settings = Settings(
        shard_central_dsn="postgresql://central",
        shard_sur_dsn="postgresql://sur",
    )
    route = ShardingRouter(settings).route(1)

    assert route.id_campus == 1
    assert route.nombre_campus == "Campus Central"
    assert route.dsn == "postgresql://central"


def test_router_resuelve_campus_sur() -> None:
    settings = Settings(
        shard_central_dsn="postgresql://central",
        shard_sur_dsn="postgresql://sur",
    )
    route = ShardingRouter(settings).route(2)

    assert route.id_campus == 2
    assert route.nombre_campus == "Campus Sur"
    assert route.dsn == "postgresql://sur"


def test_router_rechaza_campus_invalido() -> None:
    router = ShardingRouter(Settings())

    with pytest.raises(ValueError, match="id_campus"):
        router.route(99)


def test_operacion_no_combina_campus_distintos() -> None:
    router = ShardingRouter(Settings())

    assert router.validar_mismo_campus(1, 1) == 1
    assert router.validar_mismo_campus(2, 2) == 2

    with pytest.raises(ValueError, match="no pueden combinar"):
        router.validar_mismo_campus(1, 2)


def _headers(
    role: str,
    campus_token: int | None,
    campus_solicitado: int | None = None,
) -> dict[str, str]:
    """Crea un JWT real y arma las cabeceras de la peticion de prueba."""
    token = create_access_token(
        get_settings(),
        subject=f"test-{role}-{campus_token}",
        role=role,
        campus_id=campus_token,
    )
    headers = {"Authorization": f"Bearer {token}"}
    if campus_solicitado is not None:
        headers["X-Campus-ID"] = str(campus_solicitado)
    return headers


class FakeShardPools:
    """Simula pools independientes y registra el campus atendido por cada hilo."""

    @contextmanager
    def connection(self, id_campus: int) -> Iterator[SimpleNamespace]:
        yield SimpleNamespace(id_campus=id_campus)

    def close(self) -> None:
        return None


@pytest.fixture
def sharding_client() -> Iterator[TestClient]:
    app = FastAPI()
    app.state.sharding_router = ShardingRouter(
        Settings(
            shard_central_dsn="postgresql://central",
            shard_sur_dsn="postgresql://sur",
        )
    )
    app.state.shard_pools = FakeShardPools()
    app.add_middleware(CampusShardMiddleware)

    @app.get("/probe")
    def probe(
        connection: Annotated[SimpleNamespace, Depends(get_shard_connection)],
    ) -> dict[str, int]:
        return {"connection_campus": connection.id_campus}

    with TestClient(app) as client:
        try:
            yield client
        finally:
            app.state.shard_pools.close()


def test_middleware_asigna_el_campus_del_token(sharding_client: TestClient) -> None:
    estudiante = sharding_client.get("/probe", headers=_headers("estudiante", 1))
    coordinador_sur = sharding_client.get(
        "/probe",
        headers=_headers("coordinador", 1, campus_solicitado=2),
    )
    coordinador_sin_campus = sharding_client.get(
        "/probe",
        headers=_headers("coordinador", None, campus_solicitado=2),
    )

    assert estudiante.status_code == 200
    assert estudiante.json() == {"connection_campus": 1}
    assert coordinador_sur.status_code == 200
    assert coordinador_sur.json() == {"connection_campus": 2}
    assert coordinador_sin_campus.status_code == 200
    assert coordinador_sin_campus.json() == {"connection_campus": 2}


def test_middleware_rechaza_campus_sin_token(sharding_client: TestClient) -> None:
    response = sharding_client.get("/probe", headers={"X-Campus-ID": "1"})

    assert response.status_code == 401
    assert response.json()["detail"] == ("Se requiere autenticacion para seleccionar un campus.")


def test_middleware_rechaza_campus_ajeno_para_estudiante(
    sharding_client: TestClient,
) -> None:
    response = sharding_client.get(
        "/probe",
        headers=_headers("estudiante", 1, campus_solicitado=2),
    )

    assert response.status_code == 403
    assert response.json()["detail"] == ("No tienes autorizacion para operar en otro campus.")


def test_middleware_rechaza_campus_invalido(sharding_client: TestClient) -> None:
    response = sharding_client.get(
        "/probe",
        headers=_headers("estudiante", 1, campus_solicitado=9),
    )

    assert response.status_code == 400
    assert response.json()["detail"] == "X-Campus-ID debe ser 1 (Central) o 2 (Sur)."


def test_middleware_rechaza_usuario_sin_campus(sharding_client: TestClient) -> None:
    response = sharding_client.get(
        "/probe",
        headers=_headers("estudiante", None, campus_solicitado=1),
    )

    assert response.status_code == 403
    assert response.json()["detail"] == ("No tienes autorizacion para operar en otro campus.")


def test_peticion_concurrente_no_cruza_las_conexiones_de_campus(
    sharding_client: TestClient,
) -> None:
    campus_solicitados = [1, 2] * 8

    def consultar(id_campus: int) -> tuple[int, int]:
        response = sharding_client.get(
            "/probe",
            headers=_headers("estudiante", id_campus),
        )
        return id_campus, response.json()["connection_campus"]

    with ThreadPoolExecutor(max_workers=8) as executor:
        resultados = list(executor.map(consultar, campus_solicitados))

    assert resultados == [(campus, campus) for campus in campus_solicitados]


def test_sharded_postgres_pools_abre_y_reutiliza_cada_shard(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from src.core import sharding as sharding_module

    class FakePool:
        def __init__(self, conninfo: str, min_size: int, max_size: int, open: bool) -> None:
            self.conninfo = conninfo
            self.open_calls = 0
            self.close_calls = 0
            self.connection_calls = 0

        def open(self, wait: bool) -> None:
            assert wait is False
            self.open_calls += 1

        @contextmanager
        def connection(self) -> Iterator[object]:
            self.connection_calls += 1
            yield SimpleNamespace(conninfo=self.conninfo)

        def close(self) -> None:
            self.close_calls += 1

    monkeypatch.setattr(sharding_module, "ConnectionPool", FakePool)

    settings = Settings(
        shard_central_dsn="postgresql://central",
        shard_sur_dsn="postgresql://sur",
    )
    pools = sharding_module.ShardedPostgresPools(settings, max_size=4)

    with pools.connection(1) as central:
        assert central.conninfo == "postgresql://central"
    with pools.connection(1) as central_reutilizada:
        assert central_reutilizada.conninfo == "postgresql://central"
    with pools.connection(2) as sur:
        assert sur.conninfo == "postgresql://sur"

    central_pool = pools._pools[1]
    sur_pool = pools._pools[2]
    assert central_pool.open_calls == 1
    assert sur_pool.open_calls == 1
    assert central_pool.connection_calls == 2
    assert sur_pool.connection_calls == 1

    pools.close()
    assert central_pool.close_calls == 1
    assert sur_pool.close_calls == 1


def test_sharded_postgres_pools_rechaza_campus_y_sin_pool() -> None:
    from src.core.sharding import ShardedPostgresPools

    pools = ShardedPostgresPools(Settings())

    with pytest.raises(ValueError, match="id_campus debe ser 1"):
        with pools.connection(99):
            pass

    pools.close()
