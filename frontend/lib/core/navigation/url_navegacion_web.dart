import 'dart:js_interop';

@JS('window.location.hash')
external String get _hash;

@JS('window.history.pushState')
external void _pushState(JSAny? data, String unused, String url);

@JS('window.addEventListener')
external void _addEventListener(String evento, JSFunction listener);

// Lee la ruta actual del hash del navegador (#/aula/inscripciones)
String? rutaInicial() {
  final String hash = _hash;
  if (hash.isEmpty || hash == '#') {
    return null;
  }
  return hash.startsWith('#') ? hash.substring(1) : hash;
}

// Actualiza la URL sin recargar ni disparar la navegacion de Flutter
void actualizarRuta(String ruta) {
  final String destino = ruta.startsWith('/') ? ruta : '/$ruta';
  if (_hash != '#$destino') {
    _pushState(null, '', '#$destino');
  }
}

// Escucha atras/adelante y cambios manuales del hash
void escucharRuta(void Function(String ruta) alCambiar) {
  void notificar() {
    final String hash = _hash;
    alCambiar(hash.startsWith('#') ? hash.substring(1) : hash);
  }

  final JSFunction handler = ((JSObject event) {
    notificar();
  }).toJS;
  _addEventListener('popstate', handler);
  _addEventListener('hashchange', handler);
}
