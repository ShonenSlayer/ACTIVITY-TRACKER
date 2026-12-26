import 'dart:convert';
import 'dart:typed_data';

/// Pure-Dart offline binary export codecs for PDF 1.4 and OOXML XLSX (.xlsx).
/// Contains zero `dart:io`, Flutter, or external third-party binary engine
/// dependencies so `lib/domain/` remains strictly portable across all targets.
abstract final class DocumentExportCodec {
  static const List<String> _csvSpreadsheetFormulaPrefixes = [
    '=',
    '+',
    '-',
    '@',
    '\t',
    '\r',
  ];

  /// Neutralizes spreadsheet formula injection in XLSX inline string cells
  /// (OWASP CSV/XLSX formula-injection defense), including leading whitespace.
  static String sanitizeSpreadsheetText(String raw) {
    if (raw.isEmpty) return raw;
    final trimmedLeft = raw.trimLeft();
    if (trimmedLeft.isEmpty) return raw;
    final first = trimmedLeft[0];
    if (_csvSpreadsheetFormulaPrefixes.contains(first) || first == '\n') {
      return "'$raw";
    }
    return raw;
  }

  /// Generates a valid single-or-multi-page PDF 1.4 document with Helvetica
  /// typography, word wrapping, page numbers, and accurate xref byte offsets.
  static Uint8List generatePdfBytes({
    required String title,
    required List<String> lines,
    String subtitle = '',
    DateTime? generatedAtUtc,
  }) {
    final safeTitle = _toPdfSafeAscii(
      title.trim().isEmpty ? 'Document' : title,
    );
    final safeSubtitle = _toPdfSafeAscii(subtitle.trim());
    final wrappedLines = <String>[];
    for (final raw in lines) {
      final cleaned = _toPdfSafeAscii(raw.replaceAll('\r', ''));
      if (cleaned.isEmpty) {
        wrappedLines.add('');
        continue;
      }
      for (final part in _wrapLine(cleaned, 86)) {
        wrappedLines.add(part);
      }
    }
    if (wrappedLines.isEmpty) {
      wrappedLines.add('(No records in this report)');
    }

    const int maxBodyLinesPerPage = 42;
    final pages = <List<String>>[];
    for (var i = 0; i < wrappedLines.length; i += maxBodyLinesPerPage) {
      final end = (i + maxBodyLinesPerPage > wrappedLines.length)
          ? wrappedLines.length
          : i + maxBodyLinesPerPage;
      pages.add(wrappedLines.sublist(i, end));
    }

    final pageCount = pages.length;
    final boldFontId = 4 + pageCount * 2;
    final objects = List<String>.filled(boldFontId + 1, '');

    final pageIds = <int>[];
    for (var p = 0; p < pageCount; p++) {
      final pageObjId = 4 + p * 2;
      final contentObjId = 5 + p * 2;
      pageIds.add(pageObjId);

      final streamBuf = StringBuffer();
      streamBuf.writeln('BT');
      streamBuf.writeln('/F2 15 Tf');
      streamBuf.writeln('50 755 Td');
      streamBuf.writeln('(${_escapePdfString(safeTitle)}) Tj');

      var yCursor = 736;
      if (p == 0 && safeSubtitle.isNotEmpty) {
        streamBuf.writeln('/F1 10 Tf');
        streamBuf.writeln('1 0 0 1 50 $yCursor Tm');
        streamBuf.writeln('(${_escapePdfString(safeSubtitle)}) Tj');
        yCursor -= 18;
      } else {
        yCursor -= 8;
      }

      streamBuf.writeln('/F1 10 Tf');
      for (final line in pages[p]) {
        streamBuf.writeln('1 0 0 1 50 $yCursor Tm');
        streamBuf.writeln('(${_escapePdfString(line)}) Tj');
        yCursor -= 15;
      }

      final stamp = generatedAtUtc == null
          ? ''
          : ' - Generated ${generatedAtUtc.toUtc().toIso8601String()}';
      final footer = _toPdfSafeAscii('Page ${p + 1} of $pageCount$stamp');
      streamBuf.writeln('/F1 8 Tf');
      streamBuf.writeln('1 0 0 1 50 32 Tm');
      streamBuf.writeln('(${_escapePdfString(footer)}) Tj');
      streamBuf.writeln('ET');

      final contentStr = streamBuf.toString();
      objects[pageObjId] =
          '$pageObjId 0 obj\n'
          '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] '
          '/Resources << /Font << /F1 3 0 R /F2 $boldFontId 0 R >> >> '
          '/Contents $contentObjId 0 R >>\nendobj\n';
      objects[contentObjId] =
          '$contentObjId 0 obj\n'
          '<< /Length ${latin1.encode(contentStr).length} >>\n'
          'stream\n$contentStr'
          'endstream\nendobj\n';
    }

    objects[1] = '1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n';
    final kids = pageIds.map((id) => '$id 0 R').join(' ');
    objects[2] =
        '2 0 obj\n<< /Type /Pages /Kids [$kids] /Count $pageCount >>\nendobj\n';
    objects[3] = '3 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>\nendobj\n';
    objects[boldFontId] =
        '$boldFontId 0 obj\n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>\nendobj\n';

    final out = BytesBuilder(copy: false);
    void writeAscii(String s) => out.add(latin1.encode(s));

    writeAscii('%PDF-1.4\n%ALT\n');
    final offsets = List<int>.filled(boldFontId + 1, 0);
    for (var id = 1; id <= boldFontId; id++) {
      offsets[id] = out.length;
      writeAscii(objects[id]);
    }
    final xrefStart = out.length;
    writeAscii('xref\n0 ${boldFontId + 1}\n');
    writeAscii('0000000000 65535 f \n');
    for (var id = 1; id <= boldFontId; id++) {
      writeAscii('${offsets[id].toString().padLeft(10, '0')} 00000 n \n');
    }
    writeAscii(
      'trailer\n<< /Size ${boldFontId + 1} /Root 1 0 R >>\n'
      'startxref\n$xrefStart\n%%EOF\n',
    );
    return out.toBytes();
  }

