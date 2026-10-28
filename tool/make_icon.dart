// ignore_for_file: avoid_print
// Genera los íconos de la app a partir de la "A" del logo de Action Soluciones.
// Uso: dart run tool/make_icon.dart  (luego: dart run flutter_launcher_icons)
import 'dart:io';

import 'package:image/image.dart' as img;

void main() {
  final logo = img.decodePng(File('assets/logo.png').readAsBytesSync())!;

  // La "A" con su órbita es el primer bloque de tinta (x < 85).
  bool ink(int x, int y) {
    final p = logo.getPixel(x, y);
    return p.a > 40 && (p.r < 200 || p.g < 200 || p.b < 220);
  }

  var x0 = 999, y0 = 999, x1 = 0, y1 = 0;
  for (var x = 0; x < 85; x++) {
    for (var y = 0; y < logo.height; y++) {
      if (!ink(x, y)) continue;
      if (x < x0) x0 = x;
      if (x > x1) x1 = x;
      if (y < y0) y0 = y;
      if (y > y1) y1 = y;
    }
  }
  final mark = img.copyCrop(logo, x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1);

  img.Image compose({required int size, required double fill, required bool white}) {
    final canvas = img.Image(width: size, height: size, numChannels: 4);
    img.fill(canvas, color: white ? img.ColorRgba8(255, 255, 255, 255) : img.ColorRgba8(0, 0, 0, 0));
    final scale = size * fill / (mark.width > mark.height ? mark.width : mark.height);
    final scaled = img.copyResize(
      mark,
      width: (mark.width * scale).round(),
      height: (mark.height * scale).round(),
      interpolation: img.Interpolation.cubic,
    );
    img.compositeImage(
      canvas,
      scaled,
      dstX: (size - scaled.width) ~/ 2,
      dstY: (size - scaled.height) ~/ 2,
    );
    return canvas;
  }

  Directory('assets/icon').createSync(recursive: true);
  // Ícono clásico (fondo blanco) y capa frontal del ícono adaptable de Android
  // (Android recorta en círculo/redondeado: la marca va dentro del 60 % central).
  File('assets/icon/icono.png').writeAsBytesSync(img.encodePng(compose(size: 1024, fill: .72, white: true)));
  File('assets/icon/icono_frente.png').writeAsBytesSync(img.encodePng(compose(size: 1024, fill: .55, white: false)));
  // Ícono para la ficha de Play Store (512x512, sin transparencia).
  File('assets/icon/play_store_512.png').writeAsBytesSync(img.encodePng(compose(size: 512, fill: .72, white: true)));
  print('Marca ${mark.width}x${mark.height} -> assets/icon/');
}
