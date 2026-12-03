import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/repositories/api_portal_repository.dart';
import '../../domain/entities/usuario_sesion.dart';
import '../../domain/exceptions/api_exception.dart';
import '../widgets/empty_state_card.dart';

// Panel de analitica institucional para coordinacion
class AnaliticaView extends StatefulWidget {
  final UsuarioSesion sesion;
  final ApiPortalRepository repository;

  const AnaliticaView({
    super.key,
    required this.sesion,
    required this.repository,
  });

  @override
  State<AnaliticaView> createState() => _AnaliticaViewState();
}

class _AnaliticaViewState extends State<AnaliticaView> {
  bool _cargando = true;
  String? _error;
  Map<String, dynamic> _metricas = <String, dynamic>{};

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final Map<String, dynamic> metricas = await widget.repository
          .obtenerMetricasAnalitica(idCampus: widget.sesion.idCampus);
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _metricas = metricas;
      });
    } on ApiException catch (excepcion) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _error = excepcion.message;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _cargando = false;
        _error = 'No fue posible cargar los indicadores institucionales.';
      });
    }
  }

  int _entregasATiempo() {
    final Object? filas = _metricas['puntualidad_entregas'];
    if (filas is! List<dynamic>) {
      return 0;
    }
    int total = 0;
    for (final Object? fila in filas) {
      if (fila is Map<String, dynamic>) {
        total += (fila['entregas_a_tiempo'] as num?)?.toInt() ?? 0;
      }
    }
    return total;
  }

  int _entregasTardias() {
    final Object? filas = _metricas['puntualidad_entregas'];
    if (filas is! List<dynamic>) {
      return 0;
    }
    int total = 0;
    for (final Object? fila in filas) {
      if (fila is Map<String, dynamic>) {
        total += (fila['entregas_tardias'] as num?)?.toInt() ?? 0;
      }
    }
    return total;
  }

  int _materiasConCarga() {
    final Object? filas = _metricas['carga_academica_materias'];
    return filas is List<dynamic> ? filas.length : 0;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final int aTiempo = _entregasATiempo();
    final int tardias = _entregasTardias();
    final int total = aTiempo + tardias;
    final int puntualidad = total == 0
        ? 0
        : ((aTiempo / total) * 100).round();

    return SingleChildScrollView(
      key: const Key('analitica-view'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Analitica institucional',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Indicadores de puntualidad, carga academica y trafico del campus.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              if (_cargando)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_error != null)
                EmptyStateCard(
                  key: const Key('analitica-error'),
                  icon: Icons.cloud_off_outlined,
                  titulo: 'No se pudieron cargar los indicadores',
                  descripcion: _error!,
                  etiquetaAccion: 'Reintentar',
                  accionKey: const Key('analitica-retry-button'),
                  onAccion: _cargar,
                )
              else ...<Widget>[
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: <Widget>[
                    _Indicador(
                      icono: Icons.timer_outlined,
                      etiqueta: 'Puntualidad de entregas',
                      valor: '$puntualidad%',
                    ),
                    _Indicador(
                      icono: Icons.check_circle_outline,
                      etiqueta: 'Entregas a tiempo',
                      valor: '$aTiempo',
                    ),
                    _Indicador(
                      icono: Icons.schedule_outlined,
                      etiqueta: 'Entregas tardias',
                      valor: '$tardias',
                    ),
                    _Indicador(
                      icono: Icons.menu_book_outlined,
                      etiqueta: 'Materias con carga',
                      valor: '$_materiasConCarga()',
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    final bool dosColumnas = constraints.maxWidth >= 1000;
                    final List<String> tipos = <String>[
                      'puntualidad',
                      'carga-academica',
                      'trafico-horario',
                    ];
                    final List<String> titulos = <String>[
                      'Puntualidad de entregas',
                      'Carga academica por materia',
                      'Trafico por franja horaria',
                    ];
                    return Wrap(
                      spacing: 14,
                      runSpacing: 14,
                      children: <Widget>[
                        for (int i = 0; i < tipos.length; i++)
                          SizedBox(
                            width: dosColumnas
                                ? (constraints.maxWidth - 14) / 2
                                : constraints.maxWidth,
                            child: _GraficaCard(
                              titulo: titulos[i],
                              url: widget.repository.urlGraficaAnalitica(
                                tipos[i],
                                idCampus: widget.sesion.idCampus,
                              ),
                              token: widget.sesion.token,
                              clave: tipos[i],
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// Tarjeta de indicador numerico
class _Indicador extends StatelessWidget {
  final IconData icono;
  final String etiqueta;
  final String valor;

  const _Indicador({
    required this.icono,
    required this.etiqueta,
    required this.valor,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    return Container(
      width: 235,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
        ),
      ),
      child: Row(
        children: <Widget>[
          Icon(icono, size: 22, color: theme.colorScheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  valor,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  etiqueta,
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

// Tarjeta con una grafica PNG generada por el backend
class _GraficaCard extends StatelessWidget {
  final String titulo;
  final String url;
  final String token;
  final String clave;

  const _GraficaCard({
    required this.titulo,
    required this.url,
    required this.token,
    required this.clave,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              titulo,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            AspectRatio(
              aspectRatio: 16 / 9,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Image.network(
                  url,
                  key: ValueKey<String>('analitica-grafica-$clave'),
                  headers: <String, String>{
                    'Authorization': 'Bearer $token',
                  },
                  fit: BoxFit.contain,
                  errorBuilder:
                      (
                        BuildContext context,
                        Object error,
                        StackTrace? stackTrace,
                      ) => Container(
                        alignment: Alignment.center,
                        color: theme.brightness == Brightness.dark
                            ? AppColors.darkSurfaceMuted
                            : AppColors.lightSurfaceMuted,
                        child: Text(
                          'Grafica no disponible',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
