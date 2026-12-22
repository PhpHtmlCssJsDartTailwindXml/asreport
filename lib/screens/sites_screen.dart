import 'package:flutter/material.dart';

import '../client_email.dart';
import '../main.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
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
    final admin = Repo.instance.isAdmin;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sitios'),
        bottom: searchBarBottom(
          hint: 'Buscar código, nombre, ciudad, cliente…',
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          if (await editSite(context) != null) _reload();
        },
        icon: const Icon(Icons.add_location_alt_outlined),
        label: const Text('Nuevo sitio'),
      ),
      body: FutureBuilder<List<Site>>(
        future: _future,
        builder: (context, snap) {
          if (snap.hasError) {
            return ErrorState(error: snap.error, onRetry: _reload);
          }
          if (!snap.hasData) return const LoadingView();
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
          if (items.isEmpty) {
            return _query.isNotEmpty
                ? noResults(_query)
                : const EmptyState(
                    icon: Icons.location_city_outlined,
                    title: 'Aún no hay sitios',
                    message: 'Agrega el primer sitio con el botón de abajo.',
                  );
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                96 + MediaQuery.paddingOf(context).bottom,
              ),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final s = items[i];
                return _SiteCard(
                  site: s,
                  canEdit: admin,
                  onCover: () => _pickCover(s),
                  onEdit: () async {
                    if (await editSite(context, s) != null) _reload();
                  },
                  onReports: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => SiteReportListScreen(site: s),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _SiteCard extends StatelessWidget {
  const _SiteCard({
    required this.site,
    required this.canEdit,
    required this.onCover,
    required this.onEdit,
    required this.onReports,
  });
  final Site site;
  final bool canEdit;
  final VoidCallback onCover;
  final VoidCallback onEdit;
  final VoidCallback onReports;

  @override
  Widget build(BuildContext context) {
    final s = site;
    final location = [s.address, s.city].where((t) => t.isNotEmpty).join(', ');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        // Editar sitios existentes es solo para administradores.
        onTap: canEdit ? onEdit : onReports,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: canEdit ? onCover : null,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 76,
                    height: 76,
                    child: s.coverPhotoPath == null
                        ? Container(
                            color: AppColors.primaryLight,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  canEdit
                                      ? Icons.add_a_photo_outlined
                                      : Icons.location_city,
                                  color: AppColors.primary,
                                ),
                                if (canEdit) ...[
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Portada',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          )
                        : StorageImage(path: s.coverPhotoPath!),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CodeChip(s.code),
                    const SizedBox(height: 6),
                    Text(
                      s.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (location.isNotEmpty)
                      _line(Icons.location_on_outlined, location),
                    if (s.client.isNotEmpty)
                      _line(Icons.business_outlined, s.client),
                    if (s.clientTo.isEmpty)
                      _line(
                        Icons.mail_outline,
                        'Sin correo de cliente',
                        color: AppColors.warning,
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Ver reportes del sitio',
                icon: const Icon(Icons.folder_open_outlined),
                color: AppColors.primary,
                onPressed: onReports,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _line(IconData icon, String text, {Color? color}) => Padding(
    padding: const EdgeInsets.only(top: 2),
    child: Row(
      children: [
        Icon(icon, size: 14, color: color ?? AppColors.textMuted),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: color ?? AppColors.textSecondary,
            ),
          ),
        ),
      ],
    ),
  );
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

  return openFormPage<Site>(
    context,
    (ctx) => FormPage(
      title: site == null ? 'Nuevo sitio' : 'Editar sitio',
      subtitle: site == null
          ? 'Registra un sitio para crear sus jornadas'
          : site.title,
      icon: Icons.location_city_outlined,
      formKey: formKey,
      saveLabel: site == null ? 'Crear sitio' : 'Guardar cambios',
      onSave: () async {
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
      children: [
        FormSection(
          title: 'Datos del sitio',
          icon: Icons.location_city_outlined,
          children: [
            TextFormField(
              controller: code,
              decoration: const InputDecoration(
                labelText: 'Código',
                hintText: 'ZU092',
                prefixIcon: Icon(Icons.tag),
              ),
              textCapitalization: TextCapitalization.characters,
              validator: required,
            ),
            TextFormField(
              controller: name,
              decoration: const InputDecoration(
                labelText: 'Nombre del sitio',
                prefixIcon: Icon(Icons.apartment_outlined),
              ),
              validator: required,
            ),
            TextFormField(
              controller: client,
              decoration: const InputDecoration(
                labelText: 'Cliente',
                prefixIcon: Icon(Icons.business_outlined),
              ),
            ),
          ],
        ),
        FormSection(
          title: 'Ubicación',
          icon: Icons.location_on_outlined,
          children: [
            TextFormField(
              controller: address,
              decoration: const InputDecoration(
                labelText: 'Dirección',
                prefixIcon: Icon(Icons.signpost_outlined),
              ),
            ),
            TextFormField(
              controller: city,
              decoration: const InputDecoration(
                labelText: 'Ciudad',
                prefixIcon: Icon(Icons.map_outlined),
              ),
            ),
          ],
        ),
        FormSection(
          title: 'Envío de reportes',
          subtitle: 'A quién se envían los PDF aprobados',
          icon: Icons.mail_outline,
          children: [
            TextFormField(
              controller: mailTo,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Para',
                hintText: 'contacto@cliente.cl',
                prefixIcon: Icon(Icons.alternate_email),
              ),
              validator: emails,
            ),
            TextFormField(
              controller: greeting,
              textCapitalization: TextCapitalization.words,
              maxLength: 80,
              decoration: const InputDecoration(
                labelText: 'Nombre para el saludo',
                hintText: 'Emerson',
                helperText: 'Se usa así: "Buenas tardes Emerson,"',
                prefixIcon: Icon(Icons.waving_hand_outlined),
              ),
            ),
            TextFormField(
              controller: mailCc,
              keyboardType: TextInputType.emailAddress,
              minLines: 1,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Copia (CC)',
                hintText: 'Separa varios con ; o coma',
                prefixIcon: Icon(Icons.group_outlined),
              ),
              validator: emails,
            ),
          ],
        ),
      ],
    ),
  );
}
