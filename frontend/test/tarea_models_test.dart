import 'package:esimma_frontend/domain/entities/tarea_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TareaApiModel', () {
    test('parsea el contrato completo de una tarea', () {
      final TareaApiModel tarea = TareaApiModel.fromJson(<String, dynamic>{
        'id_tarea': 'TAR-001',
        'materia_clave': 'ISC-601',
        'materia_nombre': 'Bases de Datos Distribuidas',
        'titulo': 'Practica de fragmentacion',
        'descripcion': 'Documenta el sharding por campus.',
        'fecha_limite': '2026-12-04T23:59:00Z',
        'ponderacion': 20,
        'id_campus': 1,
        'estado': 'PENDIENTE',
        'es_demo': true,
      });

      expect(tarea.idTarea, 'TAR-001');
      expect(tarea.materiaNombre, 'Bases de Datos Distribuidas');
      expect(tarea.fechaLimite, DateTime.utc(2026, 12, 4, 23, 59));
      expect(tarea.ponderacion, 20);
      expect(tarea.estado, EstadoTarea.pendiente);
      expect(tarea.esDemo, isTrue);
    });

    test('deduce el estado cuando el backend no lo envia', () {
      final TareaApiModel entregada = TareaApiModel.fromJson(<String, dynamic>{
        'id_tarea': 'TAR-002',
        'materia_clave': 'ISC-605',
        'fecha_limite': '2026-12-04T23:59:00Z',
        'ponderacion': 15,
        'id_campus': 1,
        'id_entrega': 'ENT-002',
      });
      final TareaApiModel calificada = TareaApiModel.fromJson(<String, dynamic>{
        'id_tarea': 'TAR-003',
        'materia_clave': 'ISC-601',
        'fecha_limite': '2026-12-04T23:59:00Z',
        'ponderacion': 10,
        'id_campus': 1,
        'calificacion': 9.2,
      });
      final TareaApiModel pendiente = TareaApiModel.fromJson(<String, dynamic>{
        'id_tarea': 'TAR-004',
        'materia_clave': 'ISC-610',
        'fecha_limite': '2026-12-04T23:59:00Z',
        'ponderacion': 10,
        'id_campus': 1,
      });

      expect(entregada.estado, EstadoTarea.entregada);
      expect(calificada.estado, EstadoTarea.calificada);
      expect(calificada.estaCalificada, isTrue);
      expect(pendiente.estado, EstadoTarea.pendiente);
    });

    test('identifica tareas vencidas y permite copiar cambios de estado', () {
      final TareaApiModel tarea = TareaApiModel(
        idTarea: 'TAR-005',
        materiaClave: 'ISC-610',
        materiaNombre: 'Redes',
        titulo: 'Laboratorio',
        descripcion: '',
        fechaLimite: DateTime.utc(2026, 12, 1),
        ponderacion: 10,
        idCampus: 1,
        estado: EstadoTarea.pendiente,
      );

      expect(tarea.estaVencida(DateTime.utc(2026, 12, 2)), isTrue);
      final TareaApiModel entregada = tarea.copyWith(
        estado: EstadoTarea.entregada,
        idEntrega: 'ENT-100',
      );
      expect(entregada.estado, EstadoTarea.entregada);
      expect(entregada.idEntrega, 'ENT-100');
    });
  });

  group('EntregaApiModel', () {
    test('parsea puntualidad, hash y version corta', () {
      final EntregaApiModel entrega =
          EntregaApiModel.fromJson(<String, dynamic>{
            'id_entrega': 'ENT-001',
            'id_tarea': 'TAR-001',
            'alumno_matricula': 'ID345678',
            'archivo_url': 'https://demo.uaa.mx/entrega.pdf',
            'fecha_entrega': '2026-12-02T10:00:00Z',
            'hash_sha256': 'a' * 64,
            'estado_entrega': 'A_TIEMPO',
          });

      expect(entrega.estadoPuntualidad, EstadoPuntualidad.aTiempo);
      expect(entrega.hashSha256.length, 64);
      expect(entrega.hashCorto.endsWith('...'), isTrue);
      expect(entrega.hashCorto.length, 15);
    });

    test('reconoce una entrega tardia', () {
      final EntregaApiModel entrega =
          EntregaApiModel.fromJson(<String, dynamic>{
            'id_entrega': 'ENT-002',
            'id_tarea': 'TAR-002',
            'fecha_entrega': '2026-12-02T10:00:00Z',
            'hash_sha256': 'b' * 64,
            'estado_entrega': 'TARDIA',
          });

      expect(entrega.estadoPuntualidad, EstadoPuntualidad.tardia);
    });
  });

  group('Calificaciones', () {
    test('calcula promedio y materias aprobadas', () {
      final ResumenCalificaciones resumen = ResumenCalificaciones(
        <CalificacionApiModel>[
          CalificacionApiModel.fromJson(<String, dynamic>{
            'materia_clave': 'ISC-601',
            'materia_nombre': 'Bases de Datos',
            'periodo': '2026-2',
            'valor_ponderado': 9.0,
            'esta_aprobada': true,
          }),
          CalificacionApiModel.fromJson(<String, dynamic>{
            'materia_clave': 'ISC-605',
            'materia_nombre': 'Ingenieria de Software',
            'periodo': '2026-2',
            'valor_ponderado': 7.5,
            'esta_aprobada': true,
          }),
          CalificacionApiModel.fromJson(<String, dynamic>{
            'materia_clave': 'ISC-610',
            'materia_nombre': 'Redes',
            'periodo': '2026-2',
            'valor_ponderado': 5.0,
            'esta_aprobada': false,
          }),
        ],
      );

      expect(resumen.promedio, closeTo(7.166, 0.001));
      expect(resumen.aprobadas, 2);
    });

    test('devuelve promedio cero sin calificaciones', () {
      const ResumenCalificaciones resumen = ResumenCalificaciones(
        <CalificacionApiModel>[],
      );

      expect(resumen.promedio, 0);
      expect(resumen.aprobadas, 0);
    });
  });
}