  /// Generates a valid OOXML `.xlsx` workbook packaged as a stored ZIP
  /// archive with CRC-32 checksums, inline strings, numeric typing, and
  /// formula-injection neutralization.
  static Uint8List generateXlsxBytes({
    required String sheetName,
    required List<String> headers,
    required List<List<Object?>> rows,
  }) {
    final safeSheetName = _sanitizeSheetName(sheetName);
    final worksheetXml = _buildWorksheetXml(headers: headers, rows: rows);
    final workbookXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" '
        'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
        '<sheets><sheet name="${_xmlEsc(safeSheetName)}" sheetId="1" r:id="rId1"/></sheets>'
        '</workbook>';

    const contentTypesXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'
        '</Types>';

    const rootRelsXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>'
        '</Relationships>';

    const workbookRelsXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
        '</Relationships>';

    final entries = <({String name, Uint8List bytes})>[
      (
        name: '[Content_Types].xml',
        bytes: Uint8List.fromList(utf8.encode(contentTypesXml)),
      ),
      (
        name: '_rels/.rels',
        bytes: Uint8List.fromList(utf8.encode(rootRelsXml)),
      ),
      (
        name: 'xl/workbook.xml',
        bytes: Uint8List.fromList(utf8.encode(workbookXml)),
      ),
      (
        name: 'xl/_rels/workbook.xml.rels',
        bytes: Uint8List.fromList(utf8.encode(workbookRelsXml)),
      ),
      (
        name: 'xl/worksheets/sheet1.xml',
        bytes: Uint8List.fromList(utf8.encode(worksheetXml)),
      ),
    ];

    return _buildStoredZip(entries);
  }

  static String _buildWorksheetXml({
    required List<String> headers,
    required List<List<Object?>> rows,
  }) {
    final buf = StringBuffer()
      ..write('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>')
      ..write(
        '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>',
      );

    void writeRow(int rowIndexOneBased, List<Object?> cells) {
      buf.write('<row r="$rowIndexOneBased">');
      for (var col = 0; col < cells.length; col++) {
        final ref = '${_colName(col)}$rowIndexOneBased';
        final val = cells[col];
        if (val is num && val.isFinite) {
          buf.write('<c r="$ref" t="n"><v>$val</v></c>');
        } else {
          final safe = sanitizeSpreadsheetText((val ?? '').toString());
          buf.write(
            '<c r="$ref" t="inlineStr"><is><t xml:space="preserve">${_xmlEsc(safe)}</t></is></c>',
          );
        }
      }
      buf.write('</row>');
    }

    if (headers.isNotEmpty) {
      writeRow(1, headers);
    }
    final rowOffset = headers.isNotEmpty ? 2 : 1;
    for (var i = 0; i < rows.length; i++) {
      writeRow(rowOffset + i, rows[i]);
    }
    buf.write('</sheetData></worksheet>');
    return buf.toString();
  }

  static String _colName(int zeroBased) {
    var n = zeroBased + 1;
    final chars = <String>[];
    while (n > 0) {
      final rem = (n - 1) % 26;
      chars.insert(0, String.fromCharCode(65 + rem));
      n = (n - 1) ~/ 26;
    }
    return chars.join();
  }

  static String _sanitizeSheetName(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[:\\/?*\[\]]'), ' ').trim();
    if (cleaned.isEmpty) return 'Report';
    return cleaned.length > 31 ? cleaned.substring(0, 31) : cleaned;
  }

