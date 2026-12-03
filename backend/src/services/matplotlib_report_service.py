"""Generador automatizado de las 3 graficas analiticas con Matplotlib (SVG, PNG y JSON) (#27)."""

from __future__ import annotations

import io
from pathlib import Path
from typing import Any

import matplotlib

# Backend headless sin dependencias de GUI para contenedores Docker y CI
matplotlib.use("Agg")
# Preservar elementos <text> legibles en SVG y evitar conversion a trazos
matplotlib.rcParams["svg.fonttype"] = "none"

from matplotlib.backends.backend_agg import FigureCanvasAgg  # noqa: E402
from matplotlib.figure import Figure  # noqa: E402
from matplotlib.patches import Patch  # noqa: E402

from src.domain.exceptions import RecursoNoEncontradoError, ValidacionDominioError  # noqa: E402
from src.services.mongo_aggregation_service import MongoAggregationService  # noqa: E402

TIPOS_GRAFICA_MAP: dict[str, str] = {
    "puntualidad": "puntualidad",
    "grafica-1": "puntualidad",
    "carga-academica": "carga-academica",
    "grafica-2": "carga-academica",
    "trafico-horario": "trafico-horario",
    "grafica-3": "trafico-horario",
}

FORMATOS_VALIDOS: set[str] = {"svg", "png", "json"}

COLOR_NAVY = "#1E3A8A"
COLOR_BLUE = "#2563EB"
COLOR_TEAL = "#0D9488"
COLOR_GREEN = "#10B981"
COLOR_RED = "#DC2626"
COLOR_TEXT = "#1E293B"
COLOR_MUTED = "#475569"
COLOR_BG = "#F8FAFC"
COLOR_GRID = "#CBD5E1"


