import 'package:esimma_frontend/domain/entities/usuario_sesion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  UsuarioSesion sesion({
    String? nombre,
    String correo = 'alumno.central@edu.uaa.mx',
    String rol = 'estudiante',
  }) {
    return UsuarioSesion(
      idUsuario: '1001',
      nombreCompleto: nombre,
      correoInstitucional: correo,
      rolBackend: rol,
      idCampus: 1,
      token: 'token',
      expiraEn: DateTime.now().add(const Duration(hours: 8)),
    );
  }

  test('prioriza el nombre entregado por el backend', () {
    expect(
      sesion(nombre: 'Francisco Vallin Hernandez').nombreVisible,
      'Francisco Vallin Hernandez',
    );
  });

  test('deriva un nombre legible para docentes sin nombre en el backend', () {
    expect(
      sesion(
        correo: 'francisco.sanchez@edu.uaa.mx',
        rol: 'profesor',
      ).nombreVisible,
      'Francisco Sanchez',
    );
  });

  test('deriva un nombre legible para alumnos generados', () {
    expect(
      sesion(
        correo: 'al000001@edu.uaa.mx',
        rol: 'estudiante',
      ).nombreVisible,
      'Alumno 000001',
    );
  });
}
