import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';

import '../models.dart';

/// Genera el reporte Word sobre la plantilla `assets/plantilla_reporte.docx`,
/// que es el reporte original de Action Soluciones con el contenido vaciado:
/// encabezado, logo, estilos, márgenes y pie de página salen de ahí sin tocar.
/// Aquí solo se arma el cuerpo, imitando bloque por bloque el XML del original.
///
/// Es una función pura (sin Flutter ni red) para poder correrla en un isolate.
Uint8List buildReportDocx({
  required Uint8List template,
  required Report report,
  required List<Employee> staff,
  required List<ReportPhoto> photos,
  required Map<String, Uint8List> images,
  required List<ProgressItem> progress,
  Uint8List? cover,
}) {
  final b = _DocBuilder(images);
  final r = report;
  final site = r.site;

  // ---------- Portada ----------
  // La especialidad (RF / OO.EE) va solo aquí, junto al nombre del sitio.
  b.p('${site.title} ${r.specialty}', size: 40, bold: true, center: true);
  if (cover != null) b.imageParagraph(cover, maxW: _coverW, maxH: _coverH);
  if (site.city.trim().isNotEmpty) {
    b.p('${site.city.trim()} Chile.', size: 40, center: true);
  }
  b.pageBreak();

  // ---------- Fechas ----------
  b.raw(_datesTable(r));
  b.p('');

  // ---------- Nómina ----------
  b.raw(_titleTable('NOMINA DE PERSONAL', size: 22));
  b.raw(_staffTable(staff));
  b.p('');

  // ---------- Descripción ----------
  b.raw(_descriptionTable(r));

  // ---------- Fotos de avance (4 por página, como el original) ----------
  // En el original solo este título lleva punto final.
  _photoPages(
    b,
    '${PhotoSection.avance.label}.',
    _of(photos, PhotoSection.avance),
  );

  // ---------- Diagramas (uno por página, cada uno con su título) ----------
  for (final d in _of(photos, PhotoSection.diagrama)) {
    final bytes = images[d.storagePath];
    if (bytes == null) continue;
    b.pageBreak();
    b.raw(_diagramTable(b, bytes));
  }

  // ---------- Porcentaje de avances ----------
  if (progress.isNotEmpty || r.progress != null) {
    b.pageBreak();
    b.raw(_progressTable(site.title, progress, r.progress));
  }

  // ---------- Documentación diaria y personal en terreno ----------
  _photoPages(
    b,
    PhotoSection.documentacion.label,
    _of(photos, PhotoSection.documentacion),
  );
  _photoPages(
    b,
    PhotoSection.personal.label,
    _of(photos, PhotoSection.personal),
  );

  b.p('');
  return _pack(template, b, r);
}

