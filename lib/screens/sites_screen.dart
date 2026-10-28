import 'package:flutter/material.dart';

import '../client_email.dart';
import '../main.dart';
import '../models.dart';
import '../repo.dart';
import 'site_reports_screen.dart';
import 'widgets.dart';

class SitesScreen extends StatefulWidget {
  const SitesScreen({super.key});

  @override
  State<SitesScreen> createState() => _SitesScreenState();
}

class _SitesScreenState extends State<SitesScreen> {
  late Future<List<Site>> _future = Repo.instance.sites();

  String _query = '';

  void _reload() => setState(() => _future = Repo.instance.sites());

  Future<void> _pickCover(Site site) async {
    final file = await pickImage(context);
    if (file == null) return;
    try {
      await Repo.instance.setSiteCover(site, file);
      _reload();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sitios'),
        bottom: searchBarBottom(
          hint: 'Buscar código, nombre, ciudad, cliente…',
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          if (await editSite(context) != null) _reload();
        },
        child: const Icon(Icons.add),
      ),
      body: FutureBuilder<List<Site>>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) {
            return snap.hasError
                ? Center(child: Text('Error: ${snap.error}'))
                : const Center(child: CircularProgressIndicator());
          }
          final items = snap.data!
              .where(
                (s) => matchesQuery(_query, [
                  s.title,
                  s.address,
                  s.city,
                  s.client,
                ]),
              )
              .toList();
          return ListView(
            padding: const EdgeInsets.only(bottom: 88),
            children: [
              if (items.isEmpty && _query.isNotEmpty) noResults(_query),
              for (final s in items)
                ListTile(
                  leading: GestureDetector(
                    onTap: Repo.instance.isAdmin ? () => _pickCover(s) : null,
                    child: SizedBox(
                      width: 56,
                      height: 56,
                      child: s.coverPhotoPath == null
                          ? Container(
                              color: Colors.grey.shade200,
                              child: Icon(
                                Repo.instance.isAdmin
                                    ? Icons.add_a_photo
                                    : Icons.location_city,
                                size: 20,
                              ),
                            )
                          : StorageImage(path: s.coverPhotoPath!),
                    ),
                  ),
                  title: Text(s.title),
                  subtitle: Text('${s.address}\nCliente: ${s.client}'),
                  isThreeLine: true,
                  trailing: IconButton(
                    tooltip: 'Ver reportes del sitio',
                    icon: const Icon(Icons.folder_open),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => SiteReportListScreen(site: s),
                      ),
                    ),
                  ),
                  // Editar sitios existentes es solo para administradores.
                  onTap: !Repo.instance.isAdmin
                      ? null
                      : () async {
                          if (await editSite(context, s) != null) _reload();
                        },
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Formulario de sitio; devuelve el sitio guardado o null si se canceló.
Future<Site?> editSite(BuildContext context, [Site? site]) {
  final code = TextEditingController(text: site?.code);
  final name = TextEditingController(text: site?.name);
  final address = TextEditingController(text: site?.address);
  final city = TextEditingController(text: site?.city);
  final client = TextEditingController(text: site?.client ?? 'Entel');
  final mailTo = TextEditingController(text: site?.clientTo.join('; '));
  final mailCc = TextEditingController(text: site?.clientCc.join('; '));
  final greeting = TextEditingController(text: site?.clientGreeting);
  String? emails(String? v) {
    final list = parseEmails(v ?? '');
    if (list.length > 20) return 'Máximo 20 correos';
    final bad = firstInvalidEmail(list);
    return bad == null ? null : 'Correo inválido: $bad';
  }

  final formKey = GlobalKey<FormState>();
  String? required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'Obligatorio' : null;

  return showDialog<Site>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(site == null ? 'Nuevo sitio' : 'Editar sitio'),
      content: Form(
        key: formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: code,
                decoration: const InputDecoration(
                  labelText: 'Código (ej. ZU092)',
                ),
                textCapitalization: TextCapitalization.characters,
                validator: required,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: name,
                decoration: const InputDecoration(
                  labelText: 'Nombre del sitio',
                ),
                validator: required,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: address,
                decoration: const InputDecoration(labelText: 'Dirección'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: city,
                decoration: const InputDecoration(labelText: 'Ciudad'),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: client,
                decoration: const InputDecoration(labelText: 'Cliente'),
              ),
              const SizedBox(height: 18),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Correo de envío de reportes',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: mailTo,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Para',
                  hintText: 'contacto@cliente.cl',
                ),
                validator: emails,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: greeting,
                textCapitalization: TextCapitalization.words,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: 'Nombre para el saludo',
                  hintText: 'Emerson',
                  helperText: '"Buenas tardes Emerson,"',
                ),
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: mailCc,
                keyboardType: TextInputType.emailAddress,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Copia (CC)',
                  hintText: 'Separa varios con ; o coma',
                ),
                validator: emails,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () async {
            if (!formKey.currentState!.validate()) return;
            try {
              final saved = await Repo.instance.saveSite(
                id: site?.id,
                code: code.text,
                name: name.text,
                address: address.text,
                city: city.text,
                client: client.text,
                clientTo: parseEmails(mailTo.text),
                clientCc: parseEmails(mailCc.text),
                clientGreeting: greeting.text,
              );
              if (ctx.mounted) Navigator.pop(ctx, saved);
            } catch (e) {
              if (ctx.mounted) showError(ctx, e);
            }
          },
          child: const Text('Guardar'),
        ),
      ],
    ),
  );
}