  static String _xmlEsc(String s) {
    final clean = s.replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
    return clean
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _escapePdfString(String s) =>
      s.replaceAll('\\', r'\\').replaceAll('(', r'\(').replaceAll(')', r'\)');

  static String _toPdfSafeAscii(String s) {
    final buf = StringBuffer();
    for (final rune in s.runes) {
      if (rune >= 0x20 && rune <= 0x7E) {
        buf.writeCharCode(rune);
      } else if (rune == 0x2022 || rune == 0x00B7) {
        buf.write('*');
      } else if (rune == 0x2013 || rune == 0x2014) {
        buf.write('-');
      } else if (rune == 0x2018 || rune == 0x2019) {
        buf.write("'");
      } else if (rune == 0x201C || rune == 0x201D) {
        buf.write('"');
      } else if (rune == 0x09) {
        buf.write('  ');
      } else if (rune == 0x0A) {
        buf.write('\n');
      } else if (rune > 0x7E) {
        buf.write('?');
      }
    }
    return buf.toString();
  }

  static List<String> _wrapLine(String text, int maxWidth) {
    final chunks = <String>[];
    for (final rawLine in text.split('\n')) {
      var remaining = rawLine;
      if (remaining.isEmpty) {
        chunks.add('');
        continue;
      }
      while (remaining.length > maxWidth) {
        var cut = remaining.lastIndexOf(' ', maxWidth);
        if (cut <= 0) cut = maxWidth;
        chunks.add(remaining.substring(0, cut).trimRight());
        remaining = remaining.substring(cut).trimLeft();
      }
      if (remaining.isNotEmpty) {
        chunks.add(remaining);
      }
    }
    return chunks;
  }

  static Uint8List _buildStoredZip(
    List<({String name, Uint8List bytes})> items,
  ) {
    final archive = BytesBuilder(copy: false);
    final centralDir = BytesBuilder(copy: false);

    for (final item in items) {
      final nameBytes = utf8.encode(item.name);
      final crc = _crc32(item.bytes);
      final localHeaderOffset = archive.length;

      // Local File Header (30 bytes + name)
      final lfh = ByteData(30);
      lfh.setUint32(0, 0x04034B50, Endian.little);
      lfh.setUint16(4, 20, Endian.little); // version needed 2.0
      lfh.setUint16(6, 0x0800, Endian.little); // UTF-8 filename flag
      lfh.setUint16(8, 0, Endian.little); // compression 0 = STORE
      lfh.setUint16(10, 0, Endian.little); // mod time
      lfh.setUint16(12, 0x5421, Endian.little); // mod date
      lfh.setUint32(14, crc, Endian.little);
      lfh.setUint32(18, item.bytes.length, Endian.little);
      lfh.setUint32(22, item.bytes.length, Endian.little);
      lfh.setUint16(26, nameBytes.length, Endian.little);
      lfh.setUint16(28, 0, Endian.little);

      archive.add(lfh.buffer.asUint8List());
      archive.add(nameBytes);
      archive.add(item.bytes);

      // Central Directory File Header (46 bytes + name)
      final cdfh = ByteData(46);
      cdfh.setUint32(0, 0x02014B50, Endian.little);
      cdfh.setUint16(4, 20, Endian.little); // version made by
      cdfh.setUint16(6, 20, Endian.little); // version needed
      cdfh.setUint16(8, 0x0800, Endian.little); // UTF-8
      cdfh.setUint16(10, 0, Endian.little); // STORE
      cdfh.setUint16(12, 0, Endian.little);
      cdfh.setUint16(14, 0x5421, Endian.little);
      cdfh.setUint32(16, crc, Endian.little);
      cdfh.setUint32(20, item.bytes.length, Endian.little);
      cdfh.setUint32(24, item.bytes.length, Endian.little);
      cdfh.setUint16(28, nameBytes.length, Endian.little);
      cdfh.setUint16(30, 0, Endian.little);
      cdfh.setUint16(32, 0, Endian.little);
      cdfh.setUint16(34, 0, Endian.little);
      cdfh.setUint16(36, 0, Endian.little);
      cdfh.setUint32(38, 0, Endian.little);
      cdfh.setUint32(42, localHeaderOffset, Endian.little);

      centralDir.add(cdfh.buffer.asUint8List());
      centralDir.add(nameBytes);
    }

    final cdOffset = archive.length;
    final cdBytes = centralDir.toBytes();
    archive.add(cdBytes);

    final eocd = ByteData(22);
    eocd.setUint32(0, 0x06054B50, Endian.little);
    eocd.setUint16(4, 0, Endian.little);
    eocd.setUint16(6, 0, Endian.little);
    eocd.setUint16(8, items.length, Endian.little);
    eocd.setUint16(10, items.length, Endian.little);
    eocd.setUint32(12, cdBytes.length, Endian.little);
    eocd.setUint32(16, cdOffset, Endian.little);
    eocd.setUint16(20, 0, Endian.little);
    archive.add(eocd.buffer.asUint8List());

    return archive.toBytes();
  }

  static int _crc32(Uint8List data) {
    var crc = 0xFFFFFFFF;
    for (final byte in data) {
      crc ^= byte;
      for (var bit = 0; bit < 8; bit++) {
        if ((crc & 1) != 0) {
          crc = (crc >>> 1) ^ 0xEDB88320;
        } else {
          crc >>>= 1;
        }
      }
    }
    return (~crc) & 0xFFFFFFFF;
  }
}
