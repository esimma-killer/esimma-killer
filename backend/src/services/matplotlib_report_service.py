"""Generador automatizado de las 3 graficas analiticas obligatorias (SVG, PNG y JSON) (#27)."""

import struct
import zlib
from typing import Any

from src.domain.exceptions import RecursoNoEncontradoError, ValidacionDominioError
from src.services.mongo_aggregation_service import MongoAggregationService

TIPOS_GRAFICA_MAP: dict[str, str] = {
    "puntualidad": "puntualidad",
    "grafica-1": "puntualidad",
    "carga-academica": "carga-academica",
    "grafica-2": "carga-academica",
    "trafico-horario": "trafico-horario",
    "grafica-3": "trafico-horario",
}

FORMATOS_VALIDOS: set[str] = {"svg", "png", "json"}


class MatplotlibReportService:
    """Construye las 3 graficas analiticas fundamentadas en los pipelines de MongoDB."""

    def __init__(self, aggregation_service: MongoAggregationService | None = None) -> None:
        self._agg = aggregation_service or MongoAggregationService()

    @staticmethod
    def _normalizar_tipo_y_formato(tipo: str, formato: str) -> tuple[str, str]:
        """Valida el identificador de grafica y el formato de salida solicitado."""
        if not isinstance(tipo, str) or not tipo.strip():
            raise ValidacionDominioError(
                mensaje="El tipo de grafica no puede estar vacio.",
                campo="tipo",
            )
        clave_tipo = tipo.strip().lower()
        if clave_tipo not in TIPOS_GRAFICA_MAP:
            raise RecursoNoEncontradoError(
                recurso="GraficaAnalitica",
                identificador=tipo,
                detalles={
                    "tipos_disponibles": [
                        "puntualidad",
                        "carga-academica",
                        "trafico-horario",
                    ]
                },
            )

        fmt = formato.strip().lower() if isinstance(formato, str) else ""
        if fmt not in FORMATOS_VALIDOS:
            raise ValidacionDominioError(
                mensaje=f"Formato '{formato}' invalido. Formatos soportados: svg, png, json.",
                campo="formato",
            )
        return TIPOS_GRAFICA_MAP[clave_tipo], fmt

    @staticmethod
    def _generar_png_nativo(
        ancho: int,
        alto: int,
        barras_normalizadas: list[tuple[float, tuple[int, int, int]]],
    ) -> bytes:
        """Renderiza una imagen PNG RGB valida (IHDR, IDAT, IEND) usando la libreria estandar."""
        filas_raw = bytearray()
        margen_x = 40
        margen_inf = alto - 30
        alto_util = max(1, alto - 70)
        num_barras = max(1, len(barras_normalizadas))
        ancho_slot = max(8, (ancho - (2 * margen_x)) // num_barras)
        ancho_barra = max(4, int(ancho_slot * 0.65))

        for y in range(alto):
            filas_raw.append(0)  # Filtro PNG None (0)
            for x in range(ancho):
                # Fondo institucional claro y encabezado azul oscuro UAA
                if y < 28:
                    r, g, b = (30, 58, 138)
                elif y == margen_inf or x == margen_x:
                    r, g, b = (71, 85, 105)
                else:
                    r, g, b = (248, 250, 252)
                    if x > margen_x and y < margen_inf:
                        idx = (x - margen_x - 6) // ancho_slot
                        offset_en_slot = (x - margen_x - 6) % ancho_slot
                        if 0 <= idx < len(barras_normalizadas) and offset_en_slot < ancho_barra:
                            proporcion, color_rgb = barras_normalizadas[idx]
                            altura_px = int(max(0.05, min(1.0, proporcion)) * alto_util)
                            if y >= (margen_inf - altura_px):
                                r, g, b = color_rgb
                filas_raw.extend((r, g, b))

        def _chunk(tipo_chunk: bytes, datos: bytes) -> bytes:
            crc = zlib.crc32(tipo_chunk + datos) & 0xFFFFFFFF
            return struct.pack(">I", len(datos)) + tipo_chunk + datos + struct.pack(">I", crc)

        firma_png = b"\x89PNG\r\n\x1a\n"
        ihdr = struct.pack(">IIBBBBB", ancho, alto, 8, 2, 0, 0, 0)
        idat = zlib.compress(bytes(filas_raw), level=6)
        return firma_png + _chunk(b"IHDR", ihdr) + _chunk(b"IDAT", idat) + _chunk(b"IEND", b"")

    def construir_datos_grafica_1_puntualidad(
        self,
        id_campus: int | None = None,
    ) -> dict[str, Any]:
        """Construye el modelo de datos y visualizacion de la Grafica 1 (Puntualidad)."""
        datos_campus = self._agg.calcular_tasa_puntualidad_por_campus(id_campus=id_campus)
        etiquetas = [str(d["nombre_campus"]) for d in datos_campus]
        a_tiempo = [int(d["entregas_a_tiempo"]) for d in datos_campus]
        tardias = [int(d["entregas_tardias"]) for d in datos_campus]
        tasas = [float(d["tasa_puntualidad_pct"]) for d in datos_campus]

        svg_elementos: list[str] = []
        barras_png: list[tuple[float, tuple[int, int, int]]] = []
        max_val = max([1, *a_tiempo, *tardias])

        for idx, item in enumerate(datos_campus):
            base_x = 130 + (idx * 260)
            h_ok = int((int(item["entregas_a_tiempo"]) / max_val) * 210)
            h_late = int((int(item["entregas_tardias"]) / max_val) * 210)
            y_ok = 310 - h_ok
            y_late = 310 - h_late

            svg_elementos.append(
                f'<rect x="{base_x}" y="{y_ok}" width="55" height="{h_ok}" '
                f'fill="#10B981" rx="4"/>'
                f'<text x="{base_x + 27}" y="{y_ok - 8}" text-anchor="middle" '
                f'font-size="12" font-weight="bold" fill="#065F46">'
                f"{item['entregas_a_tiempo']} ({item['tasa_puntualidad_pct']}%)</text>"
                f'<rect x="{base_x + 68}" y="{y_late}" width="55" height="{h_late}" '
                f'fill="#EF4444" rx="4"/>'
                f'<text x="{base_x + 95}" y="{y_late - 8}" text-anchor="middle" '
                f'font-size="12" font-weight="bold" fill="#991B1B">'
                f"{item['entregas_tardias']} ({item['tasa_tardias_pct']}%)</text>"
                f'<text x="{base_x + 61}" y="335" text-anchor="middle" '
                f'font-size="13" font-weight="bold" fill="#1E293B">'
                f"{item['nombre_campus']}</text>"
            )
            barras_png.append((int(item["entregas_a_tiempo"]) / max_val, (16, 185, 129)))
            barras_png.append((int(item["entregas_tardias"]) / max_val, (239, 68, 68)))

        svg = (
            '<svg xmlns="http://www.w3.org/2000/svg" '
            'viewBox="0 0 720 400" width="720" height="400">'
            '<rect width="720" height="400" fill="#F8FAFC"/>'
            '<rect width="720" height="52" fill="#1E3A8A"/>'
            '<text x="360" y="32" text-anchor="middle" font-family="sans-serif" '
            'font-size="16" font-weight="bold" fill="#FFFFFF">'
            "Grafica 1: Tasa de Puntualidad de Entregas (A Tiempo vs Tardias) por Campus"
            "</text>"
            '<line x1="80" y1="310" x2="650" y2="310" stroke="#475569" stroke-width="2"/>'
            '<line x1="80" y1="80" x2="80" y2="310" stroke="#475569" stroke-width="2"/>'
            '<text x="35" y="195" text-anchor="middle" font-family="sans-serif" '
            'font-size="12" fill="#334155" transform="rotate(-90 35,195)">'
            "Numero de Entregas"
            "</text>"
            + "".join(svg_elementos)
            + '<rect x="210" y="360" width="14" height="14" fill="#10B981" rx="2"/>'
            '<text x="230" y="372" font-family="sans-serif" font-size="12" fill="#1E293B">'
            "Entregas A Tiempo (A_TIEMPO)</text>"
            '<rect x="430" y="360" width="14" height="14" fill="#EF4444" rx="2"/>'
            '<text x="450" y="372" font-family="sans-serif" font-size="12" fill="#1E293B">'
            "Entregas Tardias (TARDIA)</text>"
            "</svg>"
        )

        return {
            "tipo": "puntualidad",
            "titulo": "Grafica 1: Tasa de Puntualidad de Entregas (A Tiempo vs Tardias) por Campus",
            "eje_x": "Campus UAA (Shard Key: id_campus)",
            "eje_y": "Numero de Entregas",
            "leyendas": ["Entregas A Tiempo (A_TIEMPO)", "Entregas Tardias (TARDIA)"],
            "etiquetas": etiquetas,
            "series": {
                "a_tiempo": a_tiempo,
                "tardias": tardias,
                "tasa_puntualidad_pct": tasas,
            },
            "datos_fuente": datos_campus,
            "svg": svg,
            " barras_png": barras_png,
        }

    def construir_datos_grafica_2_carga_academica(
        self,
        id_campus: int | None = None,
    ) -> dict[str, Any]:
        """Construye el modelo de datos y visualizacion de la Grafica 2 (Carga Academica)."""
        datos_materias = self._agg.calcular_carga_academica_por_materia(id_campus=id_campus)
        etiquetas = [f"{m['materia_clave']} ({m['departamento']})" for m in datos_materias]
        entregas = [int(m["total_entregas"]) for m in datos_materias]
        ponderaciones = [float(m["ponderacion_acumulada"]) for m in datos_materias]

        max_pond = max([1.0, *ponderaciones])
        svg_barras: list[str] = []
        barras_png: list[tuple[float, tuple[int, int, int]]] = []

        for idx, mat in enumerate(datos_materias[:6]):
            y_pos = 85 + (idx * 42)
            ancho_b = int((float(mat["ponderacion_acumulada"]) / max_pond) * 340)
            color_hex = "#2563EB" if int(mat["id_campus"]) == 1 else "#0D9488"
            color_rgb = (37, 99, 235) if int(mat["id_campus"]) == 1 else (13, 148, 136)

            svg_barras.append(
                f'<text x="230" y="{y_pos + 18}" text-anchor="end" font-family="sans-serif" '
                f'font-size="11" font-weight="bold" fill="#1E293B">'
                f"{mat['materia_clave']} - {mat['departamento'][:20]}</text>"
                f'<rect x="240" y="{y_pos}" width="{ancho_b}" height="26" '
                f'fill="{color_hex}" rx="4"/>'
                f'<text x="{248 + ancho_b}" y="{y_pos + 17}" font-family="sans-serif" '
                f'font-size="11" font-weight="bold" fill="#0F172A">'
                f"{mat['total_entregas']} entregas ({mat['ponderacion_acumulada']} pts)</text>"
            )
            barras_png.append((float(mat["ponderacion_acumulada"]) / max_pond, color_rgb))

        svg = (
            '<svg xmlns="http://www.w3.org/2000/svg" '
            'viewBox="0 0 740 400" width="740" height="400">'
            '<rect width="740" height="400" fill="#F8FAFC"/>'
            '<rect width="740" height="52" fill="#1E3A8A"/>'
            '<text x="370" y="32" text-anchor="middle" font-family="sans-serif" '
            'font-size="16" font-weight="bold" fill="#FFFFFF">'
            "Grafica 2: Distribucion de Carga Academica por Materia y Departamento"
            "</text>"
            + "".join(svg_barras)
            + '<rect x="190" y="362" width="14" height="14" fill="#2563EB" rx="2"/>'
            '<text x="210" y="374" font-family="sans-serif" font-size="12" fill="#1E293B">'
            "Campus Central (id_campus=1)</text>"
            '<rect x="420" y="362" width="14" height="14" fill="#0D9488" rx="2"/>'
            '<text x="440" y="374" font-family="sans-serif" font-size="12" fill="#1E293B">'
            "Campus Sur (id_campus=2)</text>"
            "</svg>"
        )

        return {
            "tipo": "carga-academica",
            "titulo": "Grafica 2: Distribucion de Carga Academica por Materia y Departamento",
            "eje_x": "Ponderacion Acumulada y Total de Entregas",
            "eje_y": "Asignatura y Departamento Academico",
            "leyendas": ["Campus Central (id_campus=1)", "Campus Sur (id_campus=2)"],
            "etiquetas": etiquetas,
            "series": {
                "total_entregas": entregas,
                "ponderacion_acumulada": ponderaciones,
            },
            "datos_fuente": datos_materias,
            "svg": svg,
            "barras_png": barras_png,
        }

    def construir_datos_grafica_3_trafico_horario(
        self,
        id_campus: int | None = None,
    ) -> dict[str, Any]:
        """Construye el modelo de datos y visualizacion de la Grafica 3 (Picos de Trafico)."""
        trafico = self._agg.calcular_trafico_y_concurrencia_por_hora(id_campus=id_campus)
        serie: list[dict[str, Any]] = trafico["serie_horaria"]

        etiquetas = [str(s["etiqueta_hora"]) for s in serie]
        peticiones = [int(s["peticiones_totales"]) for s in serie]
        latencias = [float(s["latencia_promedio_ms"]) for s in serie]
        max_pet = max([1, *peticiones])

        puntos_polilinea: list[str] = []
        barras_png: list[tuple[float, tuple[int, int, int]]] = []
        for idx, slot in enumerate(serie):
            x_pt = 75 + (idx * 25)
            y_pt = 310 - int((int(slot["peticiones_totales"]) / max_pet) * 210)
            puntos_polilinea.append(f"{x_pt},{y_pt}")
            color_hora = (220, 38, 38) if idx >= 21 else (37, 99, 235)
            barras_png.append((int(slot["peticiones_totales"]) / max_pet, color_hora))

        polilinea_str = " ".join(puntos_polilinea)
        poligono_area = f"75,310 {polilinea_str} {75 + 23 * 25},310"

        svg = (
            '<svg xmlns="http://www.w3.org/2000/svg" '
            'viewBox="0 0 720 400" width="720" height="400">'
            '<rect width="720" height="400" fill="#F8FAFC"/>'
            '<rect width="720" height="52" fill="#1E3A8A"/>'
            '<text x="360" y="32" text-anchor="middle" font-family="sans-serif" '
            'font-size="16" font-weight="bold" fill="#FFFFFF">'
            "Grafica 3: Picos de Trafico y Concurrencia de Entregas por Franja Horaria"
            "</text>"
            '<line x1="75" y1="310" x2="660" y2="310" stroke="#475569" stroke-width="2"/>'
            '<line x1="75" y1="80" x2="75" y2="310" stroke="#475569" stroke-width="2"/>'
            f'<polygon points="{poligono_area}" fill="#93C5FD" fill-opacity="0.45"/>'
            f'<polyline fill="none" stroke="#1D4ED8" stroke-width="3" points="{polilinea_str}"/>'
            '<text x="360" y="345" text-anchor="middle" font-family="sans-serif" '
            'font-size="12" font-weight="bold" fill="#1E293B">'
            f"Franja Horaria (00:00 a 23:00) — Hora Pico: {trafico['hora_pico_saturacion']} "
            f"({trafico['max_peticiones_en_hora_pico']} peticiones/min)"
            "</text>"
            '<rect x="230" y="365" width="14" height="14" fill="#1D4ED8" rx="2"/>'
            '<text x="250" y="377" font-family="sans-serif" font-size="12" fill="#1E293B">'
            "Concurrencia de Peticiones por Franja Horaria</text>"
            "</svg>"
        )

        return {
            "tipo": "trafico-horario",
            "titulo": "Grafica 3: Picos de Trafico y Concurrencia de Entregas por Franja Horaria",
            "eje_x": "Franja Horaria del Dia (00:00 - 23:00)",
            "eje_y": "Peticiones y Concurrencia de Entregas",
            "leyendas": ["Concurrencia de Peticiones por Franja Horaria"],
            "hora_pico_saturacion": trafico["hora_pico_saturacion"],
            "max_peticiones_en_hora_pico": trafico["max_peticiones_en_hora_pico"],
            "etiquetas": etiquetas,
            "series": {
                "peticiones_totales": peticiones,
                "latencia_promedio_ms": latencias,
            },
            "datos_fuente": serie,
            "svg": svg,
            "barras_png": barras_png,
        }

    def generar_grafica(
        self,
        tipo: str,
        formato: str = "svg",
        id_campus: int | None = None,
    ) -> dict[str, Any]:
        """Genera la grafica solicitada en formato SVG, PNG o JSON estructurado."""
        tipo_norm, fmt_norm = self._normalizar_tipo_y_formato(tipo, formato)

        if tipo_norm == "puntualidad":
            info = self.construir_datos_grafica_1_puntualidad(id_campus=id_campus)
            barras = info.pop(" barras_png", [(0.8, (16, 185, 129)), (0.2, (239, 68, 68))])
        elif tipo_norm == "carga-academica":
            info = self.construir_datos_grafica_2_carga_academica(id_campus=id_campus)
            barras = info.pop("barras_png", [(0.8, (37, 99, 235))])
        else:
            info = self.construir_datos_grafica_3_trafico_horario(id_campus=id_campus)
            barras = info.pop("barras_png", [(0.9, (29, 78, 216))])

        svg_contenido: str = info.pop("svg")

        if fmt_norm == "svg":
            return {
                "media_type": "image/svg+xml",
                "content": svg_contenido,
                "metadata": info,
            }
        if fmt_norm == "png":
            png_bytes = self._generar_png_nativo(640, 360, barras)
            return {
                "media_type": "image/png",
                "content": png_bytes,
                "metadata": info,
            }
        return {
            "media_type": "application/json",
            "content": info,
            "metadata": info,
        }
