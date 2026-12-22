import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models.dart';
import '../repo.dart';
import '../theme.dart';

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
          const SheetHeader(title: 'Agregar fotos'),
          SheetOption(
            icon: Icons.photo_camera_outlined,
            title: 'Tomar foto',
            subtitle: 'Usar la cámara del teléfono',
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          SheetOption(
            icon: Icons.photo_library_outlined,
            title: 'Elegir de la galería',
            subtitle: 'Puedes seleccionar varias a la vez',
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
          const SizedBox(height: 8),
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
          return Container(color: AppColors.background);
        }
        return Image.network(
          snap.data!,
          fit: fit,
          errorBuilder: (_, __, ___) => Container(
            color: AppColors.background,
            child: const Icon(
              Icons.broken_image_outlined,
              color: AppColors.textMuted,
            ),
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
      style: const TextStyle(fontSize: 13.5),
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search, size: 20),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 42,
          minHeight: 48,
        ),
        suffixIconConstraints: const BoxConstraints(maxHeight: 48),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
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
  preferredSize: const Size.fromHeight(64),
  child: Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
    child: SearchField(hint: hint, onChanged: onChanged),
  ),
);

/// Mensaje cuando el filtro no deja nada.
Widget noResults(String query) => EmptyState(
  icon: Icons.search_off,
  title: 'Sin resultados',
  message: 'Nada coincide con "$query"',
);

// ---------- Componentes visuales comunes ----------

/// Etiqueta de color con el estado del reporte.
class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.status, required this.label});
  final String status;
  final String label;

  @override
  Widget build(BuildContext context) {
    final st = StatusStyle.of(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: st.background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: st.color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: st.text,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Código de un sitio ("ZU092") en un recuadro azul suave.
class CodeChip extends StatelessWidget {
  const CodeChip(this.code, {super.key});
  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        code,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppColors.primary,
        ),
      ),
    );
  }
}

/// Botón cuadrado blanco con un ícono; [dot] muestra un aviso encima.
class SquareIconButton extends StatelessWidget {
  const SquareIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.dot = false,
    this.size = 44,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool dot;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.button),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: size,
            child: Center(
              child: Badge(
                isLabelVisible: dot,
                smallSize: 8,
                backgroundColor: AppColors.danger,
                child: Icon(icon, size: 22, color: AppColors.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pantalla vacía con ícono, título y explicación.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: const BoxDecoration(
                color: AppColors.primaryLight,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 40, color: AppColors.primary),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 20), action!],
          ],
        ),
      ),
    );
  }
}

/// Error al cargar datos, con opción de reintentar.
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.error, this.onRetry});
  final Object? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.cloud_off_outlined,
      title: 'No se pudo cargar la información',
      message: 'Revisa tu conexión e intenta de nuevo.\n$error',
      action: onRetry == null
          ? null
          : OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
    );
  }
}

/// Indicador de carga centrado.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message});
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          if (message != null) ...[
            const SizedBox(height: 16),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// Recuadro redondeado con las iniciales de un nombre.
class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar({
    super.key,
    required this.name,
    this.size = 40,
    this.color = AppColors.primary,
    this.background = AppColors.primaryLight,
  });
  final String name;
  final double size;
  final Color color;
  final Color background;

  static String initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final last = parts.length > 1 ? parts.last[0] : '';
    return '$first$last'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(size * .3),
      ),
      child: Text(
        initials(name),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: size * .36,
        ),
      ),
    );
  }
}

/// Ícono dentro de un cuadrado redondeado de color suave.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    this.color = AppColors.primary,
    this.background = AppColors.primaryLight,
    this.size = 40,
  });
  final IconData icon;
  final Color color;
  final Color background;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(size * .3),
      ),
      child: Icon(icon, color: color, size: size * .52),
    );
  }
}

/// Título de grupo en mayúsculas pequeñas ("ENVIADOS · 3").
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.padding});
  final String text;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding ?? const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: .8,
          color: AppColors.textSecondary,
        ),
      ),
    );
  }
}

