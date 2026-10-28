import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Validación de archivos que sube el usuario: se revisa el contenido real,
/// no solo la extensión, para no guardar archivos dañados o disfrazados.
class FileCheck {
  static const maxDocBytes = 25 * 1024 * 1024;
  static const maxPdfBytes = 50 * 1024 * 1024;

  /// null si es un Word (.docx) válido; si no, el motivo para mostrar.
  static String? docx(Uint8List bytes) {
    if (bytes.length > maxDocBytes) return 'El Word pesa más de 25 MB.';
    // Un .docx es un ZIP (empieza con "PK") que contiene word/document.xml.
    if (bytes.length < 4 || bytes[0] != 0x50 || bytes[1] != 0x4B) {
      return 'El archivo no es un Word (.docx) válido.';
    }
    try {
      final zip = ZipDecoder().decodeBytes(bytes);
      final hasDocument = zip.files.any((f) => f.name == 'word/document.xml');
      // Los .docm traen macros: no se aceptan.
      final hasMacros = zip.files.any((f) => f.name.endsWith('vbaProject.bin'));
      if (!hasDocument) return 'El archivo no es un Word (.docx) válido.';
      if (hasMacros) return 'El Word trae macros; guárdalo como .docx normal.';
    } catch (_) {
      return 'El Word está dañado o no se pudo leer.';
    }
    return null;
  }

  /// null si es un PDF válido; si no, el motivo para mostrar.
  static String? pdf(Uint8List bytes) {
    if (bytes.length > maxPdfBytes) return 'El PDF pesa más de 50 MB.';
    const header = [0x25, 0x50, 0x44, 0x46, 0x2D]; // "%PDF-"
    if (bytes.length < header.length) return 'El archivo no es un PDF válido.';
    for (var i = 0; i < header.length; i++) {
      if (bytes[i] != header[i]) return 'El archivo no es un PDF válido.';
    }
    return null;
  }
}
