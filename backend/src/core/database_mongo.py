"""Cliente y adaptador asincrono para MongoDB (auditoria y telemetria sin bloqueo)."""

import hashlib
from collections import deque
from datetime import UTC, datetime
from functools import lru_cache
from threading import Lock
from typing import Any

from fastapi import BackgroundTasks

from src.core.config import get_settings
from src.domain.mongo_schemas import (
    MONGO_COLLECTION_SCHEMAS,
    MongoCollectionValidator,
)


class MongoAsyncClientAdapter:
    """Gestiona almacenamiento documental y emision asincrona no bloqueante para MongoDB."""

    def __init__(self, mongo_uri: str | None = None, cargar_semilla: bool = True) -> None:
        settings = get_settings()
        self._mongo_uri = mongo_uri or settings.mongo_uri
        self._validador = MongoCollectionValidator()
        self._lock = Lock()
        self._colecciones: dict[str, list[dict[str, Any]]] = {
            nombre: [] for nombre in MONGO_COLLECTION_SCHEMAS
        }
        self._cola_eventos: deque[tuple[str, dict[str, Any]]] = deque()
        self._eventos_descartados: int = 0

        if cargar_semilla:
            self.sembrar_datos_analiticos_iniciales()

    @property
    def mongo_uri(self) -> str:
        """URI configurada hacia el Replica Set de MongoDB."""
        return self._mongo_uri

    @property
    def eventos_pendientes_en_cola(self) -> int:
        """Cantidad de eventos pendientes en la cola asincrona."""
        return len(self._cola_eventos)

    def sembrar_datos_analiticos_iniciales(self) -> None:
        """Puebla las 3 colecciones documentales con eventos sinteticos de ambos campus."""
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

        # 1. Sembrar eventos_entregas (Gráficas 1 y 2)
        for i in range(1, 121):
            clave_mat, depto_mat, id_campus, docente = materias_catalogo[
                (i - 1) % len(materias_catalogo)
            ]
            # Campus Central ~80% a tiempo, Campus Sur ~73% a tiempo
            if id_campus == 1:
                es_tardia = (i % 5) == 0
            else:
                es_tardia = (i % 4) == 0

            estado = "TARDIA" if es_tardia else "A_TIEMPO"
            calificacion = round(6.5 + ((i * 3) % 35) / 10.0, 2)
            ponderacion = float(15 + ((i % 3) * 5))
            digest = hashlib.sha256(f"entrega_mongo_{i}".encode()).hexdigest()

            self.insertar_documento(
                "eventos_entregas",
                {
                    "id_entrega": f"ENT-MONGO-{i:04d}",
                    "id_tarea": f"TAR-{(i % 20) + 1:03d}",
                    "materia_clave": clave_mat,
                    "departamento": departamentos[(i - 1) % len(departamentos)]
                    if depto_mat not in departamentos
                    else depto_mat,
                    "docente_empleado": docente,
                    "alumno_matricula": f"ID{300000 + i:06d}",
                    "id_campus": id_campus,
                    "fecha_limite": "2026-11-30T23:59:00Z",
                    "fecha_entrega": (
                        f"2026-11-{30 if not es_tardia else 30:02d}"
                        f"T{23 if es_tardia else 18:02d}:{(i % 59):02d}:00Z"
                    ),
                    "estado_entrega": estado,
                    "ponderacion": ponderacion,
                    "calificacion": calificacion,
                    "hash_sha256": digest,
                },
            )

        # 2. Sembrar telemetria_accesos (Gráfica 3: Picos de tráfico por franja horaria 0..23)
        # Simulamos picos marcados a las 10:00, 14:00 y pico critico de cierre a las 22:00-23:00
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

        for hora, repeticiones in pesos_por_hora.items():
            for rep in range(repeticiones):
                id_campus = 1 if (rep % 2 == 0) else 2
                ep = endpoints[(hora + rep) % len(endpoints)]
                metodo = "POST" if "entregas" in ep or "inscripciones" in ep else "GET"
                latencia = round(18.0 + (hora * 1.8) + ((rep % 7) * 3.5), 2)
                status_code = 400 if (rep == repeticiones - 1 and hora >= 22) else 200
                self.insertar_documento(
                    "telemetria_accesos",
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
                    },
                )
                contador_sesion += 1

        # 3. Sembrar logs_auditoria (Auditoria transaccional e incidencias)
        acciones = (
            ("inscripcion_materia", "Inscripcion"),
            ("subir_entrega_tarea", "Entrega"),
            ("procesar_pago_simulado", "Pago"),
            ("autenticacion_jwt", "Usuario"),
        )
        for i in range(1, 61):
            id_campus = 1 if (i % 2 == 1) else 2
            accion, entidad = acciones[(i - 1) % len(acciones)]
            es_error = (i % 6) == 0
            resultado = "ERROR" if es_error else "EXITO"
            self.insertar_documento(
                "logs_auditoria",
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
                },
            )

    def insertar_documento(self, coleccion: str, documento: dict[str, Any]) -> dict[str, Any]:
        """Valida el documento contra $jsonSchema y lo persiste de forma thread-safe."""
        validado = self._validador.validar_documento(coleccion, documento)
        with self._lock:
            self._colecciones[coleccion].append(validado)
        return validado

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
        with self._lock:
            while self._cola_eventos:
                coleccion, doc = self._cola_eventos.popleft()
                self._colecciones[coleccion].append(doc)
                procesados += 1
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

    def obtener_documentos(
        self,
        coleccion: str,
        id_campus: int | None = None,
    ) -> list[dict[str, Any]]:
        """Devuelve una copia de los documentos de la coleccion, filtrables por Shard Key."""
        if coleccion not in self._colecciones:
            return []
        with self._lock:
            docs = list(self._colecciones[coleccion])
        if id_campus is not None:
            return [d for d in docs if int(d.get("id_campus", 0)) == int(id_campus)]
        return docs

    def estado_conexion(self) -> dict[str, Any]:
        """Reporta metricas de salud y conteo documental de la base analitica."""
        with self._lock:
            conteos = {col: len(docs) for col, docs in self._colecciones.items()}
        return {
            "status": "connected",
            "database": "esimma_analytics",
            "modo_emision": "async_non_blocking",
            "documentos_por_coleccion": conteos,
            "eventos_pendientes_en_cola": self.eventos_pendientes_en_cola,
        }


_mongo_db_instance = MongoAsyncClientAdapter(cargar_semilla=True)


@lru_cache(maxsize=1)
def get_mongo_db() -> MongoAsyncClientAdapter:
    """Proveedor singleton del adaptador de MongoDB para inyeccion de dependencias."""
    return _mongo_db_instance


def reset_mongo_db_for_testing() -> MongoAsyncClientAdapter:
    """Reinicia la instancia analitica de MongoDB con datos semilla limpios."""
    global _mongo_db_instance
    get_mongo_db.cache_clear()
    _mongo_db_instance = MongoAsyncClientAdapter(cargar_semilla=True)
    return _mongo_db_instance
