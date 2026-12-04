import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../data/repositories/api_portal_repository.dart';
import 'course_card.dart';

// Carrusel horizontal de cursos con flechas para recorrer toda la lista
class CourseCarousel extends StatefulWidget {
  final List<MateriaApiModel> materias;
  final double anchoDisponible;
  final ValueChanged<MateriaApiModel> onMateriaTap;

  const CourseCarousel({
    super.key,
    required this.materias,
    required this.anchoDisponible,
    required this.onMateriaTap,
  });

  @override
  State<CourseCarousel> createState() => _CourseCarouselState();
}

class _CourseCarouselState extends State<CourseCarousel> {
  final ScrollController _controlador = ScrollController();
  bool _puedeRetroceder = false;
  bool _puedeAvanzar = false;

  @override
  void initState() {
    super.initState();
    _controlador.addListener(_actualizarFlechas);
    _programarActualizacion();
  }

  @override
  void didUpdateWidget(covariant CourseCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.materias != widget.materias ||
        oldWidget.anchoDisponible != widget.anchoDisponible) {
      _programarActualizacion();
    }
  }

  @override
  void dispose() {
    _controlador
      ..removeListener(_actualizarFlechas)
      ..dispose();
    super.dispose();
  }

  // Recalcula las flechas despues de que el contenido termina de medirse
  void _programarActualizacion() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _actualizarFlechas();
      }
    });
  }

  void _actualizarFlechas() {
    if (!_controlador.hasClients) {
      return;
    }
    final ScrollPosition posicion = _controlador.position;
    final bool retroceder = posicion.pixels > 4;
    final bool avanzar = posicion.pixels < posicion.maxScrollExtent - 4;
    if (retroceder != _puedeRetroceder || avanzar != _puedeAvanzar) {
      setState(() {
        _puedeRetroceder = retroceder;
        _puedeAvanzar = avanzar;
      });
    }
  }

  // Ancho comodo para mostrar varias tarjetas en escritorio y una en celular
  double _anchoTarjeta(double anchoDisponible) {
    if (anchoDisponible >= 1280) {
      return 330;
    }
    if (anchoDisponible >= 1000) {
      return 310;
    }
    if (anchoDisponible >= 700) {
      return 290;
    }
    return (anchoDisponible * 0.86).clamp(230, 320);
  }

  // Desplaza el carrusel una pagina visible en la direccion indicada
  void _mover(int direccion, double anchoTarjeta) {
    if (!_controlador.hasClients) {
      return;
    }
    final ScrollPosition posicion = _controlador.position;
    final int visibles =
        ((posicion.viewportDimension / (anchoTarjeta + 12)).floor()).clamp(
          1,
          3,
        );
    final double destino =
        (_controlador.offset + (direccion * (anchoTarjeta + 12) * visibles))
            .clamp(0.0, posicion.maxScrollExtent);
    _controlador.animateTo(
      destino,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeInOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool isDark = theme.brightness == Brightness.dark;
    final Color textSecondary = isDark
        ? AppColors.darkTextSecondary
        : AppColors.lightTextSecondary;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double anchoTarjeta = _anchoTarjeta(
          widget.anchoDisponible.isFinite
              ? widget.anchoDisponible
              : constraints.maxWidth,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Text(
                  '${widget.materias.length} cursos',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  key: const Key('inicio-cursos-anterior'),
                  onPressed: _puedeRetroceder
                      ? () => _mover(-1, anchoTarjeta)
                      : null,
                  tooltip: 'Cursos anteriores',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  key: const Key('inicio-cursos-siguiente'),
                  onPressed: _puedeAvanzar
                      ? () => _mover(1, anchoTarjeta)
                      : null,
                  tooltip: 'Cursos siguientes',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              key: const Key('inicio-cursos-lista'),
              controller: _controlador,
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (int i = 0; i < widget.materias.length; i++) ...<Widget>[
                    if (i > 0) const SizedBox(width: 12),
                    SizedBox(
                      width: anchoTarjeta,
                      child: CourseCard(
                        materia: widget.materias[i],
                        onTap: () => widget.onMateriaTap(widget.materias[i]),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
