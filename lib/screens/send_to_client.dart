import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_email_sender/flutter_email_sender.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../client_email.dart';
import '../main.dart';
import '../models.dart';
import '../pdf/report_pdf.dart' show reportFileNamePdf;
import '../repo.dart';
import 'sites_screen.dart';

/// Se puede enviar al cliente: admin y jornada aprobada (o ya enviada, para
/// reenviar), que es la que tiene su PDF oficial guardado.
bool canSendToClient(Report r) =>
    Repo.instance.isAdmin && r.locked && r.pdfPath != null;

/// Abre la app de correo del usuario (Outlook) con el correo listo: Para y CC
/// del sitio, asunto, texto y los PDF adjuntos. Al volver pregunta si se envió
/// y marca las jornadas como "Enviado". Devuelve true si algo cambió.
Future<bool> sendReportsToClient(
  BuildContext context,
  List<Report> reports,
) async {
  final repo = Repo.instance;
  if (reports.isEmpty) return false;
  var site = reports.first.site;

  if (site.clientTo.isEmpty) {
    final edit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Falta el correo del cliente'),
        content: const Text(
          'Este sitio no tiene a quién enviar los reportes. Agrega el correo '
          '(Para), el nombre para el saludo y las copias. Quedan guardados '
          'para los próximos envíos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Agregar contactos'),
          ),
        ],
      ),
    );
    if (edit != true || !context.mounted) return false;
    final saved = await editSite(context, site);
    if (saved == null || saved.clientTo.isEmpty || !context.mounted) {
      return false;
    }
    site = saved;
  }

  final me = repo.me;
  final mail = ClientEmail(
    site: site,
    reports: reports,
    senderName: me?.fullName ?? '',
    signoff: me?.signoff ?? 'atento',
  );

  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(
    const SnackBar(content: Text('Preparando el correo…')),
  );
  final paths = <String>[];
  try {
    // Los PDF aprobados se bajan a una carpeta temporal para adjuntarlos.
    final dir = await getTemporaryDirectory();
    final used = <String>{};
    for (final r in mail.ordered) {
      var name = reportFileNamePdf(r);
      for (var i = 2; !used.add(name); i++) {
        name = reportFileNamePdf(r).replaceFirst('.pdf', ' ($i).pdf');
      }
      final file = File('${dir.path}/$name');
      await file.writeAsBytes(await repo.reportFile(r.pdfPath!));
      paths.add(file.path);
    }
    await FlutterEmailSender.send(
      Email(
        recipients: site.clientTo,
        cc: site.clientCc,
        subject: mail.subject,
        body: mail.body,
        attachmentPaths: paths,
      ),
    );
  } on PlatformException catch (e) {
    messenger.hideCurrentSnackBar();
    // Sin cuenta en la app Mail (típico en iPhone con Outlook o Gmail): se
    // comparten los PDF con la app que el usuario elija.
    if (e.code != 'not_available' || paths.isEmpty) {
      if (context.mounted) {
        showError(context, 'No se pudo abrir el correo: ${e.message}');
      }
      return false;
    }
    if (!context.mounted) return false;
    if (!await _shareInstead(context, site, mail, paths)) return false;
  } catch (e) {
    messenger.hideCurrentSnackBar();
    if (context.mounted) showError(context, e);
    return false;
  }
  messenger.hideCurrentSnackBar();
  if (!context.mounted) return false;

  // La app de correo no avisa si se envió: se le pregunta al usuario.
  final pending = reports.where((r) => r.aprobado).toList();
  if (pending.isEmpty) return false;
  final sent = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('¿Enviaste el correo?'),
      content: Text(
        'Si lo enviaste, '
        '${pending.length == 1 ? 'la jornada queda' : 'las ${pending.length} jornadas quedan'} '
        'como "Enviado" con la fecha y hora de hoy.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('No lo envié'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Sí, marcar enviado'),
        ),
      ],
    ),
  );
  if (sent != true) return false;
  try {
    for (final r in pending) {
      await repo.setStatus(r, 'enviado');
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          pending.length == 1
              ? 'Jornada marcada como enviada'
              : 'Jornadas marcadas como enviadas',
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) showError(context, e);
  }
  return true;
}

/// Plan B cuando no hay cuenta en la app Mail: copia destinatarios y texto al
/// portapapeles y abre el menú Compartir con los PDF (Outlook, Gmail, etc.).
/// Devuelve false si el usuario cancela.
Future<bool> _shareInstead(
  BuildContext context,
  Site site,
  ClientEmail mail,
  List<String> paths,
) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Enviar con otra app de correo'),
      content: Text(
        'Este teléfono no tiene una cuenta en la app Mail. Puedes enviar los '
        'PDF con Outlook, Gmail u otra app.\n\n'
        'Copiaremos los destinatarios y el texto del correo: en la app que '
        'elijas, pégalos en el mensaje.\n\n'
        'Para: ${site.clientTo.join(', ')}'
        '${site.clientCc.isEmpty ? '' : '\nCC: ${site.clientCc.join(', ')}'}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Copiar y compartir'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;

  await Clipboard.setData(
    ClipboardData(
      text: [
        'Para: ${site.clientTo.join(', ')}',
        if (site.clientCc.isNotEmpty) 'CC: ${site.clientCc.join(', ')}',
        'Asunto: ${mail.subject}',
        '',
        mail.body,
      ].join('\n'),
    ),
  );
  if (!context.mounted) return false;
  // En iPad el menú Compartir necesita un punto de origen.
  final box = context.findRenderObject() as RenderBox?;
  final result = await SharePlus.instance.share(
    ShareParams(
      files: [for (final p in paths) XFile(p, mimeType: 'application/pdf')],
      subject: mail.subject,
      text: mail.body,
      sharePositionOrigin: box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size,
    ),
  );
  return result.status != ShareResultStatus.dismissed;
}
