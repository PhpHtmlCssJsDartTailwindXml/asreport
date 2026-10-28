import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models.dart';
import '../word/report_docx.dart' show prepareReportImage;

/// PDF del reporte aprobado, calcado del Word (`report_docx.dart`): mismas
/// secciones, medidas, colores, tipografía y saltos de página. Las medidas
/// vienen del Word original (twips / 20 = puntos).
///
/// Función sin Flutter ni red, para correrla en un isolate.
Future<Uint8List> buildReportPdf({
  required Uint8List template,
  required Report report,
  required List<Employee> staff,
  required List<ReportPhoto> photos,
  required Map<String, Uint8List> images,
  required List<ProgressItem> progress,
  Uint8List? cover,
}) async {
  final r = report;
  final site = r.site;
  final logo = _headerLogo(template);
  final prepared = <String, ({Uint8List bytes, int width, int height})>{
    for (final e in images.entries) e.key: prepareReportImage(e.value),
  };
  pw.Widget image(Uint8List bytes, double maxW, double maxH) {
    final i = prepareReportImage(bytes);
    return _fitImage(i, maxW, maxH);
  }

  final body = <pw.Widget>[
    // ---------- Portada ----------
    pw.Center(
      child: _p(
        '${site.title} ${r.specialty}',
        size: 20,
        bold: true,
        center: true,
      ),
    ),
    if (cover != null) pw.Center(child: image(cover, _coverW, _coverH)),
    if (site.city.trim().isNotEmpty)
      pw.Center(
        child: _p('${site.city.trim()} Chile.', size: 20, center: true),
      ),
    pw.NewPage(),

    // ---------- Fechas, nómina y descripción ----------
    _datesTable(r),
    _spacer,
    _titleTable('NOMINA DE PERSONAL', size: 11),
    _staffTable(staff),
    _spacer,
    ..._descriptionTables(r),
  ];

  // ---------- Fotos de avance ----------
  body.addAll(
    _photoPages(
      '${PhotoSection.avance.label}.',
      _of(photos, PhotoSection.avance),
      prepared,
    ),
  );

  // ---------- Diagramas ----------
  for (final d in _of(photos, PhotoSection.diagrama)) {
    final i = prepared[d.storagePath];
    if (i == null) continue;
    body
      ..add(pw.NewPage())
      ..add(_titleTable('${PhotoSection.diagrama.label}.'))
      ..add(
        _boxed(
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: _blankLine),
            child: pw.Center(child: _fitImage(i, _diagramW, _diagramH)),
          ),
          top: false,
        ),
      );
  }

  // ---------- Porcentaje de avances ----------
  if (progress.isNotEmpty || r.progress != null) {
    body
      ..add(pw.NewPage())
      ..add(_titleTable('Porcentaje de Avances.'))
      ..add(
        _boxed(_progressBlock(site.title, progress, r.progress), top: false),
      );
  }

  // ---------- Documentación diaria y personal ----------
  body
    ..addAll(
      _photoPages(
        PhotoSection.documentacion.label,
        _of(photos, PhotoSection.documentacion),
        prepared,
      ),
    )
    ..addAll(
      _photoPages(
        PhotoSection.personal.label,
        _of(photos, PhotoSection.personal),
        prepared,
      ),
    );

  final doc = pw.Document(
    title: reportFileNamePdf(r),
    author: 'Action Soluciones',
    creator: 'Reportes de Terreno',
  );
  doc.addPage(
    pw.MultiPage(
      pageTheme: pw.PageTheme(
        pageFormat: PdfPageFormat.letter.copyWith(
          marginLeft: _pageSide,
          marginRight: _pageSide,
          marginTop: _headerTop,
          marginBottom: _footerBottom,
        ),
        theme: pw.ThemeData.withFont(
          base: pw.Font.courier(),
          bold: pw.Font.courierBold(),
        ),
      ),
      maxPages: 200,
      header: (ctx) => pw.Column(children: [_header(r, logo), _spacer]),
      footer: (ctx) => pw.Container(
        height: _bodyBottom - _footerBottom,
        alignment: pw.Alignment.bottomRight,
        padding: const pw.EdgeInsets.only(right: _bodyIndent),
        child: pw.Text(
          '${ctx.pageNumber}',
          style: pw.TextStyle(font: pw.Font.helvetica(), fontSize: 11),
        ),
      ),
      build: (ctx) => [
        for (final w in body)
          w is pw.NewPage
              ? w
              : pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: _bodyIndent,
                  ),
                  child: w,
                ),
      ],
    ),
  );
  return doc.save();
}

