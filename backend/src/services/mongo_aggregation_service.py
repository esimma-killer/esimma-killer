"""Pipelines de agregacion en MongoDB para metricas operativas y analitica por campus."""

from collections import defaultdict
from typing import Any

from src.core.database_mongo import MongoAsyncClientAdapter, get_mongo_db
from src.domain.exceptions import ValidacionDominioError


class MongoAggregationService:
    """Construye y ejecuta pipelines de agregacion ($match, $group, $project, $sort)."""

    def __init__(self, mongo_db: MongoAsyncClientAdapter | None = None) -> None:
        self._db = mongo_db or get_mongo_db()

    @staticmethod
    def _validar_filtro_campus(id_campus: int | None) -> int | None:
        """Valida que el filtro opcional de campus sea exclusivamente 1 o 2."""
        if id_campus is None:
            return None
        if isinstance(id_campus, bool) or not isinstance(id_campus, int) or id_campus not in {1, 2}:
            raise ValidacionDominioError(
                mensaje="El filtro id_campus debe ser un entero valido: 1 (Central) o 2 (Sur).",
                campo="id_campus",
            )
        return id_campus

    @staticmethod
    def obtener_pipeline_puntualidad_por_campus(
        id_campus: int | None = None,
    ) -> list[dict[str, Any]]:
        """Devuelve la definicion declarativa del pipeline MongoDB para Grafica 1."""
        pipeline: list[dict[str, Any]] = []
        if id_campus is not None:
            pipeline.append({"$match": {"id_campus": id_campus}})
        pipeline.extend(
            [
                {
                    "$group": {
                        "_id": {
                            "id_campus": "$id_campus",
                            "estado_entrega": "$estado_entrega",
                        },
                        "total_entregas": {"$sum": 1},
                        "promedio_calificacion": {"$avg": "$calificacion"},
                    }
                },
                {
                    "$project": {
                        "_id": 0,
                        "id_campus": "$_id.id_campus",
                        "estado_entrega": "$_id.estado_entrega",
                        "total_entregas": 1,
                        "promedio_calificacion": {"$round": ["$promedio_calificacion", 2]},
                    }
                },
                {"$sort": {"id_campus": 1, "estado_entrega": 1}},
            ]
        )
        return pipeline

    @staticmethod
    def obtener_pipeline_carga_academica(
        id_campus: int | None = None,
    ) -> list[dict[str, Any]]:
        """Devuelve la definicion declarativa del pipeline MongoDB para Grafica 2."""
        pipeline: list[dict[str, Any]] = []
        if id_campus is not None:
            pipeline.append({"$match": {"id_campus": id_campus}})
        pipeline.extend(
            [
                {
                    "$group": {
                        "_id": {
                            "materia_clave": "$materia_clave",
                            "departamento": "$departamento",
                            "id_campus": "$id_campus",
                        },
                        "total_entregas": {"$sum": 1},
                        "ponderacion_acumulada": {"$sum": "$ponderacion"},
                        "promedio_calificacion": {"$avg": "$calificacion"},
                    }
                },
                {
                    "$project": {
                        "_id": 0,
                        "materia_clave": "$_id.materia_clave",
                        "departamento": "$_id.departamento",
                        "id_campus": "$_id.id_campus",
                        "total_entregas": 1,
                        "ponderacion_acumulada": {"$round": ["$ponderacion_acumulada", 2]},
                        "promedio_calificacion": {"$round": ["$promedio_calificacion", 2]},
                    }
                },
                {"$sort": {"total_entregas": -1, "materia_clave": 1}},
            ]
        )
        return pipeline

    @staticmethod
    def obtener_pipeline_trafico_por_hora(
        id_campus: int | None = None,
    ) -> list[dict[str, Any]]:
        """Devuelve la definicion declarativa del pipeline MongoDB para Grafica 3."""
        pipeline: list[dict[str, Any]] = []
        if id_campus is not None:
            pipeline.append({"$match": {"id_campus": id_campus}})
        pipeline.extend(
            [
                {
                    "$group": {
                        "_id": {
                            "franja_horaria": "$franja_horaria",
                            "id_campus": "$id_campus",
                        },
                        "peticiones": {"$sum": 1},
                        "latencia_promedio_ms": {"$avg": "$latencia_ms"},
                    }
                },
                {
                    "$project": {
                        "_id": 0,
                        "franja_horaria": "$_id.franja_horaria",
                        "id_campus": "$_id.id_campus",
                        "peticiones": 1,
                        "latencia_promedio_ms": {"$round": ["$latencia_promedio_ms", 2]},
                    }
                },
                {"$sort": {"franja_horaria": 1, "id_campus": 1}},
            ]
        )
        return pipeline

    @staticmethod
    def obtener_pipeline_incidencias_auditoria(
        id_campus: int | None = None,
    ) -> list[dict[str, Any]]:
        """Devuelve la definicion declarativa del pipeline de conteo de incidencias."""
        pipeline: list[dict[str, Any]] = []
        if id_campus is not None:
            pipeline.append({"$match": {"id_campus": id_campus}})
        pipeline.extend(
            [
                {
                    "$group": {
                        "_id": {
                            "id_campus": "$id_campus",
                            "accion": "$accion",
                            "resultado": "$resultado",
                        },
                        "conteo": {"$sum": 1},
                    }
                },
                {"$sort": {"_id.id_campus": 1, "_id.accion": 1}},
            ]
        )
        return pipeline

    def calcular_tasa_puntualidad_por_campus(
        self,
        id_campus: int | None = None,
    ) -> list[dict[str, Any]]:
        """Ejecuta la agregacion de puntualidad (A_TIEMPO vs TARDIA) por campus."""
        campus_validado = self._validar_filtro_campus(id_campus)
        documentos = self._db.obtener_documentos("eventos_entregas", id_campus=campus_validado)

        agrupado: dict[int, dict[str, Any]] = defaultdict(
            lambda: {
                "entregas_a_tiempo": 0,
                "entregas_tardias": 0,
                "suma_calificaciones": 0.0,
                "total_entregas": 0,
            }
        )

        for doc in documentos:
            cid = int(doc["id_campus"])
            item = agrupado[cid]
            item["total_entregas"] += 1
            item["suma_calificaciones"] += float(doc["calificacion"])
            if doc["estado_entrega"] == "A_TIEMPO":
                item["entregas_a_tiempo"] += 1
            else:
                item["entregas_tardias"] += 1

        resultados: list[dict[str, Any]] = []
        for cid in sorted(agrupado.keys()):
            datos = agrupado[cid]
            total = max(1, datos["total_entregas"])
            tasa_puntualidad = round((datos["entregas_a_tiempo"] / total) * 100.0, 2)
            promedio = round(datos["suma_calificaciones"] / total, 2)
            resultados.append(
                {
                    "id_campus": cid,
                    "nombre_campus": "Campus Central" if cid == 1 else "Campus Sur",
                    "total_entregas": datos["total_entregas"],
                    "entregas_a_tiempo": datos["entregas_a_tiempo"],
                    "entregas_tardias": datos["entregas_tardias"],
                    "tasa_puntualidad_pct": tasa_puntualidad,
                    "tasa_tardias_pct": round(100.0 - tasa_puntualidad, 2),
                    "promedio_calificacion": promedio,
                }
            )
        return resultados

    def calcular_carga_academica_por_materia(
        self,
        id_campus: int | None = None,
    ) -> list[dict[str, Any]]:
        """Ejecuta la agregacion de carga academica y tareas por materia y departamento."""
        campus_validado = self._validar_filtro_campus(id_campus)
        documentos = self._db.obtener_documentos("eventos_entregas", id_campus=campus_validado)

        agrupado: dict[tuple[str, str, int], dict[str, Any]] = defaultdict(
            lambda: {
                "total_entregas": 0,
                "ponderacion_acumulada": 0.0,
                "suma_calificaciones": 0.0,
                "tareas_distintas": set(),
            }
        )

        for doc in documentos:
            llave = (
                str(doc["materia_clave"]),
                str(doc["departamento"]),
                int(doc["id_campus"]),
            )
            grupo = agrupado[llave]
            grupo["total_entregas"] += 1
            grupo["ponderacion_acumulada"] += float(doc["ponderacion"])
            grupo["suma_calificaciones"] += float(doc["calificacion"])
            grupo["tareas_distintas"].add(str(doc["id_tarea"]))

        resultados: list[dict[str, Any]] = []
        for (materia_clave, departamento, cid), info in agrupado.items():
            total = max(1, info["total_entregas"])
            resultados.append(
                {
                    "materia_clave": materia_clave,
                    "departamento": departamento,
                    "id_campus": cid,
                    "total_entregas": info["total_entregas"],
                    "tareas_asignadas": len(info["tareas_distintas"]),
                    "ponderacion_acumulada": round(info["ponderacion_acumulada"], 2),
                    "promedio_calificacion": round(info["suma_calificaciones"] / total, 2),
                }
            )

        resultados.sort(key=lambda r: (-int(r["total_entregas"]), str(r["materia_clave"])))
        return resultados

    def calcular_trafico_y_concurrencia_por_hora(
        self,
        id_campus: int | None = None,
    ) -> dict[str, Any]:
        """Ejecuta la agregacion de picos de trafico por franja horaria (0..23) y campus."""
        campus_validado = self._validar_filtro_campus(id_campus)
        documentos = self._db.obtener_documentos("telemetria_accesos", id_campus=campus_validado)

        por_hora: dict[int, dict[str, Any]] = {
            h: {
                "franja_horaria": h,
                "etiqueta_hora": f"{h:02d}:00",
                "peticiones_totales": 0,
                "peticiones_campus_central": 0,
                "peticiones_campus_sur": 0,
                "suma_latencia_ms": 0.0,
                "errores_http": 0,
            }
            for h in range(24)
        }

        for doc in documentos:
            hora = int(doc["franja_horaria"])
            cid = int(doc["id_campus"])
            slot = por_hora[hora]
            slot["peticiones_totales"] += 1
            if cid == 1:
                slot["peticiones_campus_central"] += 1
            else:
                slot["peticiones_campus_sur"] += 1
            slot["suma_latencia_ms"] += float(doc["latencia_ms"])
            if int(doc["status_code"]) >= 400:
                slot["errores_http"] += 1

        serie_horaria: list[dict[str, Any]] = []
        hora_pico = 0
        max_peticiones = -1

        for hora in range(24):
            slot = por_hora[hora]
            total = slot["peticiones_totales"]
            if total > max_peticiones:
                max_peticiones = total
                hora_pico = hora
            latencia_prom = round(slot["suma_latencia_ms"] / total, 2) if total > 0 else 0.0
            serie_horaria.append(
                {
                    "franja_horaria": hora,
                    "etiqueta_hora": slot["etiqueta_hora"],
                    "peticiones_totales": total,
                    "peticiones_campus_central": slot["peticiones_campus_central"],
                    "peticiones_campus_sur": slot["peticiones_campus_sur"],
                    "latencia_promedio_ms": latencia_prom,
                    "errores_http": slot["errores_http"],
                }
            )

        return {
            "hora_pico_saturacion": f"{hora_pico:02d}:00",
            "max_peticiones_en_hora_pico": max(0, max_peticiones),
            "total_eventos_telemetria": len(documentos),
            "serie_horaria": serie_horaria,
        }

    def calcular_incidencias_auditoria(
        self,
        id_campus: int | None = None,
    ) -> dict[str, Any]:
        """Ejecuta el pipeline de conteo de incidencias y exito operativo en logs_auditoria."""
        campus_validado = self._validar_filtro_campus(id_campus)
        documentos = self._db.obtener_documentos("logs_auditoria", id_campus=campus_validado)

        resumen_campus: dict[int, dict[str, int]] = {
            1: {"EXITO": 0, "ERROR": 0, "total": 0},
            2: {"EXITO": 0, "ERROR": 0, "total": 0},
        }
        por_accion: dict[str, dict[str, int]] = defaultdict(lambda: {"EXITO": 0, "ERROR": 0})

        for doc in documentos:
            cid = int(doc["id_campus"])
            res = str(doc["resultado"])
            accion = str(doc["accion"])
            if cid in resumen_campus and res in {"EXITO", "ERROR"}:
                resumen_campus[cid][res] += 1
                resumen_campus[cid]["total"] += 1
                por_accion[accion][res] += 1

        total_eventos = len(documentos)
        total_errores = sum(info["ERROR"] for info in resumen_campus.values())
        tasa_incidencias = (
            round((total_errores / total_eventos) * 100.0, 2) if total_eventos > 0 else 0.0
        )

        return {
            "total_eventos_auditados": total_eventos,
            "total_incidencias_error": total_errores,
            "tasa_incidencias_pct": tasa_incidencias,
            "por_campus": {
                "campus_central_id_1": resumen_campus[1],
                "campus_sur_id_2": resumen_campus[2],
            },
            "por_accion": dict(por_accion),
        }

    def consolidar_metricas_operativas(
        self,
        id_campus: int | None = None,
    ) -> dict[str, Any]:
        """Consolida los 4 pipelines de agregacion en un solo payload para reporteria."""
        campus_validado = self._validar_filtro_campus(id_campus)
        return {
            "filtro_id_campus": campus_validado,
            "estado_mongo": self._db.estado_conexion(),
            "puntualidad_entregas": self.calcular_tasa_puntualidad_por_campus(campus_validado),
            "carga_academica_materias": self.calcular_carga_academica_por_materia(campus_validado),
            "trafico_y_concurrencia_horaria": self.calcular_trafico_y_concurrencia_por_hora(
                campus_validado
            ),
            "auditoria_e_incidencias": self.calcular_incidencias_auditoria(campus_validado),
        }
