import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/usuario_sesion.dart';

// Panel de inicio adaptado al rol con indicadores y accesos rapidos reales
class InicioRolPanel extends StatelessWidget {
  final UsuarioSesion sesion;
  final int tareasPendientes;
  final int tareasPublicadas;
  final int entregasPorCalificar;
  final int materiasInscritas;
  final String promedioTexto;

  final VoidCallback onInscribir;
  final VoidCallback onPagar;
  final VoidCallback onHorario;
  final VoidCallback onKardex;
  final VoidCallback onTareas;
  final VoidCallback onPublicar;
  final VoidCallback onRevisar;
  final VoidCallback onCursos;

  const InicioRolPanel({
    super.key,
    required this.sesion,
    required this.tareasPendientes,
    required this.tareasPublicadas,
    required this.entregasPorCalificar,
    required this.materiasInscritas,
    required this.promedioTexto,
    required this.onInscribir,
    required this.onPagar,
    required this.onHorario,
    required this.onKardex,
    required this.onTareas,
    required this.onPublicar,
    required this.onRevisar,
    required this.onCursos,
  });

  bool get _esAlumno => sesion.rolBackend == 'estudiante';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return Card(
      key: const Key('inicio-rol-panel'),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _esAlumno ? 'Tu resumen academico' : 'Tu resumen docente',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _esAlumno
                          ? 'Consulta tus pendientes y accede a los modulos de Aula Virtual.'
                          : 'Revisa tu carga de trabajo y da seguimiento a las entregas.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryBlue.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    sesion.campusEtiqueta,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.secondaryBlue,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: _esAlumno
                  ? <Widget>[
                      _IndicadorRol(
                        icono: Icons.assignment_outlined,
                        etiqueta: 'Tareas pendientes',
                        valor: '$tareasPendientes',
                        valorKey: const Key('summary-tareas-value'),
                      ),
                      _IndicadorRol(
                        icono: Icons.how_to_reg_outlined,
                        etiqueta: 'Materias inscritas',
                        valor: '$materiasInscritas',
                        valorKey: const Key('summary-inscripciones-value'),
                      ),
                      _IndicadorRol(
                        icono: Icons.grade_outlined,
                        etiqueta: 'Promedio',
                        valor: promedioTexto,
                        valorKey: const Key('summary-promedio-value'),
                      ),
                    ]
                  : <Widget>[
                      _IndicadorRol(
                        icono: Icons.post_add_outlined,
                        etiqueta: 'Tareas publicadas',
                        valor: '$tareasPublicadas',
                        valorKey: const Key('summary-tareas-value'),
                      ),
                      _IndicadorRol(
                        icono: Icons.fact_check_outlined,
                        etiqueta: 'Entregas por calificar',
                        valor: '$entregasPorCalificar',
                        valorKey: const Key('summary-promedio-value'),
                      ),
                      _IndicadorRol(
                        icono: Icons.groups_outlined,
                        etiqueta: 'Grupos activos',
                        valor: '$materiasInscritas',
                        valorKey: const Key('summary-inscripciones-value'),
                      ),
                    ],
            ),
            const SizedBox(height: 16),
            Text(
              'Accesos rapidos',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _esAlumno
                  ? <Widget>[
                      _AccesoRapido(
                        key: const Key('inicio-acceso-inscribir'),
                        icono: Icons.how_to_reg_outlined,
                        texto: 'Inscribirme',
                        onTap: onInscribir,
                        destacado: true,
                      ),
                      _AccesoRapido(
                        key: const Key('inicio-acceso-pagar'),
                        icono: Icons.payments_outlined,
                        texto: 'Pagar colegiatura',
                        onTap: onPagar,
                      ),
                      _AccesoRapido(
                        key: const Key('inicio-acceso-horario'),
                        icono: Icons.schedule_outlined,
                        texto: 'Mi horario',
                        onTap: onHorario,
                      ),
                      _AccesoRapido(
                        key: const Key('inicio-acceso-kardex'),
                        icono: Icons.school_outlined,
                        texto: 'Kardex',
                        onTap: onKardex,
                      ),
                      _AccesoRapido(
                        key: const Key('inicio-acceso-tareas'),
                        icono: Icons.assignment_outlined,
                        texto: 'Mis tareas',
                        onTap: onTareas,
                      ),
                    ]
                  : <Widget>[
                      _AccesoRapido(
                        key: const Key('inicio-acceso-publicar'),
                        icono: Icons.post_add_outlined,
                        texto: 'Publicar tarea',
                        onTap: onPublicar,
                        destacado: true,
                      ),
                      _AccesoRapido(
                        key: const Key('inicio-acceso-revisar'),
                        icono: Icons.fact_check_outlined,
                        texto: 'Revisar entregas',
                        onTap: onRevisar,
                      ),
                      _AccesoRapido(
                        key: const Key('inicio-acceso-cursos-docente'),
                        icono: Icons.menu_book_outlined,
                        texto: 'Mis cursos',
                        onTap: onCursos,
                      ),
                    ],
            ),
          ],
        ),
      ),
    );
  }
}

// Indicador compacto del panel por rol
class _IndicadorRol extends StatelessWidget {
  final IconData icono;
  final String etiqueta;
  final String valor;
  final Key? valorKey;

  const _IndicadorRol({
    required this.icono,
    required this.etiqueta,
    required this.valor,
    this.valorKey,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    return Container(
      width: 190,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? AppColors.darkSurfaceMuted
            : AppColors.lightSurfaceMuted,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(icono, size: 20, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  valor,
                  key: valorKey,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  etiqueta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isDark
                        ? AppColors.darkTextSecondary
                        : AppColors.lightTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Boton compacto de acceso rapido
class _AccesoRapido extends StatelessWidget {
  final IconData icono;
  final String texto;
  final VoidCallback onTap;
  final bool destacado;

  const _AccesoRapido({
    super.key,
    required this.icono,
    required this.texto,
    required this.onTap,
    this.destacado = false,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ButtonStyle estilo = FilledButton.styleFrom(
      elevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      backgroundColor: destacado ? AppColors.accentCrimson : null,
      foregroundColor: destacado
          ? Colors.white
          : (theme.brightness == Brightness.dark
                ? AppColors.darkTextPrimary
                : AppColors.primaryNavy),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );

    if (destacado) {
      return FilledButton.icon(
        onPressed: onTap,
        style: estilo,
        icon: Icon(icono, size: 16),
        label: Text(texto),
      );
    }

    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      icon: Icon(icono, size: 16),
      label: Text(texto),
    );
  }
}
