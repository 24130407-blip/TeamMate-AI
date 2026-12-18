import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../../core/workspace.dart';

String _xml(Object? value) => const HtmlEscape(
  HtmlEscapeMode.element,
).convert(label(value).replaceAll(RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]'), ''));

/// Portable Open XML workbook. User input is always an inline string, never a formula.
Uint8List projectWorkbook(
  String name,
  List<Data> tasks,
  Map<String, String> people,
) {
  final zip = Archive();
  void part(String path, String value) => zip.addFile(
    ArchiveFile.string(
      path,
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>$value',
    ),
  );
  const doc =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  const rel = 'http://schemas.openxmlformats.org/package/2006/relationships';
  const main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  const mime = 'application/vnd.openxmlformats-officedocument.spreadsheetml';
  part(
    '[Content_Types].xml',
    '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="$mime.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="$mime.worksheet+xml"/><Override PartName="/xl/worksheets/sheet2.xml" ContentType="$mime.worksheet+xml"/><Override PartName="/xl/styles.xml" ContentType="$mime.styles+xml"/></Types>',
  );
  part(
    '_rels/.rels',
    '<Relationships xmlns="$rel"><Relationship Id="r1" Type="$doc/officeDocument" Target="xl/workbook.xml"/></Relationships>',
  );
  part(
    'xl/workbook.xml',
    '<workbook xmlns="$main" xmlns:r="$doc"><sheets><sheet name="Nhiệm vụ" sheetId="1" r:id="r1"/><sheet name="Thành viên" sheetId="2" r:id="r2"/></sheets></workbook>',
  );
  part(
    'xl/_rels/workbook.xml.rels',
    '<Relationships xmlns="$rel"><Relationship Id="r1" Type="$doc/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="r2" Type="$doc/worksheet" Target="worksheets/sheet2.xml"/><Relationship Id="r3" Type="$doc/styles" Target="styles.xml"/></Relationships>',
  );
  part(
    'xl/styles.xml',
    '<styleSheet xmlns="$main"><fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><color rgb="FFFFFFFF"/><name val="Calibri"/></font></fonts><fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FF3947A5"/></patternFill></fill></fills><borders count="1"><border/></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFill="1" applyFont="1"/></cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>',
  );
  void sheet(int index, List<int> widths, List<List<Object?>> records) {
    final out = StringBuffer(
      '<worksheet xmlns="$main"><sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><cols>',
    );
    for (final (i, w) in widths.indexed) {
      out.write(
        '<col min="${i + 1}" max="${i + 1}" width="$w" customWidth="1"/>',
      );
    }
    out.write('</cols><sheetData>');
    for (final (i, row) in records.indexed) {
      out.write('<row r="${i + 1}" ht="22" customHeight="1">');
      for (final (j, v) in row.indexed) {
        final ref = '${String.fromCharCode(65 + j)}${i + 1}';
        if (v is num) {
          out.write('<c r="$ref"><v>$v</v></c>');
        } else {
          out.write(
            '<c r="$ref" s="${i == 0 ? 1 : 0}" t="inlineStr"><is><t xml:space="preserve">${_xml(v)}</t></is></c>',
          );
        }
      }
      out.write('</row>');
    }
    out.write(
      '</sheetData><autoFilter ref="A1:${String.fromCharCode(64 + widths.length)}${records.length}"/></worksheet>',
    );
    part('xl/worksheets/sheet$index.xml', out.toString());
  }

  final now = DateTime.now().millisecondsSinceEpoch;
  bool late(Data t) =>
      t['status'] != 'done' && t['deadline'] is int && t['deadline'] < now;
  sheet(
    1,
    [38, 54, 22, 22, 18, 18, 18, 14],
    [
      [
        'Dự án',
        'Nhiệm vụ',
        'Phụ trách',
        'Trạng thái',
        'Ưu tiên',
        'Bắt đầu',
        'Hạn chót',
        'Quá hạn',
      ],
      for (final t in tasks)
        [
          name,
          t['title'],
          people[t['assigneeId']] ?? 'Chưa giao',
          states[t['status']],
          priorities[t['priority']],
          dateLabel(t['startDate']),
          dateLabel(t['deadline']),
          late(t) ? 'Có' : '',
        ],
    ],
  );
  final summary = <List<Object?>>[
    [
      'Thành viên',
      'Tổng số',
      'Đã xong',
      'Đang làm',
      'Chờ duyệt',
      'Chưa bắt đầu',
      'Quá hạn',
      'Hoàn thành (%)',
    ],
  ];
  void add(String title, List<Data> group) {
    int count(String status) =>
        group.where((t) => t['status'] == status).length;
    summary.add([
      title,
      group.length,
      count('done'),
      count('progress'),
      count('review'),
      count('todo'),
      group.where(late).length,
      group.isEmpty ? 0 : (100 * count('done') / group.length).round(),
    ]);
  }

  for (final entry in people.entries) {
    add(entry.value, tasks.where((t) => t['assigneeId'] == entry.key).toList());
  }
  final other = tasks
      .where((t) => !people.containsKey(t['assigneeId']))
      .toList();
  if (other.isNotEmpty) {
    add('Chưa giao', other);
  }
  add('Tổng cộng', tasks);
  sheet(2, [32, 16, 18, 18, 18, 20, 16, 22], summary);
  return ZipEncoder().encodeBytes(zip);
}