/// Nombre con que se envía al cliente:
/// "Reporte de Avances FG444 Estación Los Héroes L2 OO.EE 15-10-2026.pdf"
String reportFileNamePdf(Report r) {
  final base =
      'Reporte de Avances ${r.site.code} ${r.site.name} ${r.specialty} '
      '${_date.format(r.startAt)}';
  final clean = base
      .replaceAll(RegExp(r'[\\/:*?"<>|]'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return '$clean.pdf';
}

// ======================================================================
// Medidas del Word original, en puntos.

const _pageWidth = 612.0; // carta
const _headerWidth = 503.25; // tabla del encabezado: 10065 twips
const _pageSide = (_pageWidth - _headerWidth) / 2;
const _bodyWidth = 441.4; // 8828 twips
const _bodyIndent = (_headerWidth - _bodyWidth) / 2;
const _headerTop = 35.4; // 708 twips
const _footerBottom = 35.4;
const _bodyBottom = 70.85; // 1417 twips
const _blankLine = 14.0; // párrafo vacío de 12 pt dentro de tabla

const _emu = 12700.0; // EMU por punto
const _coverW = 5612130 / _emu, _coverH = 4100000 / _emu;
const _photoW = 2450000 / _emu, _photoH = 2300000 / _emu;
const _diagramW = 5600000 / _emu, _diagramH = 5700000 / _emu;

const _blue = PdfColor.fromInt(0xFF215E99);
const _progressBlue = PdfColor.fromInt(0xFF215C98);
const _line = pw.BorderSide(width: .5);
const _cellPad = pw.EdgeInsets.symmetric(horizontal: 5.4, vertical: 1);
const _narrowPad = pw.EdgeInsets.symmetric(horizontal: 2, vertical: 1);

/// Línea en blanco de 12 pt (un texto vacío no ocupa alto en el PDF).
final _blank = pw.SizedBox(height: 13.6);

final _date = DateFormat('dd-MM-yyyy');
final _time = DateFormat('HH:mm');

/// Párrafo vacío fuera de tabla (12 pt con interlineado 1,16 y 8 pt después).
final _spacer = pw.SizedBox(height: 22);

List<ReportPhoto> _of(List<ReportPhoto> all, PhotoSection s) =>
    all.where((p) => p.section == s).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

/// Las fuentes estándar del PDF solo tienen Latin-1: se reemplazan los
/// caracteres "tipográficos" del teclado y se descartan emojis.
String _t(String s) {
  const map = {
    '‘': "'",
    '’': "'",
    '‚': "'",
    '“': '"',
    '”': '"',
    '„': '"',
    '–': '-',
    '—': '-',
    '…': '...',
    '•': '-',
    '€': 'EUR',
    ' ': ' ',
  };
  final out = StringBuffer();
  for (final rune in s.runes) {
    final ch = String.fromCharCode(rune);
    if (map.containsKey(ch)) {
      out.write(map[ch]);
    } else if (rune == 0x0A || (rune >= 0x20 && rune <= 0xFF)) {
      out.write(ch);
    }
  }
  return out.toString();
}

pw.Widget _p(
  String text, {
  double size = 12,
  bool bold = false,
  bool center = false,
  PdfColor? color,
}) {
  return pw.Text(
    _t(text),
    textAlign: center ? pw.TextAlign.center : pw.TextAlign.left,
    style: pw.TextStyle(
      fontSize: size,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: color,
    ),
  );
}

pw.Widget _cell(
  pw.Widget child, {
  bool blue = false,
  double? minHeight,
  pw.EdgeInsets padding = _cellPad,
}) {
  return pw.Container(
    color: blue ? _blue : null,
    padding: padding,
    constraints: minHeight == null
        ? null
        : pw.BoxConstraints(minHeight: minHeight),
    child: child,
  );
}

pw.Widget _fitImage(
  ({Uint8List bytes, int width, int height}) i,
  double maxW,
  double maxH,
) {
  final scale = [
    maxW / i.width,
    maxH / i.height,
  ].reduce((a, b) => a < b ? a : b);
  return pw.Image(
    pw.MemoryImage(i.bytes),
    width: i.width * scale,
    height: i.height * scale,
  );
}

/// Recuadro de una celda a todo el ancho (cuerpo de una sección).
pw.Widget _boxed(pw.Widget child, {bool top = true}) => pw.Container(
  width: _bodyWidth,
  decoration: pw.BoxDecoration(
    border: pw.Border(
      left: _line,
      right: _line,
      bottom: _line,
      top: top ? _line : pw.BorderSide.none,
    ),
  ),
  child: child,
);

pw.Widget _titleTable(String title, {double size = 12}) => pw.Table(
  border: pw.TableBorder.all(width: .5),
  columnWidths: const {0: pw.FixedColumnWidth(_bodyWidth)},
  children: [
    pw.TableRow(
      children: [
        _cell(
          _p(title, size: size, color: PdfColors.white, center: true),
          blue: true,
          padding: const pw.EdgeInsets.symmetric(horizontal: 3.5, vertical: 1),
        ),
      ],
    ),
  ],
);

// ---------- Encabezado de cada página ----------

Uint8List? _headerLogo(Uint8List template) {
  final zip = ZipDecoder().decodeBytes(template);
  for (final f in zip.files) {
    if (f.name.startsWith('word/media/')) return f.content;
  }
  return null;
}

pw.Widget _header(Report r, Uint8List? logo) {
  const w0 = 141.75, w1 = 294.85, w2 = 66.65; // 2835 / 5897 / 1333 twips
  pw.Widget label(String t) => pw.Padding(padding: _cellPad, child: _p(t));
  return pw.Column(
    children: [
      pw.Container(
        decoration: pw.BoxDecoration(border: pw.Border.all(width: .5)),
        height: 92.7, // 1124 + 730 twips
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              width: w0,
              alignment: pw.Alignment.center,
              child: logo == null
                  ? null
                  : pw.Image(
                      pw.MemoryImage(logo),
                      width: 1644015 / _emu,
                      height: 628650 / _emu,
                      fit: pw.BoxFit.fill,
                    ),
            ),
            pw.Container(
              width: w1,
              alignment: pw.Alignment.center,
              decoration: const pw.BoxDecoration(
                border: pw.Border(left: _line, right: _line),
              ),
              padding: _cellPad,
              child: _p(r.site.title, bold: true, center: true),
            ),
            pw.SizedBox(
              width: w2 - 1,
              child: pw.Column(
                children: [
                  pw.Container(
                    height: 56.2,
                    alignment: pw.Alignment.center,
                    padding: _narrowPad,
                    child: _p(
                      // Word la corta así por el ancho de la celda.
                      DateFormat('dd-MM-\nyyyy').format(r.startAt),
                      center: true,
                    ),
                  ),
                  pw.Container(height: .5, color: PdfColors.black),
                  pw.Expanded(
                    child: pw.Container(
                      alignment: pw.Alignment.topCenter,
                      padding: _narrowPad,
                      child: _p('Versión:\n${r.version}', center: true),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      pw.Table(
        border: const pw.TableBorder(
          left: _line,
          right: _line,
          bottom: _line,
          horizontalInside: _line,
          verticalInside: _line,
        ),
        columnWidths: const {
          0: pw.FixedColumnWidth(w0),
          1: pw.FixedColumnWidth(w1 + w2),
        },
        children: [
          for (final (l, v) in [
            ('Nombre del Sitio', r.site.name),
            ('Dirección', r.site.address),
            ('Cliente', r.site.client),
          ])
            pw.TableRow(children: [label(l), label(v)]),
        ],
      ),
    ],
  );
}

// ---------- Fechas y nómina ----------

pw.Widget _datesTable(Report r) {
  pw.Widget label(String t) => _cell(
    _p(t, size: 10.5, color: PdfColors.white),
    blue: true,
    minHeight: 19,
  );
  pw.Widget value(String t) => _cell(_p(t, size: 10.5), minHeight: 19);
  return pw.Table(
    border: pw.TableBorder.all(width: .5),
    columnWidths: const {
      0: pw.FixedColumnWidth(128.15),
      1: pw.FixedColumnWidth(92.55),
      2: pw.FixedColumnWidth(142.35),
      3: pw.FixedColumnWidth(78.3),
    },
    children: [
      pw.TableRow(
        children: [
          label('Fecha de Inicio'),
          value(_date.format(r.startAt)),
          label('Horario de Inicio'),
          value('${_time.format(r.startAt)} hrs'),
        ],
      ),
      pw.TableRow(
        children: [
          label('Fecha de Termino'),
          value(_date.format(r.endAt)),
          label('Horario de Termino'),
          value('${_time.format(r.endAt)} hrs'),
        ],
      ),
    ],
  );
}

/// La especialidad va solo en la portada: un cargo antiguo con "RF" sale limpio.
String _withoutSpecialty(String position) => position
    .replaceFirst(RegExp(r'\s+(RF|OO\.?EE\.?)$', caseSensitive: false), '')
    .trim();

pw.Widget _staffTable(List<Employee> staff) {
  pw.Widget head(String t) =>
      _cell(_p(t, size: 11, color: PdfColors.white, center: true), blue: true);
  pw.Widget val(String t) => _cell(_p(t, size: 10.5), minHeight: 17.25);
  return pw.Table(
    border: pw.TableBorder.all(width: .5),
    columnWidths: const {
      0: pw.FixedColumnWidth(147.6),
      1: pw.FixedColumnWidth(146.9),
      2: pw.FixedColumnWidth(146.9),
    },
    children: [
      pw.TableRow(children: [head('NOMBRE'), head('RUT'), head('CARGO')]),
      for (final e in staff)
        pw.TableRow(
          children: [
            val(e.fullName),
            val(e.rut),
            val(_withoutSpecialty(e.position)),
          ],
        ),
    ],
  );
}

/// Descripción: título y cuerpo. El cuerpo va una línea por fila para que
/// un texto largo pueda continuar en la página siguiente.
List<pw.Widget> _descriptionTables(Report r) {
  List<String> lines(String text) => text
      .split('\n')
      .map((l) => l.trimRight())
      .where((l) => l.trim().isNotEmpty)
      .toList();
  final rows = <pw.Widget>[
    _p('Trabajos realizados:', bold: true),
    _blank,
    for (final l in lines(r.description)) _p(l),
  ];
  final obs = lines(r.observations);
  if (obs.isNotEmpty) {
    rows
      ..add(_blank)
      ..add(_p('Se debe tener en consideración lo siguiente:', bold: true));
    for (final l in obs) {
      rows.add(_p(l));
    }
  }
  rows.add(_blank);
  return [
    pw.Table(
      border: pw.TableBorder.all(width: .5),
      columnWidths: const {0: pw.FixedColumnWidth(_bodyWidth)},
      children: [
        pw.TableRow(
          children: [_cell(_p('Descripción de los trabajos:', bold: true))],
        ),
      ],
    ),
    pw.Table(
      border: const pw.TableBorder(left: _line, right: _line, bottom: _line),
      columnWidths: const {0: pw.FixedColumnWidth(_bodyWidth)},
      children: [
        for (final w in rows)
          pw.TableRow(
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 5.4),
                child: w,
              ),
            ],
          ),
      ],
    ),
  ];
}

// ---------- Fotos (2 columnas, 4 por página) ----------

List<pw.Widget> _photoPages(
  String title,
  List<ReportPhoto> items,
  Map<String, ({Uint8List bytes, int width, int height})> prepared,
) {
  final usable = items
      .where((p) => prepared.containsKey(p.storagePath))
      .toList();
  final out = <pw.Widget>[];
  const colW = 220.7; // 4414 twips
  for (var start = 0; start < usable.length; start += 4) {
    final page = usable.skip(start).take(4).toList();
    final rows = <pw.TableRow>[];
    for (var i = 0; i < page.length; i += 2) {
      final pair = page.skip(i).take(2).toList();
      final second = pair.length > 1 ? pair[1] : null;
      pw.Widget photo(ReportPhoto? p) => pw.Padding(
        padding: const pw.EdgeInsets.symmetric(
          vertical: _blankLine,
          horizontal: 5.4,
        ),
        child: pw.Center(
          child: p == null
              ? pw.SizedBox(height: _photoH)
              : _fitImage(prepared[p.storagePath]!, _photoW, _photoH),
        ),
      );
      pw.Widget caption(ReportPhoto? p) =>
          _cell(_p(p?.caption ?? '', size: 11, center: true));
      rows.add(pw.TableRow(children: [photo(pair[0]), photo(second)]));
      // La fila de pies solo va si alguna de las dos fotos tiene descripción.
      if (pair.any((p) => p.caption.trim().isNotEmpty)) {
        rows.add(pw.TableRow(children: [caption(pair[0]), caption(second)]));
      }
    }
    out.add(pw.NewPage());
    if (start == 0) out.add(_titleTable(title));
    out.add(
      pw.Table(
        border: pw.TableBorder.all(width: .5),
        columnWidths: const {
          0: pw.FixedColumnWidth(colW),
          1: pw.FixedColumnWidth(colW),
        },
        children: rows,
      ),
    );
  }
  return out;
}

// ---------- Porcentaje de avances ----------

pw.Widget _progressBlock(
  String siteTitle,
  List<ProgressItem> items,
  int? total,
) {
  const nameW = 238.75, pctW = 37.25; // 4775 / 745 twips
  final narrow = pw.Font.helvetica();
  pw.Widget name(String t, {bool white = false}) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 3.5, vertical: 2),
    child: pw.Text(
      _t(t),
      style: pw.TextStyle(
        font: narrow,
        fontSize: 11,
        color: white ? PdfColors.white : PdfColors.black,
      ),
    ),
  );
  pw.Widget pct(int v) => pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 2),
    child: pw.Text(
      '$v%',
      textAlign: pw.TextAlign.center,
      style: pw.TextStyle(font: narrow, fontSize: 11),
    ),
  );
  final totalValue =
      total ??
      (items.isEmpty
          ? 0
          : (items.fold<int>(0, (s, i) => s + i.percent) / items.length)
                .round());
  const widths = {0: pw.FixedColumnWidth(nameW), 1: pw.FixedColumnWidth(pctW)};
  return pw.Padding(
    padding: const pw.EdgeInsets.only(top: _blankLine, bottom: _blankLine * 3),
    child: pw.Center(
      child: pw.Column(
        children: [
          pw.Container(
            width: nameW + pctW,
            color: _progressBlue,
            decoration: null,
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            child: pw.Text(
              _t(siteTitle),
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                font: narrow,
                fontSize: 12,
                color: PdfColors.white,
              ),
            ),
          ),
          pw.Table(
            border: pw.TableBorder.all(width: .5),
            columnWidths: widths,
            tableWidth: pw.TableWidth.min,
            children: [
              for (final it in items)
                pw.TableRow(children: [name(it.name), pct(it.percent)]),
            ],
          ),
          pw.SizedBox(height: 15),
          pw.Table(
            border: pw.TableBorder.all(width: .5),
            columnWidths: widths,
            tableWidth: pw.TableWidth.min,
            children: [
              pw.TableRow(
                children: [
                  pw.Container(
                    color: _progressBlue,
                    child: name('Porcentaje TOTAL', white: true),
                  ),
                  pct(totalValue),
                ],
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
