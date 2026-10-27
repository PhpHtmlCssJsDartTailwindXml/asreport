import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models.dart';
import '../repo.dart';

// Las fotos se reducen al subir: 1600 px basta para el PDF y ahorra datos móviles.
const _maxSide = 1600.0;
const _quality = 80;

final _picker = ImagePicker();

/// Pregunta cámara o galería y devuelve una imagen.
Future<XFile?> pickImage(BuildContext context) async {
  final source = await _askSource(context);
  if (source == null) return null;
  return _picker.pickImage(
    source: source,
    maxWidth: _maxSide,
    maxHeight: _maxSide,
    imageQuality: _quality,
  );
}

/// Igual que [pickImage] pero desde galería permite elegir varias de una vez.
Future<List<XFile>> pickImages(BuildContext context) async {
  final source = await _askSource(context);
  if (source == null) return const [];
  if (source == ImageSource.camera) {
    final f = await _picker.pickImage(
      source: source,
      maxWidth: _maxSide,
      maxHeight: _maxSide,
      imageQuality: _quality,
    );
    return f == null ? const [] : [f];
  }
  return _picker.pickMultiImage(
    maxWidth: _maxSide,
    maxHeight: _maxSide,
    imageQuality: _quality,
  );
}

Future<ImageSource?> _askSource(BuildContext context) {
  return showModalBottomSheet<ImageSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Wrap(
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera),
            title: const Text('Tomar foto'),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library),
            title: const Text('Elegir de la galería'),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
}

/// Muestra una imagen del bucket privado usando una URL firmada.
class StorageImage extends StatelessWidget {
  const StorageImage({super.key, required this.path, this.fit = BoxFit.cover});
  final String path;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: Repo.instance.signedUrl(path),
      builder: (context, snap) {
        if (!snap.hasData) {
          return Container(color: Colors.grey.shade200);
        }
        return Image.network(
          snap.data!,
          fit: fit,
          errorBuilder: (_, __, ___) => Container(
            color: Colors.grey.shade200,
            child: const Icon(Icons.broken_image),
          ),
        );
      },
    );
  }
}

/// Texto normalizado para buscar: minúsculas y sin tildes ("Técnico" -> "tecnico").
String normalize(String s) {
  const from = 'áéíóúüñàèìòù';
  const to = 'aeiouunaeiou';
  final lower = s.toLowerCase();
  final out = StringBuffer();
  for (final ch in lower.split('')) {
    final i = from.indexOf(ch);
    out.write(i < 0 ? ch : to[i]);
  }
  return out.toString();
}

/// true si todas las palabras de [query] aparecen en alguno de [fields].
/// Así "talca 5" encuentra "ZU092 Hospital de Talca · Jornada 5".
bool matchesQuery(String query, Iterable<String> fields) {
  final words = normalize(
    query,
  ).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return true;
  final haystack = normalize(fields.join(' '));
  return words.every(haystack.contains);
}

/// Campo de búsqueda que filtra mientras se escribe, con botón para limpiar.
class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.autofocus = false,
  });
  final String hint;
  final ValueChanged<String> onChanged;
  final bool autofocus;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctrl,
      autofocus: widget.autofocus,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        hintText: widget.hint,
        isDense: true,
        suffixIcon: _ctrl.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Limpiar',
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _ctrl.clear();
                  setState(() {});
                  widget.onChanged('');
                },
              ),
      ),
      onChanged: (v) {
        setState(() {});
        widget.onChanged(v);
      },
    );
  }
}

/// Buscador fijo bajo el título de la pantalla (AppBar.bottom).
PreferredSizeWidget searchBarBottom({
  required String hint,
  required ValueChanged<String> onChanged,
}) => PreferredSize(
  preferredSize: const Size.fromHeight(60),
  child: Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
    child: SearchField(hint: hint, onChanged: onChanged),
  ),
);

/// Mensaje cuando el filtro no deja nada.
Widget noResults(String query) => Padding(
  padding: const EdgeInsets.all(32),
  child: Center(child: Text('Nada coincide con "$query"')),
);

/// Confirma volver a borrador un reporte aprobado o enviado.
Future<bool> confirmBackToDraft(BuildContext context, Report r) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.lock_open),
      title: const Text('¿Volver a borrador?'),
      content: Text(
        'La jornada ${r.jornada} está ${r.statusLabel.toLowerCase()}. '
        'Para editarla vuelve a borrador: se descarta el PDF aprobado'
        '${r.enviado ? ' y la marca de enviado' : ''}, y tendrá que '
        'revisarse y aprobarse de nuevo.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Volver a borrador'),
        ),
      ],
    ),
  );
  return ok ?? false;
}
