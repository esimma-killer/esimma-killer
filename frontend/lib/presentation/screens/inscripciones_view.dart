import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/repositories/api_portal_repository.dart';
import '../../domain/entities/usuario_sesion.dart';
import '../../domain/exceptions/api_exception.dart';
import '../widgets/empty_state_card.dart';

// Vista de inscripciones con catalogo de materias, carga academica y confirmacion
class InscripcionesView extends StatefulWidget {
  final UsuarioSesion sesion;
  final ApiPortalRepository repository;
  final List<MateriaApiModel> materias;
  final List<InscripcionApiModel> inscripciones;
  final String periodo;
  final Future<void> Function() onActualizar;

  const InscripcionesView({
    super.key,
    required this.sesion,
    required this.repository,
    required this.materias,
    required this.inscripciones,
    required this.periodo,
    required this.onActualizar,
  });

  @override
  State<InscripcionesView> createState() => _InscripcionesViewState();
}

class _InscripcionesViewState extends State<InscripcionesView> {
  final TextEditingController _busquedaController = TextEditingController();
  String _consulta = '';
  FiltroCursos _filtro = FiltroCursos.miCampus;
  bool _enviando = false;

  @override
  void dispose() {
    _busquedaController.dispose();
    super.dispose();
  }

  // Matricula usada por el backend para identificar al alumno
  String get _matriculaUsuario {
    final String matricula = widget.sesion.matricula?.trim() ?? '';
    if (matricula.isNotEmpty) return matricula;
    return widget.sesion.correoInstitucional;
  }

  // Inscripciones activas del usuario autenticado
  List<InscripcionApiModel> get _miCarga {
    return widget.inscripciones
        .where(
          (InscripcionApiModel inscripcion) =>
              inscripcion.estaActiva &&
              CursoHelpers.esUsuarioActual(inscripcion, widget.sesion),
        )
        .toList(growable: false);
  }

  // Materias filtradas por busqueda y criterio de cupo/campus
  List<MateriaApiModel> get _materiasFiltradas {
    return CursoHelpers.filtrarMaterias(
      materias: widget.materias,
      consulta: _consulta,
      filtro: _filtro,
      idCampusUsuario: widget.sesion.idCampus,
    );
  }

  bool _yaInscrito(MateriaApiModel materia) {
    return _miCarga.any(
      (InscripcionApiModel inscripcion) =>
          inscripcion.materiaClave.toUpperCase() == materia.clave.toUpperCase(),
    );
  }

