import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../theme.dart';

/// Visor de PDF dentro de la app (zoom y desplazamiento).
/// Compartir e imprimir solo si [allowExport]: un reporte no aprobado se
/// puede revisar en PDF, pero no exportar.
class PdfViewerScreen extends StatelessWidget {
  const PdfViewerScreen({
    super.key,
    required this.title,
    required this.fileName,
    required this.load,
    this.allowExport = true,
  });

  final String title;
  final String fileName;
  final Future<Uint8List> Function() load;
  final bool allowExport;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        bottom: allowExport
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(36),
                child: Container(
                  width: double.infinity,
                  color: AppColors.primaryLight,
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 16,
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.visibility_outlined,
                        size: 16,
                        color: AppColors.warning,
                      ),
                      SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Vista previa: se podrá exportar cuando esté aprobado',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
      body: PdfPreview(
        build: (_) => load(),
        pdfFileName: fileName,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        scrollViewDecoration: const BoxDecoration(color: AppColors.background),
        allowPrinting: allowExport,
        allowSharing: allowExport,
        onError: (context, error) =>
            Center(child: Text('No se pudo abrir el PDF:\n$error')),
      ),
    );
  }
}
