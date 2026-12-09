import 'url_navegacion_stub.dart'
    if (dart.library.html) 'url_navegacion_web.dart' as impl;

// Ruta inicial detectada desde el navegador, si existe
String? rutaInicial() => impl.rutaInicial();

// Actualiza la URL visible sin recargar la aplicacion
void actualizarRuta(String ruta) => impl.actualizarRuta(ruta);

// Registra el callback para la navegacion atras/adelante del navegador
void escucharRuta(void Function(String ruta) alCambiar) =>
    impl.escucharRuta(alCambiar);