  // Solicita confirmacion y registra la inscripcion en el backend
  Future<void> _inscribir(MateriaApiModel materia) async {
    if (_enviando) {
      return;
    }

    final bool? confirmado = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Confirmar inscripcion'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                '${materia.clave} - ${materia.nombre}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Text(
                'Periodo: ${widget.periodo.isEmpty ? 'Actual' : widget.periodo}\n'
                'Campus: ${materia.campusNombre}\n'
                'Creditos: ${materia.creditos}\n'
                'Lugares disponibles: ${materia.lugaresDisponibles}',
              ),
              const SizedBox(height: 12),
              const Text(
                'Al confirmar se generara un folio de inscripcion y se descontara un lugar del cupo.',
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              key: const Key('inscripcion-cancel-button'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              key: const Key('inscripcion-confirm-button'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Inscribirme'),
            ),
          ],
        );
      },
    );

    if (confirmado != true || !mounted) {
      return;
    }

    setState(() {
      _enviando = true;
    });

    final String folio = 'INS-${DateTime.now().millisecondsSinceEpoch}';
    try {
      final Map<String, dynamic> respuesta = await widget.repository
          .crearInscripcion(
            folio: folio,
            alumnoMatricula: _matriculaUsuario,
            materiaClave: materia.clave,
            periodo: widget.periodo,
          );
      if (!mounted) {
        return;
      }
      await widget.onActualizar();
      if (!mounted) {
        return;
      }
      final int cupoRestante =
          (respuesta['cupo_restante'] as num?)?.toInt() ??
          (materia.lugaresDisponibles > 0 ? materia.lugaresDisponibles - 1 : 0);
      await _mostrarResultado(
        exitoso: true,
        titulo: 'Inscripcion registrada',
        folio: (respuesta['folio'] ?? folio).toString(),
        detalle:
            '${materia.clave} - ${materia.nombre}\nCupo restante: $cupoRestante',
      );
    } on ApiException catch (excepcion) {
      if (!mounted) {
        return;
      }
      await _mostrarResultado(
        exitoso: false,
        titulo: 'No fue posible inscribirte',
        folio: folio,
        detalle: excepcion.message,
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      await _mostrarResultado(
        exitoso: false,
        titulo: 'No fue posible inscribirte',
        folio: folio,
        detalle: 'Ocurrio un problema al registrar la inscripcion.',
      );
    } finally {
      if (mounted) {
        setState(() {
          _enviando = false;
        });
      }
    }
  }

  // Dialogo de resultado con folio y detalle
  Future<void> _mostrarResultado({
    required bool exitoso,
    required String titulo,
    required String folio,
    required String detalle,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          key: const Key('inscripcion-resultado'),
          title: Row(
            children: <Widget>[
              Icon(
                exitoso ? Icons.check_circle_outline : Icons.error_outline,
                color: exitoso ? AppColors.statusActive : AppColors.statusError,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(titulo)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (exitoso) ...<Widget>[
                const Text(
                  'Folio de inscripcion',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                SelectableText(folio),
                const SizedBox(height: 10),
              ],
              Text(detalle),
            ],
          ),
          actions: <Widget>[
            FilledButton(
              key: const Key('inscripcion-resultado-cerrar'),
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final List<MateriaApiModel> filtradas = _materiasFiltradas;
    final List<InscripcionApiModel> miCarga = _miCarga;

    return SingleChildScrollView(
      key: const Key('inscripciones-view'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Inscripciones',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.periodo.isEmpty
                    ? 'Carga academica del periodo actual'
                    : 'Carga academica del ciclo ${widget.periodo}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: <Widget>[
                  _ResumenInscripcion(
                    icono: Icons.how_to_reg_outlined,
                    etiqueta: 'Materias inscritas',
                    valor: '${miCarga.length}',
                  ),
                  _ResumenInscripcion(
                    icono: Icons.school_outlined,
                    etiqueta: 'Creditos inscritos',
                    valor: '${_creditosInscritos(miCarga)}',
                  ),
                  _ResumenInscripcion(
                    icono: Icons.event_available_outlined,
                    etiqueta: 'Lugares disponibles',
                    valor:
                        '${filtradas.fold<int>(0, (int total, MateriaApiModel materia) => total + materia.lugaresDisponibles)}',
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Mi carga academica',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              if (miCarga.isEmpty)
                const EmptyStateCard(
                  key: Key('mi-carga-vacia'),
                  icon: Icons.how_to_reg_outlined,
                  titulo: 'No tienes materias inscritas',
                  descripcion:
                      'Selecciona una materia del catalogo y confirma tu inscripcion para agregarla a tu carga academica.',
                )
              else
                Wrap(
                  key: const Key('mi-carga-lista'),
                  spacing: 8,
                  runSpacing: 8,
                  children: miCarga
                      .map(
                        (InscripcionApiModel inscripcion) => Chip(
                          avatar: const Icon(Icons.check_circle, size: 16),
                          label: Text(
                            '${inscripcion.materiaClave} - ${inscripcion.materiaNombre}',
                          ),
                        ),
                      )
                      .toList(),
                ),
              const SizedBox(height: 22),
              Text(
                'Catalogo de materias',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('inscripciones-search'),
                controller: _busquedaController,
                onChanged: (String value) {
                  setState(() {
                    _consulta = value;
                  });
                },
                decoration: InputDecoration(
                  hintText: 'Buscar por clave o nombre de materia',
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: <Widget>[
                  _FiltroChip(
                    etiqueta: 'Mi campus',
                    activo: _filtro == FiltroCursos.miCampus,
                    onTap: () => setState(() {
                      _filtro = FiltroCursos.miCampus;
                    }),
                  ),
                  _FiltroChip(
                    etiqueta: 'Con cupo',
                    activo: _filtro == FiltroCursos.conCupo,
                    onTap: () => setState(() {
                      _filtro = FiltroCursos.conCupo;
                    }),
                  ),
                  _FiltroChip(
                    etiqueta: 'Todas',
                    activo: _filtro == FiltroCursos.todas,
                    onTap: () => setState(() {
                      _filtro = FiltroCursos.todas;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (filtradas.isEmpty)
                const EmptyStateCard(
                  key: Key('inscripciones-vacio'),
                  icon: Icons.menu_book_outlined,
                  titulo: 'No hay materias con estos filtros',
                  descripcion:
                      'Cambia la busqueda o el filtro para consultar el resto del catalogo.',
                )
              else
                LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    final int columnas = constraints.maxWidth >= 1100 ? 2 : 1;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: filtradas.map((MateriaApiModel materia) {
                        final double ancho = columnas == 2
                            ? (constraints.maxWidth - 12) / 2
                            : constraints.maxWidth;
                        return SizedBox(
                          width: ancho,
                          child: _MateriaInscripcionCard(
                            materia: materia,
                            yaInscrito: _yaInscrito(materia),
                            enviando: _enviando,
                            onInscribir: () => _inscribir(materia),
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  int _creditosInscritos(List<InscripcionApiModel> miCarga) {
    int total = 0;
    for (final InscripcionApiModel inscripcion in miCarga) {
      for (final MateriaApiModel materia in widget.materias) {
        if (materia.clave.toUpperCase() ==
            inscripcion.materiaClave.toUpperCase()) {
          total += materia.creditos;
          break;
        }
      }
    }
    return total;
  }
}

// Tarjeta compacta de resumen de inscripcion
class _ResumenInscripcion extends StatelessWidget {
  final IconData icono;
  final String etiqueta;
  final String valor;

  const _ResumenInscripcion({
    required this.icono,
    required this.etiqueta,
    required this.valor,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    return Container(
      width: 210,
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

// Chip de filtro del catalogo de inscripciones
class _FiltroChip extends StatelessWidget {
  final String etiqueta;
  final bool activo;
  final VoidCallback onTap;

  const _FiltroChip({
    required this.etiqueta,
    required this.activo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return ChoiceChip(
      label: Text(etiqueta),
      selected: activo,
      showCheckmark: false,
      onSelected: (_) => onTap(),
      selectedColor: theme.colorScheme.primary,
      labelStyle: theme.textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: activo ? theme.colorScheme.onPrimary : null,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );
  }
}

// Tarjeta de materia con accion de inscripcion
class _MateriaInscripcionCard extends StatelessWidget {
  final MateriaApiModel materia;
  final bool yaInscrito;
  final bool enviando;
  final VoidCallback onInscribir;

  const _MateriaInscripcionCard({
    required this.materia,
    required this.yaInscrito,
    required this.enviando,
    required this.onInscribir,
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    final bool disponible =
        materia.tieneCupoDisponible &&
        materia.lugaresDisponibles > 0 &&
        !yaInscrito;

    return Card(
      key: ValueKey<String>('materia-inscripcion-${materia.clave}'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        materia.nombre,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${materia.clave} - ${materia.campusNombre}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (disponible
                                ? AppColors.statusActive
                                : AppColors.statusWarning)
                            .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    yaInscrito
                        ? 'Inscrito'
                        : (disponible ? 'Con cupo' : 'Sin cupo'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: disponible
                          ? AppColors.statusActive
                          : AppColors.statusWarning,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 14,
              runSpacing: 6,
              children: <Widget>[
                _DatoMateria(
                  icono: Icons.school_outlined,
                  texto: '${materia.creditos} creditos',
                ),
                _DatoMateria(
                  icono: Icons.event_seat_outlined,
                  texto:
                      '${materia.lugaresDisponibles} de ${materia.cupoMaximo} lugares',
                ),
              ],
            ),
            if (materia.prerrequisitos.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                'Prerrequisitos: ${materia.prerrequisitos.join(', ')}',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                key: ValueKey<String>('inscribirme-${materia.clave}'),
                onPressed: disponible && !enviando ? onInscribir : null,
                icon: const Icon(Icons.how_to_reg_outlined, size: 16),
                label: Text(yaInscrito ? 'Ya inscrito' : 'Inscribirme'),
                style: FilledButton.styleFrom(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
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

// Dato compacto con icono para las tarjetas de materia
class _DatoMateria extends StatelessWidget {
  final IconData icono;
  final String texto;

  const _DatoMateria({required this.icono, required this.texto});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color color = theme.brightness == Brightness.dark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icono, size: 14, color: color),
        const SizedBox(width: 4),
        Text(texto, style: theme.textTheme.labelSmall?.copyWith(color: color)),
      ],
    );
  }
}