class MatplotlibReportService:
    """Construye y exporta las 3 graficas analiticas reales con Matplotlib desde MongoDB."""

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
    def _estilizar_ejes(ax: Any, fig: Figure) -> None:
        """Aplica paleta institucional plana UAA sobre la figura y ejes de Matplotlib."""
        fig.patch.set_facecolor(COLOR_BG)
        ax.set_facecolor("#FFFFFF")
        ax.spines["top"].set_visible(False)
        ax.spines["right"].set_visible(False)
        ax.spines["left"].set_color(COLOR_MUTED)
        ax.spines["bottom"].set_color(COLOR_MUTED)
        ax.tick_params(colors=COLOR_TEXT, labelsize=9)
        ax.grid(axis="y", linestyle="--", linewidth=0.7, color=COLOR_GRID, alpha=0.8)
        ax.set_axisbelow(True)

    @staticmethod
    def _serializar_figura(fig: Figure, formato: str) -> bytes | str:
        """Renderiza la figura OO de Matplotlib en PNG binario o SVG textual sin estado global."""
        FigureCanvasAgg(fig)
        buffer = io.BytesIO()
        fig.savefig(
            buffer,
            format=formato,
            dpi=150,
            facecolor=fig.get_facecolor(),
            bbox_inches="tight",
            pad_inches=0.25,
        )
        raw = buffer.getvalue()
        buffer.close()
        if formato == "svg":
            return raw.decode("utf-8")
        return raw

    def _construir_figura_grafica_1(self, info: dict[str, Any]) -> Figure:
        """Construye la figura Matplotlib para Grafica 1 (Puntualidad por campus)."""
        fig = Figure(figsize=(8.4, 4.8), dpi=150)
        ax = fig.add_subplot(111)
        self._estilizar_ejes(ax, fig)

        datos_campus: list[dict[str, Any]] = info["datos_fuente"]
        ax.set_title(
            info["titulo"],
            fontsize=12,
            fontweight="bold",
            color=COLOR_NAVY,
            pad=16,
        )
        ax.set_xlabel(info["eje_x"], fontsize=10, fontweight="bold", color=COLOR_TEXT, labelpad=8)
        ax.set_ylabel(info["eje_y"], fontsize=10, fontweight="bold", color=COLOR_TEXT, labelpad=8)

        if not datos_campus:
            ax.text(
                0.5,
                0.5,
                "Sin entregas registradas para los filtros seleccionados",
                ha="center",
                va="center",
                transform=ax.transAxes,
                fontsize=11,
                color=COLOR_MUTED,
            )
            ax.set_xticks([])
            ax.set_yticks([])
            return fig

        etiquetas = info["etiquetas"]
        a_tiempo: list[int] = info["series"]["a_tiempo"]
        tardias: list[int] = info["series"]["tardias"]
        tasas_ok: list[float] = info["series"]["tasa_puntualidad_pct"]

        posiciones = list(range(len(etiquetas)))
        ancho = 0.34
        pos_ok = [p - ancho / 2 for p in posiciones]
        pos_tarde = [p + ancho / 2 for p in posiciones]

        barras_ok = ax.bar(
            pos_ok,
            a_tiempo,
            width=ancho,
            color=COLOR_GREEN,
            edgecolor="#065F46",
            linewidth=0.8,
            label="Entregas A Tiempo (A_TIEMPO)",
        )
        barras_tarde = ax.bar(
            pos_tarde,
            tardias,
            width=ancho,
            color=COLOR_RED,
            edgecolor="#991B1B",
            linewidth=0.8,
            label="Entregas Tardias (TARDIA)",
        )

        max_y = max([1, *a_tiempo, *tardias])
        ax.set_ylim(0, max_y * 1.22)
        ax.set_xticks(posiciones)
        ax.set_xticklabels(
            [
                f"{etq}\n(Prom. {d['promedio_calificacion']}/10)"
                for etq, d in zip(etiquetas, datos_campus, strict=True)
            ],
            fontsize=9.5,
            fontweight="bold",
        )

        for idx, bar in enumerate(barras_ok):
            val = a_tiempo[idx]
            pct = tasas_ok[idx]
            ax.text(
                bar.get_x() + bar.get_width() / 2,
                val + max_y * 0.025,
                f"{val} ({pct:.1f}%)",
                ha="center",
                va="bottom",
                fontsize=8.5,
                fontweight="bold",
                color="#065F46",
            )

        for idx, bar in enumerate(barras_tarde):
            val = tardias[idx]
            pct = round(100.0 - tasas_ok[idx], 1)
            ax.text(
                bar.get_x() + bar.get_width() / 2,
                val + max_y * 0.025,
                f"{val} ({pct:.1f}%)",
                ha="center",
                va="bottom",
                fontsize=8.5,
                fontweight="bold",
                color="#991B1B",
            )

        ax.legend(frameon=True, facecolor="#FFFFFF", edgecolor=COLOR_GRID, loc="upper right")
        return fig

    def _construir_figura_grafica_2(self, info: dict[str, Any]) -> Figure:
        """Construye la figura Matplotlib para Grafica 2 (Carga por asignatura y docente)."""
        datos_materias: list[dict[str, Any]] = info["datos_fuente"][:8]
        alto = max(4.6, 1.5 + (len(datos_materias) * 0.55))
        fig = Figure(figsize=(9.4, alto), dpi=150)
        ax = fig.add_subplot(111)
        self._estilizar_ejes(ax, fig)
        ax.grid(axis="y", visible=False)
        ax.grid(axis="x", linestyle="--", linewidth=0.7, color=COLOR_GRID, alpha=0.8)

        ax.set_title(
            info["titulo"],
            fontsize=11.5,
            fontweight="bold",
            color=COLOR_NAVY,
            pad=28,
        )
        ax.set_xlabel(info["eje_x"], fontsize=10, fontweight="bold", color=COLOR_TEXT, labelpad=8)
        ax.set_ylabel(info["eje_y"], fontsize=10, fontweight="bold", color=COLOR_TEXT, labelpad=8)

        if not datos_materias:
            ax.text(
                0.5,
                0.5,
                "Sin materias o tareas registradas para los filtros seleccionados",
                ha="center",
                va="center",
                transform=ax.transAxes,
                fontsize=11,
                color=COLOR_MUTED,
            )
            ax.set_xticks([])
            ax.set_yticks([])
            return fig

        orden = list(reversed(datos_materias))
        etiquetas_y = [
            f"{m['materia_clave']} ({m.get('docente_empleado', 'Sin docente')})\n"
            f"{str(m['departamento'])[:26]}"
            for m in orden
        ]
        valores_x = [float(m["ponderacion_acumulada"]) for m in orden]
        colores = [COLOR_NAVY if int(m["id_campus"]) == 1 else COLOR_TEAL for m in orden]
        posiciones = list(range(len(orden)))

        barras = ax.barh(
            posiciones,
            valores_x,
            height=0.62,
            color=colores,
            edgecolor="#0F172A",
            linewidth=0.5,
        )

        max_x = max([1.0, *valores_x])
        ax.set_xlim(0, max_x * 1.42)
        ax.set_yticks(posiciones)
        ax.set_yticklabels(etiquetas_y, fontsize=8.5, fontweight="bold")

        for idx, bar in enumerate(barras):
            mat = orden[idx]
            val = valores_x[idx]
            ax.text(
                val + (max_x * 0.02),
                bar.get_y() + bar.get_height() / 2,
                (
                    f"{mat['total_entregas']} ent. | {mat['tareas_asignadas']} tareas | "
                    f"{val:.0f} pts"
                ),
                va="center",
                ha="left",
                fontsize=8.3,
                fontweight="bold",
                color=COLOR_TEXT,
            )

        leyenda = [
            Patch(facecolor=COLOR_NAVY, label="Campus Central (id_campus=1)"),
            Patch(facecolor=COLOR_TEAL, label="Campus Sur (id_campus=2)"),
        ]
        ax.legend(
            handles=leyenda,
            frameon=True,
            facecolor="#FFFFFF",
            edgecolor=COLOR_GRID,
            loc="lower center",
            bbox_to_anchor=(0.5, 1.01),
            ncol=2,
            fontsize=8.8,
        )
        return fig

    def _construir_figura_grafica_3(self, info: dict[str, Any]) -> Figure:
        """Construye la figura Matplotlib para Grafica 3 (Picos de trafico por franja horaria)."""
        fig = Figure(figsize=(9.2, 4.8), dpi=150)
        ax = fig.add_subplot(111)
        self._estilizar_ejes(ax, fig)

        serie: list[dict[str, Any]] = info["datos_fuente"]
        horas = [int(s["franja_horaria"]) for s in serie]
        totales = [int(s["peticiones_totales"]) for s in serie]
        central = [int(s["peticiones_campus_central"]) for s in serie]
        sur = [int(s["peticiones_campus_sur"]) for s in serie]

        ax.set_title(
            info["titulo"],
            fontsize=11.5,
            fontweight="bold",
            color=COLOR_NAVY,
            pad=28,
        )
        ax.set_xlabel(info["eje_x"], fontsize=10, fontweight="bold", color=COLOR_TEXT, labelpad=8)
        ax.set_ylabel(info["eje_y"], fontsize=10, fontweight="bold", color=COLOR_TEXT, labelpad=8)

        # Franja critica de cierre de entregas (21:00 a 23:00)
        ax.axvspan(21, 23, color="#FEE2E2", alpha=0.65, label="Ventana critica de cierre (21h-23h)")

        ax.fill_between(horas, totales, color="#93C5FD", alpha=0.35)
        ax.plot(
            horas,
            totales,
            color=COLOR_NAVY,
            linewidth=2.4,
            marker="o",
            markersize=4,
            label="Total de peticiones/hora",
        )
        ax.plot(
            horas,
            central,
            color=COLOR_BLUE,
            linewidth=1.4,
            linestyle="--",
            label="Campus Central (id_campus=1)",
        )
        ax.plot(
            horas,
            sur,
            color=COLOR_TEAL,
            linewidth=1.4,
            linestyle=":",
            label="Campus Sur (id_campus=2)",
        )

        max_pet = max([1, *totales])
        ax.set_ylim(0, max_pet * 1.24)
        ax.set_xlim(0, 23.4)
        ticks_horas = [0, 3, 6, 9, 12, 15, 18, 21, 23]
        ax.set_xticks(ticks_horas)
        ax.set_xticklabels([f"{h:02d}:00" for h in ticks_horas], fontsize=8.5)

        hora_pico_num = int(str(info["hora_pico_saturacion"]).split(":")[0])
        max_pico = int(info["max_peticiones_en_hora_pico"])
        if max_pico > 0:
            ax.scatter([hora_pico_num], [max_pico], color=COLOR_RED, s=55, zorder=5)
            offset_x = max(0, hora_pico_num - 10)
            ax.annotate(
                f"Hora pico: {info['hora_pico_saturacion']} ({max_pico} peticiones/hora)",
                xy=(hora_pico_num, max_pico),
                xytext=(offset_x, max_pico * 1.09),
                arrowprops={"arrowstyle": "->", "color": COLOR_RED, "lw": 1.3},
                fontsize=8.5,
                fontweight="bold",
                color=COLOR_RED,
                bbox={"boxstyle": "round,pad=0.3", "facecolor": "#FFFFFF", "edgecolor": COLOR_RED},
            )

        ax.legend(
            frameon=True,
            facecolor="#FFFFFF",
            edgecolor=COLOR_GRID,
            loc="upper left",
            fontsize=8.5,
        )
        return fig

    def construir_datos_grafica_1_puntualidad(
        self,
        id_campus: int | None = None,
    ) -> dict[str, Any]:
        """Construye el modelo de datos de la Grafica 1 (Puntualidad)."""
        datos_campus = self._agg.calcular_tasa_puntualidad_por_campus(id_campus=id_campus)
        etiquetas = [str(d["nombre_campus"]) for d in datos_campus]
        a_tiempo = [int(d["entregas_a_tiempo"]) for d in datos_campus]
        tardias = [int(d["entregas_tardias"]) for d in datos_campus]
        tasas = [float(d["tasa_puntualidad_pct"]) for d in datos_campus]

        return {
            "tipo": "puntualidad",
            "motor_renderizado": "matplotlib",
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
        }

    def construir_datos_grafica_2_carga_academica(
        self,
        id_campus: int | None = None,
    ) -> dict[str, Any]:
        """Construye el modelo de datos de la Grafica 2 (Carga Academica y Docentes)."""
        datos_materias = self._agg.calcular_carga_academica_por_materia(id_campus=id_campus)
        etiquetas = [
            f"{m['materia_clave']} - {m.get('docente_empleado', 'Sin docente')} "
            f"({m['departamento']})"
            for m in datos_materias
        ]
        entregas = [int(m["total_entregas"]) for m in datos_materias]
        tareas = [int(m["tareas_asignadas"]) for m in datos_materias]
        ponderaciones = [float(m["ponderacion_acumulada"]) for m in datos_materias]

        return {
            "tipo": "carga-academica",
            "motor_renderizado": "matplotlib",
            "titulo": "Grafica 2: Distribucion de Carga Academica y Tareas por Asignatura/Docente",
            "eje_x": "Ponderacion Acumulada (pts) y Total de Entregas",
            "eje_y": "Asignatura, Docente y Departamento",
            "leyendas": ["Campus Central (id_campus=1)", "Campus Sur (id_campus=2)"],
            "etiquetas": etiquetas,
            "series": {
                "total_entregas": entregas,
                "tareas_asignadas": tareas,
                "ponderacion_acumulada": ponderaciones,
            },
            "datos_fuente": datos_materias,
        }

    def construir_datos_grafica_3_trafico_horario(
        self,
        id_campus: int | None = None,
    ) -> dict[str, Any]:
        """Construye el modelo de datos de la Grafica 3 (Picos de Trafico por Hora)."""
        trafico = self._agg.calcular_trafico_y_concurrencia_por_hora(id_campus=id_campus)
        serie: list[dict[str, Any]] = trafico["serie_horaria"]

        etiquetas = [str(s["etiqueta_hora"]) for s in serie]
        peticiones = [int(s["peticiones_totales"]) for s in serie]
        latencias = [float(s["latencia_promedio_ms"]) for s in serie]

        return {
            "tipo": "trafico-horario",
            "motor_renderizado": "matplotlib",
            "titulo": "Grafica 3: Picos de Trafico y Concurrencia de Entregas por Franja Horaria",
            "eje_x": "Franja Horaria del Dia (00:00 - 23:00 UTC)",
            "eje_y": "Peticiones por Franja Horaria",
            "leyendas": [
                "Total de peticiones/hora",
                "Campus Central (id_campus=1)",
                "Campus Sur (id_campus=2)",
            ],
            "hora_pico_saturacion": trafico["hora_pico_saturacion"],
            "max_peticiones_en_hora_pico": trafico["max_peticiones_en_hora_pico"],
            "etiquetas": etiquetas,
            "series": {
                "peticiones_totales": peticiones,
                "latencia_promedio_ms": latencias,
            },
            "datos_fuente": serie,
        }

    def generar_grafica(
        self,
        tipo: str,
        formato: str = "svg",
        id_campus: int | None = None,
    ) -> dict[str, Any]:
        """Genera la grafica solicitada con Matplotlib en formato SVG, PNG o JSON."""
        tipo_norm, fmt_norm = self._normalizar_tipo_y_formato(tipo, formato)

        if tipo_norm == "puntualidad":
            info = self.construir_datos_grafica_1_puntualidad(id_campus=id_campus)
            if fmt_norm == "json":
                return {"media_type": "application/json", "content": info, "metadata": info}
            fig = self._construir_figura_grafica_1(info)
        elif tipo_norm == "carga-academica":
            info = self.construir_datos_grafica_2_carga_academica(id_campus=id_campus)
            if fmt_norm == "json":
                return {"media_type": "application/json", "content": info, "metadata": info}
            fig = self._construir_figura_grafica_2(info)
        else:
            info = self.construir_datos_grafica_3_trafico_horario(id_campus=id_campus)
            if fmt_norm == "json":
                return {"media_type": "application/json", "content": info, "metadata": info}
            fig = self._construir_figura_grafica_3(info)

        contenido = self._serializar_figura(fig, fmt_norm)
        media_type = "image/svg+xml" if fmt_norm == "svg" else "image/png"
        return {
            "media_type": media_type,
            "content": contenido,
            "metadata": info,
        }

    def exportar_reportes_a_disco(
        self,
        directorio_salida: str | Path,
        formato: str = "png",
        id_campus: int | None = None,
    ) -> dict[str, Path]:
        """Exporta automaticamente las 3 graficas analiticas a disco para reportes."""
        _, fmt_norm = self._normalizar_tipo_y_formato("puntualidad", formato)
        if fmt_norm == "json":
            raise ValidacionDominioError(
                mensaje="La exportacion grafica a disco solo acepta formatos 'png' o 'svg'.",
                campo="formato",
            )

        out_dir = Path(directorio_salida)
        out_dir.mkdir(parents=True, exist_ok=True)
        generados: dict[str, Path] = {}

        for tipo in ("puntualidad", "carga-academica", "trafico-horario"):
            res = self.generar_grafica(tipo=tipo, formato=fmt_norm, id_campus=id_campus)
            destino = out_dir / f"grafica_{tipo}.{fmt_norm}"
            contenido = res["content"]
            if isinstance(contenido, bytes):
                destino.write_bytes(contenido)
            else:
                destino.write_text(str(contenido), encoding="utf-8")
            generados[tipo] = destino
        return generados