/// Encabezado de una hoja inferior de opciones.
class SheetHeader extends StatelessWidget {
  const SheetHeader({super.key, required this.title, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -.3,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

/// Opción de una hoja inferior: ícono en recuadro, título y explicación.
class SheetOption extends StatelessWidget {
  const SheetOption({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
    this.color = AppColors.primary,
    this.background = AppColors.primaryLight,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      leading: IconTile(icon: icon, color: color, background: background),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: color == AppColors.danger ? AppColors.danger : null,
        ),
      ),
      subtitle: subtitle == null ? null : Text(subtitle!),
      onTap: onTap,
    );
  }
}

/// Panel de un formulario: encabezado (número de paso o ícono, título,
/// subtítulo y acción), una línea y el contenido.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    this.icon,
    this.step,
    this.subtitle,
    this.trailing,
    required this.child,
  });
  final String title;
  final IconData? icon;

  /// Número del paso; si se indica, reemplaza al ícono.
  final int? step;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              children: [
                if (step != null)
                  StepBadge(step!)
                else if (icon != null)
                  Icon(icon, size: 20, color: AppColors.primary),
                if (step != null || icon != null) const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            height: 1.35,
                          ),
                        ),
                    ],
                  ),
                ),
                ?trailing,
                if (trailing == null) const SizedBox(width: 8),
              ],
            ),
          ),
          const Divider(),
          Padding(padding: const EdgeInsets.all(16), child: child),
        ],
      ),
    );
  }
}

/// Número de paso en un recuadro azul ("1", "2"...).
class StepBadge extends StatelessWidget {
  const StepBadge(this.step, {super.key});
  final int step;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        '$step',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Dato con etiqueta pequeña arriba ("CLIENTE" / "Entel").
class KeyValue extends StatelessWidget {
  const KeyValue(this.label, this.value, {super.key, this.valueColor});
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            letterSpacing: .7,
            color: AppColors.textMuted,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value.isEmpty ? '—' : value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: valueColor ?? AppColors.ink,
          ),
        ),
      ],
    );
  }
}

/// Aviso de color (información, advertencia) con ícono.
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.color = AppColors.primary,
    this.background = AppColors.primaryLight,
    this.action,
  });
  final IconData icon;
  final String title;
  final String? message;
  final Color color;
  final Color background;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (message != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        message!,
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (action != null) ...[const SizedBox(height: 14), action!],
        ],
      ),
    );
  }
}

/// Confirma volver a borrador un reporte aprobado o enviado.
Future<bool> confirmBackToDraft(BuildContext context, Report r) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.lock_open, color: AppColors.warning),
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

// ---------- Formularios a pantalla completa ----------

/// Página de formulario: encabezado claro, campos agrupados en
/// tarjetas blancas y botón principal fijo abajo.
class FormPage extends StatefulWidget {
  const FormPage({
    super.key,
    required this.title,
    required this.formKey,
    required this.children,
    required this.onSave,
    this.subtitle,
    this.icon,
    this.saveLabel = 'Guardar',
  });
  final String title;
  final String? subtitle;
  final IconData? icon;
  final GlobalKey<FormState> formKey;
  final List<Widget> children;
  final String saveLabel;

  /// Se llama al tocar el botón principal si el formulario es válido.
  final Future<void> Function() onSave;

  @override
  State<FormPage> createState() => _FormPageState();
}

class _FormPageState extends State<FormPage> {
  bool _busy = false;

  Future<void> _save() async {
    if (!widget.formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      await widget.onSave();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Cancelar',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(widget.title),
        toolbarHeight: widget.subtitle == null ? 64 : 72,
        bottom: widget.subtitle == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(34),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                  child: Row(
                    children: [
                      if (widget.icon != null) ...[
                        Icon(widget.icon, size: 18, color: AppColors.textMuted),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          widget.subtitle!,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
      body: Form(
        key: widget.formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
          children: widget.children,
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: .08),
              blurRadius: 20,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
            child: FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : Text(widget.saveLabel),
            ),
          ),
        ),
      ),
    );
  }
}

/// Grupo de campos dentro de un formulario: título y tarjeta blanca.
class FormSection extends StatelessWidget {
  const FormSection({
    super.key,
    required this.title,
    required this.icon,
    required this.children,
    this.subtitle,
  });
  final String title;
  final String? subtitle;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      title: title,
      icon: icon,
      subtitle: subtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, c) in children.indexed) ...[
            if (i > 0) const SizedBox(height: 14),
            c,
          ],
        ],
      ),
    );
  }
}

/// Abre una página de formulario y devuelve lo que ella entregue al cerrar.
Future<T?> openFormPage<T>(BuildContext context, WidgetBuilder builder) =>
    Navigator.of(
      context,
    ).push<T>(MaterialPageRoute(fullscreenDialog: true, builder: builder));
