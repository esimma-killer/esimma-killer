// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;

// Lee la ruta actual del hash del navegador (#/aula/inscripciones)
String? rutaInicial() {
  final String hash = html.window.location.hash;
  if (hash.isEmpty || hash == '#') {
    return null;
  }
  return hash.startsWith('#') ? hash.substring(1) : hash;
}

// Reemplaza el hash sin recargar la pagina ni disparar la navegacion de Flutter
void actualizarRuta(String ruta) {
  final String destino = ruta.startsWith('/') ? ruta : '/$ruta';
  final String nuevoHash = '#$destino';
  if (html.window.location.hash != nuevoHash) {
    html.window.history.pushState(null, '', nuevoHash);
  }
}

// Escucha atras/adelante y cambios manuales del hash
void escucharRuta(void Function(String ruta) alCambiar) {
  void notificar() {
    final String hash = html.window.location.hash;
    alCambiar(hash.startsWith('#') ? hash.substring(1) : hash);
  }

  html.window.onPopState.listen((html.Event event) => notificar());
  html.window.onHashChange.listen((html.Event event) => notificar());
}
