import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../domain/entities/usuario_sesion.dart';

// Pantalla informativa de E-SIIMA para separar el modulo administrativo de Aula Virtual
class SiimaPlaceholderScreen extends StatelessWidget {
  final UsuarioSesion sesion;
  final bool isDarkMode;
  final VoidCallback onToggleTheme;
  final VoidCallback onCerrarSesion;
  final VoidCallback onAbrirPortalPublico;

  const SiimaPlaceholderScreen({
    super.key,
    required this.sesion,
    required this.isDarkMode,
    required this.onToggleTheme,
    required this.onCerrarSesion,
    required this.onAbrirPortalPublico,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return Scaffold(
      key: const Key('siima-placeholder-screen'),
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          key: const Key('siima-back-button'),
          tooltip: 'Volver al portal',
          onPressed: onAbrirPortalPublico,
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('E-SIIMA'),
        actions: <Widget>[
          IconButton(
            key: const Key('siima-theme-toggle'),
            tooltip: isDarkMode
                ? 'Cambiar a modo claro'
                : 'Cambiar a modo oscuro',
            onPressed: onToggleTheme,
            icon: Icon(
              isDarkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
          ),
          IconButton(
            key: const Key('siima-logout-button'),
            tooltip: 'Cerrar sesion',
            onPressed: onCerrarSesion,
            icon: const Icon(Icons.logout_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double padding = constraints.maxWidth < 700 ? 16 : 28;
            final bool dosColumnas = constraints.maxWidth >= 900;
            final double cardWidth = dosColumnas
                ? (constraints.maxWidth - (padding * 2) - 14) / 2
                : constraints.maxWidth - (padding * 2);

            return SingleChildScrollView(
              padding: EdgeInsets.all(padding),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _buildHero(theme, textSecondary),
                      const SizedBox(height: 20),
                      Text(
                        'Modulos administrativos',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Una vista previa de lo que se integrara en una siguiente etapa.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 14,
                        runSpacing: 14,
                        children: <Widget>[
                          _ModuloPreview(
                            ancho: cardWidth,
                            icono: Icons.app_registration_outlined,
                            titulo: 'Inscripciones',
                            descripcion:
                                'Consulta de periodos, alta de materias y comprobantes.',
                          ),
                          _ModuloPreview(
                            ancho: cardWidth,
                            icono: Icons.schedule_outlined,
                            titulo: 'Horarios',
                            descripcion:
                                'Horario escolar, aulas asignadas y calendario del semestre.',
                          ),
                          _ModuloPreview(
                            ancho: cardWidth,
                            icono: Icons.volunteer_activism_outlined,
                            titulo: 'Puntos humanistas',
                            descripcion:
                                'Registro y seguimiento de actividades con credito humanista.',
                          ),
                          _ModuloPreview(
                            ancho: cardWidth,
                            icono: Icons.campaign_outlined,
                            titulo: 'Anuncios y tramites',
                            descripcion:
                                'Comunicados institucionales, documentos y servicios escolares.',
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              const Icon(
                                Icons.info_outline,
                                size: 20,
                                color: AppColors.statusWarning,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'E-SIIMA se encuentra en preparacion. Aula Virtual sigue disponible para tareas, entregas y calificaciones.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: textSecondary,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  // Encabezado institucional con rol y campus detectados
  Widget _buildHero(ThemeData theme, Color textSecondary) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(
                    Icons.account_balance_outlined,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'E-SIIMA',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        'Sistema Institucional de Informacion y Administracion',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.topStripBackground,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: AppColors.lightBorder),
                  ),
                  child: const Text(
                    'Proximamente',
                    style: TextStyle(
                      color: AppColors.primaryNavy,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'Hola, ${sesion.rolEtiqueta}',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${sesion.correoInstitucional} | ${sesion.campusEtiqueta}',
              style: theme.textTheme.bodySmall?.copyWith(color: textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

// Tarjeta de modulo futuro, sin acciones ni backend
class _ModuloPreview extends StatelessWidget {
  final double ancho;
  final IconData icono;
  final String titulo;
  final String descripcion;

  const _ModuloPreview({
    required this.ancho,
    required this.icono,
    required this.titulo,
    required this.descripcion,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return SizedBox(
      width: ancho,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(icono, size: 22, color: theme.colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            titulo,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Text(
                          'En preparacion',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      descripcion,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
