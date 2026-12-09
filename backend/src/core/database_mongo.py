"""Cliente y adaptador asincrono con PyMongo para MongoDB (auditoria y telemetria)."""

from __future__ import annotations

import hashlib
import logging
from collections import deque
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime
from functools import lru_cache
from threading import Lock
from typing import Any
from urllib.parse import urlparse

from fastapi import BackgroundTasks
from pymongo import MongoClient
from pymongo.database import Database
from pymongo.errors import DuplicateKeyError, PyMongoError

from src.core.config import get_settings
from src.domain.exceptions import ValidacionDominioError
from src.domain.mongo_schemas import (
    MONGO_COLLECTION_SCHEMAS,
    MONGO_INDEX_DEFINITIONS,
    MongoCollectionValidator,
)

logger = logging.getLogger(__name__)


class MongoAsyncClientAdapter:
    """Gestiona persistencia real en MongoDB via PyMongo con emision asincrona no bloqueante."""

    def __init__(
        self,
        mongo_uri: str | None = None,
        cargar_semilla: bool = True,
        usar_mongodb_real: bool | None = None,
    ) -> None:
        settings = get_settings()
        self._mongo_uri = mongo_uri or settings.mongo_uri
        self._database_name = self._extraer_nombre_base(self._mongo_uri)
        self._validador = MongoCollectionValidator()
        self._lock = Lock()
        self._colecciones: dict[str, list[dict[str, Any]]] = {
            nombre: [] for nombre in MONGO_COLLECTION_SCHEMAS
        }
        self._llaves_entregas_memoria: set[tuple[str, str]] = set()
        self._cola_eventos: deque[tuple[str, dict[str, Any]]] = deque()
        self._eventos_descartados: int = 0
        self._executor = ThreadPoolExecutor(max_workers=2, thread_name_prefix="mongo-telemetry")

        self._usar_mongodb_real_solicitado = usar_mongodb_real
        self._client: MongoClient[dict[str, Any]] | None = None
        self._db_real: Database[dict[str, Any]] | None = None
        self._mongo_conectado: bool = False

        # Intenta conectar a MongoDB real salvo que se solicite modo memoria para pruebas aisladas
        if usar_mongodb_real is not False:
            self._conectar_mongodb_real()

        if cargar_semilla:
            self.sembrar_datos_analiticos_iniciales()

    @staticmethod
    def _extraer_nombre_base(uri: str) -> str:
        """Obtiene el nombre de la base de datos desde la URI de MongoDB."""
        parsed = urlparse(uri)
        ruta = (parsed.path or "").lstrip("/")
        return ruta or "esimma_analytics"

    def _conectar_mongodb_real(self) -> bool:
        """Abre conexion PyMongo con timeout corto y valida conectividad con ping."""
        try:
            client: MongoClient[dict[str, Any]] = MongoClient(
                self._mongo_uri,
                serverSelectionTimeoutMS=1000,
                connectTimeoutMS=1000,
                socketTimeoutMS=3000,
            )
            client.admin.command("ping")
            db = client[self._database_name]
            self._asegurar_indices_mongodb(db)
            self._client = client
            self._db_real = db
            self._mongo_conectado = True
            return True
        except PyMongoError as exc:
            logger.warning(
                "MongoDB real no disponible en '%s'; activando respaldo en memoria: %s",
                self._mongo_uri,
                exc,
            )
            self._client = None
            self._db_real = None
            self._mongo_conectado = False
            return False

    @staticmethod
    def _asegurar_indices_mongodb(db: Database[dict[str, Any]]) -> None:
        """Garantiza la existencia de los 9 indices compuestos declarados en el esquema."""
        for coleccion, indices in MONGO_INDEX_DEFINITIONS.items():
            col = db[coleccion]
            for idx in indices:
                try:
                    col.create_index(
                        idx["keys"],
                        name=idx["name"],
                        unique=bool(idx.get("unique", False)),
                    )
                except PyMongoError as exc:
                    logger.warning(
                        "No se pudo asegurar indice %s en %s: %s",
                        idx["name"],
                        coleccion,
                        exc,
                    )

    @property
    def mongo_uri(self) -> str:
        """URI configurada hacia la instancia o Replica Set de MongoDB."""
        return self._mongo_uri

    @property
    def usa_mongodb_real(self) -> bool:
        """Indica si el adaptador opera activamente contra un servidor MongoDB via PyMongo."""
        return self._mongo_conectado and self._db_real is not None

    @property
    def eventos_pendientes_en_cola(self) -> int:
        """Cantidad de eventos pendientes en la cola asincrona."""
        return len(self._cola_eventos)

    @property
    def eventos_descartados(self) -> int:
        """Total de eventos rechazados o con fallo durante emision en segundo plano."""
        return self._eventos_descartados

    def _construir_lote_semilla(self) -> dict[str, list[dict[str, Any]]]:
        """Construye los documentos sinteticos deterministas para las 3 colecciones."""
        departamentos = (
            "Sistemas de Informacion",
            "Ciencias de la Computacion",
            "Redes y Telecomunicaciones",
            "Ingenieria de Software",
            "Matematicas y Fisica",
        )
        materias_catalogo = (
            ("ISC-601", "Sistemas de Informacion", 1, "DOC-1001"),
            ("ISC-602", "Ciencias de la Computacion", 1, "DOC-1002"),
            ("ISC-603", "Ingenieria de Software", 2, "DOC-1003"),
            ("ISC-604", "Redes y Telecomunicaciones", 2, "DOC-1004"),
            ("ISC-605", "Matematicas y Fisica", 1, "DOC-1005"),
            ("ISC-606", "Redes y Telecomunicaciones", 2, "DOC-1006"),
        )

        entregas: list[dict[str, Any]] = []
        for i in range(1, 121):
            clave_mat, depto_mat, id_campus, docente = materias_catalogo[
                (i - 1) % len(materias_catalogo)
            ]
            # Campus Central ~80% a tiempo, Campus Sur ~73% a tiempo
            es_tardia = (i % 5 == 0) if id_campus == 1 else (i % 4 == 0)
            estado = "TARDIA" if es_tardia else "A_TIEMPO"
            calificacion = round(6.5 + ((i * 3) % 35) / 10.0, 2)
            ponderacion = float(15 + ((i % 3) * 5))
            digest = hashlib.sha256(f"entrega_mongo_{i}".encode()).hexdigest()
            # Las entregas tardias siempre ocurren despues de la fecha limite (2026-11-30T23:59:00Z)
            fecha_entrega = (
                f"2026-12-01T00:{(i % 59):02d}:00Z"
                if es_tardia
                else f"2026-11-30T18:{(i % 59):02d}:00Z"
            )

            entregas.append(
                {
                    "id_entrega": f"ENT-MONGO-{i:04d}",
                    "id_tarea": f"TAR-{(i % 20) + 1:03d}",
                    "materia_clave": clave_mat,
                    "departamento": (
                        departamentos[(i - 1) % len(departamentos)]
                        if depto_mat not in departamentos
                        else depto_mat
                    ),
                    "docente_empleado": docente,
                    "alumno_matricula": f"ID{300000 + i:06d}",
                    "id_campus": id_campus,
                    "fecha_limite": "2026-11-30T23:59:00Z",
                    "fecha_entrega": fecha_entrega,
                    "estado_entrega": estado,
                    "ponderacion": ponderacion,
                    "calificacion": calificacion,
                    "hash_sha256": digest,
                }
            )

        pesos_por_hora: dict[int, int] = {
            0: 2,
            1: 1,
            2: 1,
            3: 1,
            4: 1,
            5: 1,
            6: 2,
            7: 4,
            8: 7,
            9: 10,
            10: 14,
            11: 11,
            12: 9,
            13: 10,
            14: 15,
            15: 11,
            16: 9,
            17: 8,
            18: 10,
            19: 12,
            20: 16,
            21: 22,
            22: 30,
            23: 42,
        }
        contador_sesion = 1
        endpoints = (
            "/api/v1/academico/entregas",
            "/api/v1/academico/inscripciones",
            "/api/v1/informacion",
            "/api/v1/pagos",
        )
        plataformas = ("web", "mobile", "desktop")
        telemetria: list[dict[str, Any]] = []
        for hora, repeticiones in pesos_por_hora.items():
            for rep in range(repeticiones):
                id_campus = 1 if (rep % 2 == 0) else 2
                ep = endpoints[(hora + rep) % len(endpoints)]
                metodo = "POST" if "entregas" in ep or "inscripciones" in ep else "GET"
                latencia = round(18.0 + (hora * 1.8) + ((rep % 7) * 3.5), 2)
                status_code = 400 if (rep == repeticiones - 1 and hora >= 22) else 200
                telemetria.append(
                    {
                        "id_sesion": f"SES-{contador_sesion:05d}",
                        "id_usuario": f"ID{300001 + (contador_sesion % 50):06d}",
                        "rol": "estudiante",
                        "id_campus": id_campus,
                        "endpoint": ep,
                        "metodo_http": metodo,
                        "status_code": status_code,
                        "latencia_ms": latencia,
                        "plataforma_cliente": plataformas[contador_sesion % len(plataformas)],
                        "franja_horaria": hora,
                        "timestamp": f"2026-11-30T{hora:02d}:{(rep * 7) % 60:02d}:00Z",
                    }
                )
                contador_sesion += 1

        acciones = (
            ("inscripcion_materia", "Inscripcion"),
            ("subir_entrega_tarea", "Entrega"),
            ("procesar_pago_simulado", "Pago"),
            ("autenticacion_jwt", "Usuario"),
        )
        auditoria: list[dict[str, Any]] = []
        for i in range(1, 61):
            id_campus = 1 if (i % 2 == 1) else 2
            accion, entidad = acciones[(i - 1) % len(acciones)]
            es_error = (i % 6) == 0
            resultado = "ERROR" if es_error else "EXITO"
            auditoria.append(
                {
                    "id_usuario": f"ID{300000 + i:06d}",
                    "rol": "estudiante",
                    "id_campus": id_campus,
                    "accion": accion,
                    "entidad_afectada": entidad,
                    "resultado": resultado,
                    "ip_origen": f"10.{id_campus}0.1.{(i % 200) + 10}",
                    "timestamp": f"2026-11-30T{(8 + (i % 15)):02d}:{(i % 60):02d}:00Z",
                    "detalle": (
                        f"Incidencia controlada en {accion}"
                        if es_error
                        else f"Operacion {accion} completada"
                    ),
                }
            )

        return {
            "eventos_entregas": entregas,
            "telemetria_accesos": telemetria,
            "logs_auditoria": auditoria,
        }

    def sembrar_datos_analiticos_iniciales(self) -> None:
        """Puebla de forma idempotente las 3 colecciones documentales con eventos sinteticos."""
        lote = self._construir_lote_semilla()
        if self.usa_mongodb_real and self._db_real is not None:
            for coleccion, docs in lote.items():
                try:
                    col = self._db_real[coleccion]
                    if col.count_documents({}) >= 10:
                        continue
                    for doc in docs:
                        validado = self._validador.validar_documento(coleccion, doc)
                        try:
                            col.insert_one(dict(validado))
                        except DuplicateKeyError:
                            continue
                except PyMongoError as exc:
                    logger.warning("Error sembrando %s en MongoDB real: %s", coleccion, exc)
            return

        for coleccion, docs in lote.items():
            for doc in docs:
                self.insertar_documento(coleccion, doc)

    def _persistir_validado(self, coleccion: str, validado: dict[str, Any]) -> dict[str, Any]:
        """Persiste un documento ya validado en MongoDB real o en memoria verificando unicidad."""
        if self.usa_mongodb_real and self._db_real is not None:
            try:
                self._db_real[coleccion].insert_one(dict(validado))
                return validado
            except DuplicateKeyError as exc:
                raise ValidacionDominioError(
                    mensaje=(
                        f"Documento duplicado en '{coleccion}': "
                        "ya existe una entrega registrada para el mismo alumno y tarea."
                    ),
                    campo="id_tarea",
                ) from exc
            except PyMongoError as exc:
                logger.warning(
                    "Fallo escritura en MongoDB real (%s); guardando en respaldo de memoria: %s",
                    coleccion,
                    exc,
                )
                self._mongo_conectado = False

        with self._lock:
            if coleccion == "eventos_entregas":
                llave = (str(validado["alumno_matricula"]), str(validado["id_tarea"]))
                if llave in self._llaves_entregas_memoria:
                    raise ValidacionDominioError(
                        mensaje=(
                            f"Entrega duplicada para alumno '{llave[0]}' y tarea '{llave[1]}' "
                            "(indice unico idx_entregas_alumno_tarea_unique)."
                        ),
                        campo="id_tarea",
                    )
                self._llaves_entregas_memoria.add(llave)
            self._colecciones[coleccion].append(validado)
        return validado

    def insertar_documento(self, coleccion: str, documento: dict[str, Any]) -> dict[str, Any]:
        """Valida el documento contra $jsonSchema y lo persiste de forma thread-safe."""
        validado = self._validador.validar_documento(coleccion, documento)
        return self._persistir_validado(coleccion, validado)

    def encolar_evento_asincrono(self, coleccion: str, documento: dict[str, Any]) -> bool:
        """Encola y procesa un evento sin bloquear el hilo de respuesta HTTP."""
        validado = self._validador.validar_documento(coleccion, documento)
        with self._lock:
            self._cola_eventos.append((coleccion, validado))
        self.procesar_cola_eventos()
        return True

    def procesar_cola_eventos(self) -> int:
        """Drena la cola asincrona persistiendo los eventos validados en la coleccion."""
        procesados = 0
        while True:
            with self._lock:
                if not self._cola_eventos:
                    break
                coleccion, doc = self._cola_eventos.popleft()
            try:
                self._persistir_validado(coleccion, doc)
                procesados += 1
            except Exception as exc:  # noqa: BLE001
                with self._lock:
                    self._eventos_descartados += 1
                logger.warning("Evento asincrono descartado en %s: %s", coleccion, exc)
        return procesados

    def despachar_evento_background(
        self,
        background_tasks: BackgroundTasks,
        coleccion: str,
        documento: dict[str, Any],
    ) -> dict[str, Any]:
        """Registra una tarea BackgroundTasks en FastAPI para insercion no bloqueante."""
        validado = self._validador.validar_documento(coleccion, documento)
        background_tasks.add_task(self.encolar_evento_asincrono, coleccion, validado)
        return {
            "estado_emision": "ENCOLADO_ASINCRONO",
            "coleccion": coleccion,
            "timestamp_recepcion": datetime.now(UTC).isoformat(),
        }

    def emitir_telemetria_no_bloqueante(self, documento: dict[str, Any]) -> None:
        """Despacha telemetria HTTP en un hilo en segundo plano sin bloquear al cliente."""

        def _worker() -> None:
            try:
                self.encolar_evento_asincrono("telemetria_accesos", documento)
            except Exception as exc:  # noqa: BLE001
                with self._lock:
                    self._eventos_descartados += 1
                logger.debug("Telemetria descartada: %s", exc)

        self._executor.submit(_worker)

    def ejecutar_pipeline(
        self,
        coleccion: str,
        pipeline: list[dict[str, Any]],
    ) -> list[dict[str, Any]] | None:
        """Ejecuta un pipeline de agregacion real sobre MongoDB via PyMongo si hay conexion."""
        if not self.usa_mongodb_real or self._db_real is None:
            return None
        try:
            return list(self._db_real[coleccion].aggregate(pipeline))
        except PyMongoError as exc:
            logger.warning("Fallo aggregate() en MongoDB real (%s): %s", coleccion, exc)
            self._mongo_conectado = False
            return None

    def obtener_documentos(
        self,
        coleccion: str,
        id_campus: int | None = None,
    ) -> list[dict[str, Any]]:
        """Devuelve documentos de la coleccion filtrables por Shard Key id_campus."""
        if coleccion not in MONGO_COLLECTION_SCHEMAS:
            return []
        if self.usa_mongodb_real and self._db_real is not None:
            try:
                filtro: dict[str, Any] = {}
                if id_campus is not None:
                    filtro["id_campus"] = int(id_campus)
                return list(self._db_real[coleccion].find(filtro, {"_id": 0}))
            except PyMongoError as exc:
                logger.warning("Fallo find() en MongoDB real (%s): %s", coleccion, exc)
                self._mongo_conectado = False

        with self._lock:
            docs = list(self._colecciones[coleccion])
        if id_campus is not None:
            return [d for d in docs if int(d.get("id_campus", 0)) == int(id_campus)]
        return docs

    def verificar_ping_real(self) -> bool:
        """Ejecuta un ping real contra MongoDB si el cliente PyMongo esta inicializado."""
        if self._client is None:
            return False
        try:
            self._client.admin.command("ping")
            self._mongo_conectado = True
            return True
        except PyMongoError:
            self._mongo_conectado = False
            return False

    def estado_conexion(self) -> dict[str, Any]:
        """Reporta metricas reales de salud, motor activo y conteo documental."""
        if self._client is not None:
            ping_ok = self.verificar_ping_real()
            if ping_ok and self._db_real is not None:
                try:
                    conteos = {
                        col: int(self._db_real[col].count_documents({}))
                        for col in MONGO_COLLECTION_SCHEMAS
                    }
                    return {
                        "status": "connected",
                        "motor": "pymongo_mongodb",
                        "mongodb_real_conectado": True,
                        "database": self._database_name,
                        "modo_emision": "async_non_blocking",
                        "documentos_por_coleccion": conteos,
                        "eventos_pendientes_en_cola": self.eventos_pendientes_en_cola,
                        "eventos_descartados": self._eventos_descartados,
                    }
                except PyMongoError:
                    self._mongo_conectado = False

        with self._lock:
            conteos_mem = {col: len(docs) for col, docs in self._colecciones.items()}

        es_modo_test_memoria = self._usar_mongodb_real_solicitado is False
        return {
            "status": "connected" if es_modo_test_memoria else "degraded_fallback",
            "motor": "memory_test_store" if es_modo_test_memoria else "memory_fallback",
            "mongodb_real_conectado": False,
            "database": self._database_name,
            "modo_emision": "async_non_blocking",
            "documentos_por_coleccion": conteos_mem,
            "eventos_pendientes_en_cola": self.eventos_pendientes_en_cola,
            "eventos_descartados": self._eventos_descartados,
        }

    def cerrar(self) -> None:
        """Libera el pool de hilos de telemetria y la conexion PyMongo."""
        self._executor.shutdown(wait=False)
        if self._client is not None:
            self._client.close()
            self._client = None
            self._db_real = None
            self._mongo_conectado = False


_mongo_db_instance: MongoAsyncClientAdapter | None = None


@lru_cache(maxsize=1)
def get_mongo_db() -> MongoAsyncClientAdapter:
    """Proveedor singleton del adaptador de MongoDB para inyeccion de dependencias."""
    global _mongo_db_instance
    if _mongo_db_instance is None:
        _mongo_db_instance = MongoAsyncClientAdapter(cargar_semilla=True)
    return _mongo_db_instance


def reset_mongo_db_for_testing(usar_mongodb_real: bool = False) -> MongoAsyncClientAdapter:
    """Reinicia la instancia analitica de MongoDB con datos semilla limpios para pruebas."""
    global _mongo_db_instance
    if _mongo_db_instance is not None:
        _mongo_db_instance.cerrar()
    get_mongo_db.cache_clear()
    _mongo_db_instance = MongoAsyncClientAdapter(
        cargar_semilla=True,
        usar_mongodb_real=usar_mongodb_real,
    )
    return _mongo_db_instance
