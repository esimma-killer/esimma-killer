import 'package:esimma_frontend/core/navigation/destinos_app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NavegacionPortal: acciones del portal a destinos reales', () {
    test('La biblioteca abre la URL institucional externa', () {
      expect(
        NavegacionPortal.enlaceExternoPara(
          'Biblioteca Digital y Bases Cientificas',
        ),
        NavegacionPortal.urlBiblioteca,
      );
      expect(
        NavegacionPortal.destinoParaAccion(
          'Biblioteca Digital y Bases Cientificas',
        ),
        isNull,
      );
    });

    test('Las acciones academicas apuntan al modulo correcto', () {
      expect(
        NavegacionPortal.destinoParaAccion('Inscripcion y Carga Academica'),
        DestinoAula.inscripciones,
      );
      expect(
        NavegacionPortal.destinoParaAccion('Pagar Colegiatura en Linea'),
        DestinoAula.finanzas,
      );
      expect(
        NavegacionPortal.destinoParaAccion('Mi Horario y Materias'),
        DestinoAula.horario,
      );
      expect(
        NavegacionPortal.destinoParaAccion('Kardex y Calificaciones'),
        DestinoAula.kardex,
      );
      expect(
        NavegacionPortal.destinoParaAccion('Subir Tarea en Aula Virtual'),
        DestinoAula.tareas,
      );
      expect(
        NavegacionPortal.destinoParaAccion('Publicar Tarea o Aviso'),
        DestinoAula.tareasPublicar,
      );
      expect(
        NavegacionPortal.destinoParaAccion('Revisar Entregas Recibidas'),
        DestinoAula.tareasRevisar,
      );
      expect(
        NavegacionPortal.destinoParaAccion('Capturar Calificaciones de Acta'),
        DestinoAula.tareasRevisar,
      );
      expect(
        NavegacionPortal.destinoParaAccion('AULA VIRTUAL'),
        DestinoAula.inicio,
      );
      expect(NavegacionPortal.destinoParaAccion('E-SIIMA'), DestinoAula.siima);
    });

    test('Las acciones sin modulo se marcan como proximamente', () {
      expect(
        NavegacionPortal.destinoParaAccion('Reservar Laboratorio o Auditorio'),
        isNull,
      );
      expect(
        NavegacionPortal.destinoParaAccion('Beca Institucional de Excelencia'),
        isNull,
      );
      expect(
        NavegacionPortal.esProximamente('Reservar Laboratorio o Auditorio'),
        isTrue,
      );
    });
  });
}