/// Mismo formato de nombre que usaban a mano:
/// "ZU092 Hospital de Talca_Jornada5_18-05-2025.docx"
String reportFileName(Report r, {String ext = 'docx'}) {
  final base =
      '${r.site.code} ${r.site.name}_Jornada${r.jornada}_${_date.format(r.startAt)}';
  return '${base.replaceAll(RegExp(r'[\\/:*?"<>|]'), '')}.$ext';
}

// ======================================================================
// Medidas (EMU: 914400 = 1 pulgada) tomadas de los reportes originales.

const _coverW = 5612130, _coverH = 4100000;
const _photoW = 2450000, _photoH = 2300000;
const _diagramW = 5600000, _diagramH = 5700000;

final _date = DateFormat('dd-MM-yyyy');
final _time = DateFormat('HH:mm');

const _font =
    '<w:rFonts w:ascii="American Typewriter" w:hAnsi="American Typewriter"/>';
const _blueCell =
    '<w:shd w:val="clear" w:color="auto" w:fill="215E99" w:themeFill="text2" w:themeFillTint="BF"/>';
const _white = '<w:color w:val="FFFFFF" w:themeColor="background1"/>';
const _tblLook =
    '<w:tblLook w:val="04A0" w:firstRow="1" w:lastRow="0" w:firstColumn="1" w:lastColumn="0" w:noHBand="0" w:noVBand="1"/>';

List<ReportPhoto> _of(List<ReportPhoto> all, PhotoSection s) =>
    all.where((p) => p.section == s).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    // Caracteres de control no válidos en XML (pueden venir del teclado).
    .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

String _rPr({
  int? size,
  bool bold = false,
  bool white = false,
  String font = _font,
  String? color,
}) {
  final sz = size == null ? '' : '<w:sz w:val="$size"/><w:szCs w:val="$size"/>';
  final b = bold ? '<w:b/><w:bCs/>' : '';
  final c = white ? _white : (color == null ? '' : '<w:color w:val="$color"/>');
  return '<w:rPr>$font$b$c$sz</w:rPr>';
}

/// Un párrafo con un solo run de texto.
String _para(
  String text, {
  int? size,
  bool bold = false,
  bool white = false,
  bool center = false,
  String font = _font,
  String? color,
}) {
  final rpr = _rPr(
    size: size,
    bold: bold,
    white: white,
    font: font,
    color: color,
  );
  final jc = center ? '<w:jc w:val="center"/>' : '';
  final run = text.isEmpty
      ? ''
      : '<w:r>$rpr<w:t xml:space="preserve">${_esc(text)}</w:t></w:r>';
  return '<w:p><w:pPr>$jc$rpr</w:pPr>$run</w:p>';
}

String _cell(int width, String content, {bool blue = false, int span = 1}) {
  final gs = span > 1 ? '<w:gridSpan w:val="$span"/>' : '';
  return '<w:tc><w:tcPr><w:tcW w:w="$width" w:type="dxa"/>$gs${blue ? _blueCell : ''}</w:tcPr>$content</w:tc>';
}

String _table(
  List<int> grid,
  String rows, {
  String extraPr = '',
  String look = _tblLook,
  String width = '<w:tblW w:w="0" w:type="auto"/>',
}) {
  final cols = grid.map((w) => '<w:gridCol w:w="$w"/>').join();
  return '<w:tbl><w:tblPr><w:tblStyle w:val="Tablaconcuadrcula"/>$width$extraPr$look</w:tblPr>'
      '<w:tblGrid>$cols</w:tblGrid>$rows</w:tbl>';
}

String _row(String cells, {int? height}) {
  final h = height == null
      ? ''
      : '<w:trPr><w:trHeight w:val="$height"/></w:trPr>';
  return '<w:tr>$h$cells</w:tr>';
}

/// Tabla de una fila azul con un título centrado (NOMINA DE PERSONAL, etc.).
String _titleTable(String title, {int? size}) => _table(
  [8828],
  _row(
    _cell(
      8828,
      _para(title, white: true, center: true, size: size),
      blue: true,
    ),
  ),
);

String _datesTable(Report r) {
  String label(String t) => _para(t, white: true, size: 21);
  String value(String t) => _para(t, size: 21);
  String row(String l1, String v1, String l2, String v2, int h) => _row(
    _cell(2563, label(l1), blue: true) +
        _cell(1851, value(v1)) +
        _cell(2847, label(l2), blue: true) +
        _cell(1566, value(v2)),
    height: h,
  );
  return _table(
    [2563, 1851, 2847, 1566],
    row(
          'Fecha de Inicio',
          _date.format(r.startAt),
          'Horario de Inicio',
          '${_time.format(r.startAt)} hrs',
          379,
        ) +
        row(
          'Fecha de Termino',
          _date.format(r.endAt),
          'Horario de Termino',
          '${_time.format(r.endAt)} hrs',
          388,
        ),
    width: '<w:tblW w:w="8827" w:type="dxa"/><w:tblInd w:w="-5" w:type="dxa"/>',
  );
}

String _staffTable(List<Employee> staff) {
  const w = [2952, 2938, 2938];
  String head(int i, String t) =>
      _cell(w[i], _para(t, white: true, center: true, size: 22), blue: true);
  String val(int i, String t) => _cell(w[i], _para(t, size: 21));
  final rows = StringBuffer(
    _row(head(0, 'NOMBRE') + head(1, 'RUT') + head(2, 'CARGO')),
  );
  for (final e in staff) {
    rows.write(
      _row(
        val(0, e.fullName) +
            val(1, e.rut) +
            val(2, _withoutSpecialty(e.position)),
        height: 345,
      ),
    );
  }
  return _table(w, rows.toString());
}

/// La especialidad va solo en la portada: si un cargo antiguo la trae
/// ("Técnico RF"), en la nómina se muestra sin ella.
String _withoutSpecialty(String position) => position
    .replaceFirst(RegExp(r'\s+(RF|OO\.?EE\.?)$', caseSensitive: false), '')
    .trim();

String _descriptionTable(Report r) {
  List<String> lines(String text) => text
      .split('\n')
      .map((l) => l.trimRight())
      .where((l) => l.trim().isNotEmpty)
      .toList();
  final body = StringBuffer()
    ..write(_para('Trabajos realizados:', bold: true))
    ..write(_para(''));
  for (final l in lines(r.description)) {
    body.write(_para(l));
  }
  final obs = lines(r.observations);
  if (obs.isNotEmpty) {
    body
      ..write(_para(''))
      ..write(
        _para('Se debe tener en consideración lo siguiente:', bold: true),
      );
    for (final l in obs) {
      body.write(_para(l));
    }
  }
  body.write(_para('', size: 22));
  return _table(
    [8828],
    _row(_cell(8828, _para('Descripción de los trabajos:', bold: true))) +
        _row(_cell(8828, body.toString())),
  );
}

/// Fotos en grilla de 2 columnas (foto arriba, pie abajo), 4 por página.
/// La primera tabla de la sección lleva el título azul, como en el original.
void _photoPages(_DocBuilder b, String title, List<ReportPhoto> items) {
  final usable = items
      .where((p) => b.images.containsKey(p.storagePath))
      .toList();
  if (usable.isEmpty) return;
  const pageSize = 4;
  for (var start = 0; start < usable.length; start += pageSize) {
    final page = usable.skip(start).take(pageSize).toList();
    final rows = StringBuffer();
    if (start == 0) {
      rows.write(
        _row(
          _cell(
            8828,
            _para(title, white: true, center: true),
            blue: true,
            span: 2,
          ),
          height: 257,
        ),
      );
    }
    for (var i = 0; i < page.length; i += 2) {
      final pair = page.skip(i).take(2).toList();
      String photoCell(ReportPhoto? p) => _cell(
        4414,
        p == null
            ? _para('')
            : _para('', center: true) +
                  b.imageParagraph(
                    b.images[p.storagePath]!,
                    maxW: _photoW,
                    maxH: _photoH,
                    inline: true,
                  ) +
                  _para('', center: true),
      );
      String captionCell(ReportPhoto? p) =>
          _cell(4414, _para(p?.caption ?? '', center: true, size: 22));
      final second = pair.length > 1 ? pair[1] : null;
      rows.write(_row(_photoRowPrEx + photoCell(pair[0]) + photoCell(second)));
      // La fila de pies solo va si alguna de las dos fotos tiene descripción.
      if (pair.any((p) => p.caption.trim().isNotEmpty)) {
        rows.write(
          _row(_photoRowPrEx + captionCell(pair[0]) + captionCell(second)),
        );
      }
    }
    b.pageBreak();
    b.raw(
      _table(
        [4414, 4414],
        rows.toString(),
        extraPr:
            '<w:tblCellMar><w:left w:w="70" w:type="dxa"/><w:right w:w="70" w:type="dxa"/></w:tblCellMar>',
        look:
            '<w:tblLook w:val="0000" w:firstRow="0" w:lastRow="0" w:firstColumn="0" w:lastColumn="0" w:noHBand="0" w:noVBand="0"/>',
      ),
    );
  }
}

// En el original las filas de fotos van con márgenes de celda normales.
const _photoRowPrEx =
    '<w:tblPrEx><w:tblCellMar><w:left w:w="108" w:type="dxa"/><w:right w:w="108" w:type="dxa"/></w:tblCellMar>$_tblLook</w:tblPrEx>';

String _diagramTable(_DocBuilder b, Uint8List bytes) => _table(
  [8828],
  _row(
        _cell(
          8828,
          _para('${PhotoSection.diagrama.label}.', white: true, center: true),
          blue: true,
        ),
      ) +
      _row(
        _cell(
          8828,
          _para('') +
              b.imageParagraph(
                bytes,
                maxW: _diagramW,
                maxH: _diagramH,
                inline: true,
              ) +
              _para(''),
        ),
      ),
);

/// "Porcentaje de Avances": recuadro azul con la tabla de etapas centrada
/// y el TOTAL aparte, igual al que pegaban desde Excel.
String _progressTable(String siteTitle, List<ProgressItem> items, int? total) {
  const narrow = '<w:rFonts w:ascii="Arial Narrow" w:hAnsi="Arial Narrow"/>';
  const aptos = '<w:rFonts w:ascii="Aptos Narrow" w:hAnsi="Aptos Narrow"/>';
  const border =
      '<w:top w:val="single" w:sz="4" w:space="0" w:color="auto"/><w:left w:val="single" w:sz="4" w:space="0" w:color="auto"/><w:bottom w:val="single" w:sz="4" w:space="0" w:color="auto"/><w:right w:val="single" w:sz="4" w:space="0" w:color="auto"/>';
  const totalPct =
      '<w:top w:val="single" w:sz="4" w:space="0" w:color="auto"/><w:left w:val="nil"/><w:bottom w:val="single" w:sz="4" w:space="0" w:color="auto"/><w:right w:val="single" w:sz="4" w:space="0" w:color="auto"/>';
  const noLeft =
      '<w:top w:val="nil"/><w:left w:val="nil"/><w:bottom w:val="single" w:sz="4" w:space="0" w:color="auto"/><w:right w:val="single" w:sz="4" w:space="0" w:color="auto"/>';
  const rowPr =
      '<w:trPr><w:trHeight w:val="300"/><w:jc w:val="center"/></w:trPr>';

  String cell(
    int w,
    String borders,
    String fill,
    String vAlign,
    String para, {
    int span = 1,
  }) =>
      '<w:tc><w:tcPr><w:tcW w:w="$w" w:type="dxa"/>${span > 1 ? '<w:gridSpan w:val="$span"/>' : ''}'
      '<w:tcBorders>$borders</w:tcBorders><w:shd w:val="clear" w:color="000000" w:fill="$fill"/>'
      '<w:noWrap/><w:vAlign w:val="$vAlign"/></w:tcPr>$para</w:tc>';
  String name(String t, {bool white = false}) =>
      _para(t, font: narrow, size: 22, color: white ? 'FFFFFF' : '000000');
  String pct(int v) =>
      _para('$v%', font: aptos, size: 22, color: '000000', center: true);

  final rows = StringBuffer(
    '<w:tr><w:trPr><w:trHeight w:val="320"/><w:jc w:val="center"/></w:trPr>'
    '${cell(5520, border, '215C98', 'center', _para(siteTitle, font: narrow, color: 'FFFFFF', center: true), span: 2)}</w:tr>',
  );
  for (final it in items) {
    rows.write(
      '<w:tr>$rowPr'
      '${cell(4775, border, 'FFFFFF', 'center', name(it.name))}'
      '${cell(745, noLeft, 'auto', 'bottom', pct(it.percent))}</w:tr>',
    );
  }
  final totalValue =
      total ??
      (items.isEmpty
          ? 0
          : (items.fold<int>(0, (s, i) => s + i.percent) / items.length)
                .round());
  // Fila vacía sin bordes y luego el total, como en el original.
  const none =
      '<w:top w:val="nil"/><w:left w:val="nil"/><w:bottom w:val="nil"/><w:right w:val="nil"/>';
  rows
    ..write(
      '<w:tr>$rowPr${cell(4775, none, 'auto', 'bottom', name(''))}'
      '${cell(745, none, 'auto', 'bottom', name(''))}</w:tr>',
    )
    ..write(
      '<w:tr>$rowPr'
      '${cell(4775, border, '215C98', 'center', name('Porcentaje TOTAL', white: true))}'
      '${cell(745, totalPct, 'auto', 'bottom', pct(totalValue))}</w:tr>',
    );

  final inner =
      '<w:tbl><w:tblPr><w:tblW w:w="5520" w:type="dxa"/><w:jc w:val="center"/>'
      '<w:tblCellMar><w:left w:w="70" w:type="dxa"/><w:right w:w="70" w:type="dxa"/></w:tblCellMar>'
      '$_tblLook</w:tblPr><w:tblGrid><w:gridCol w:w="4775"/><w:gridCol w:w="745"/></w:tblGrid>'
      '$rows</w:tbl>';

  return _table(
    [8828],
    _row(
          _cell(
            8828,
            _para('Porcentaje de Avances.', white: true, center: true),
            blue: true,
          ),
        ) +
        _row(
          _cell(8828, _para('') + inner + _para('') + _para('') + _para('')),
        ),
  );
}

// ======================================================================

class _DocImage {
  _DocImage(this.bytes, this.ext, this.width, this.height);
  final Uint8List bytes;
  final String ext;
  final int width, height;
}

class _DocBuilder {
  _DocBuilder(this.images);
  final Map<String, Uint8List> images;
  final _body = StringBuffer();
  final media = <String, Uint8List>{}; // nombre en word/media -> bytes
  final rels = StringBuffer();
  var _imageCount = 0;
  final _prepared = Map<Uint8List, _DocImage>.identity();

  void raw(String xml) => _body.write(xml);

  void p(String text, {int? size, bool bold = false, bool center = false}) =>
      raw(_para(text, size: size, bold: bold, center: center));

  /// Salto de página. Va siempre en su propio párrafo, que además separa
  /// tablas consecutivas (Word las fusionaría si quedan pegadas).
  void pageBreak() => raw('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');

  /// Párrafo centrado con la imagen escalada para caber en maxW × maxH.
  /// Con [inline] devuelve el XML en vez de agregarlo al cuerpo.
  String imageParagraph(
    Uint8List bytes, {
    required int maxW,
    required int maxH,
    bool inline = false,
  }) {
    final image = _prepared[bytes] ??= _prepare(bytes);
    _imageCount++;
    final id = 'rImg$_imageCount';
    final file = 'imagen$_imageCount.${image.ext}';
    media[file] = image.bytes;
    rels.write(
      '<Relationship Id="$id" '
      'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
      'Target="media/$file"/>',
    );

    final scale = [
      maxW / image.width,
      maxH / image.height,
    ].reduce((a, b) => a < b ? a : b);
    final cx = (image.width * scale).round();
    final cy = (image.height * scale).round();
    final docPrId = 1000 + _imageCount;
    final drawing =
        '<w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">'
        '<wp:extent cx="$cx" cy="$cy"/><wp:effectExtent l="0" t="0" r="0" b="0"/>'
        '<wp:docPr id="$docPrId" name="Imagen $_imageCount"/>'
        '<wp:cNvGraphicFramePr><a:graphicFrameLocks xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" noChangeAspect="1"/></wp:cNvGraphicFramePr>'
        '<a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
        '<a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:nvPicPr><pic:cNvPr id="$docPrId" name="$file"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="$id"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>'
        '</a:graphicData></a:graphic></wp:inline></w:drawing>';
    final xml =
        '<w:p><w:pPr><w:jc w:val="center"/>${_rPr()}</w:pPr>'
        '<w:r><w:rPr>$_font<w:noProof/></w:rPr>$drawing</w:r></w:p>';
    if (!inline) raw(xml);
    return xml;
  }

  String get body => _body.toString();
}

/// Foto lista para el reporte (también la usa el PDF): enderezada según
/// EXIF y con su tamaño en píxeles.
({Uint8List bytes, int width, int height}) prepareReportImage(Uint8List bytes) {
  final i = _prepare(bytes);
  return (bytes: i.bytes, width: i.width, height: i.height);
}

/// Lee tamaño y formato. Si la foto viene girada por EXIF (típico del celular)
/// la endereza, porque Word no respeta esa marca y saldría de lado.
_DocImage _prepare(Uint8List bytes) {
  final isPng = bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50;
  if (isPng) {
    final (w, h) = _pngSize(bytes) ?? _decodedSize(bytes);
    return _DocImage(bytes, 'png', w, h);
  }
  final exif = img.decodeJpgExif(bytes);
  final orientation = exif?.imageIfd.hasOrientation == true
      ? exif!.imageIfd.orientation ?? 1
      : 1;
  if (orientation != 1) {
    final decoded = img.decodeJpg(bytes);
    if (decoded != null) {
      final fixed = img.bakeOrientation(decoded);
      return _DocImage(
        img.encodeJpg(fixed, quality: 85),
        'jpeg',
        fixed.width,
        fixed.height,
      );
    }
  }
  final (w, h) = _jpegSize(bytes) ?? _decodedSize(bytes);
  return _DocImage(bytes, 'jpeg', w, h);
}

(int, int)? _pngSize(Uint8List b) {
  if (b.length < 24) return null;
  final d = ByteData.sublistView(b);
  return (d.getUint32(16), d.getUint32(20));
}

(int, int)? _jpegSize(Uint8List b) {
  var i = 2;
  while (i + 9 < b.length) {
    if (b[i] != 0xFF) return null;
    final marker = b[i + 1];
    final len = (b[i + 2] << 8) | b[i + 3];
    // SOF0..SOF15 excepto DHT (C4), JPG (C8) y DAC (CC).
    if (marker >= 0xC0 &&
        marker <= 0xCF &&
        marker != 0xC4 &&
        marker != 0xC8 &&
        marker != 0xCC) {
      final h = (b[i + 5] << 8) | b[i + 6];
      final w = (b[i + 7] << 8) | b[i + 8];
      return (w, h);
    }
    i += 2 + len;
  }
  return null;
}

(int, int) _decodedSize(Uint8List b) {
  final d = img.decodeImage(b);
  if (d == null) return (800, 600);
  return (d.width, d.height);
}

Uint8List _pack(Uint8List template, _DocBuilder b, Report r) {
  final src = ZipDecoder().decodeBytes(template);
  final out = Archive();
  for (final f in src.files) {
    if (!f.isFile) continue;
    var data = f.content;
    switch (f.name) {
      case 'word/document.xml':
        data = _utf8(_fromUtf8(data).replaceFirst('{{BODY}}', b.body));
      case 'word/_rels/document.xml.rels':
        data = _utf8(
          _fromUtf8(data).replaceFirst('{{IMAGE_RELS}}', b.rels.toString()),
        );
      case 'word/header1.xml':
        data = _utf8(
          _fromUtf8(data)
              .replaceFirst('{{H_TITULO}}', _esc(r.site.title))
              .replaceFirst('{{H_FECHA}}', _date.format(r.startAt))
              .replaceFirst('{{H_VERSION}}', _esc(r.version))
              .replaceFirst('{{H_NOMBRE}}', _esc(r.site.name))
              .replaceFirst('{{H_DIRECCION}}', _esc(r.site.address))
              .replaceFirst('{{H_CLIENTE}}', _esc(r.site.client)),
        );
    }
    out.add(ArchiveFile.bytes(f.name, data));
  }
  b.media.forEach(
    (name, bytes) => out.add(ArchiveFile.bytes('word/media/$name', bytes)),
  );
  return ZipEncoder().encodeBytes(out);
}

String _fromUtf8(List<int> bytes) => utf8.decode(bytes);
Uint8List _utf8(String s) => Uint8List.fromList(utf8.encode(s));
