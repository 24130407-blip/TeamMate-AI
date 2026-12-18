import 'platform.dart';

import 'package:http/http.dart' as http;

import 'dart:convert';

import 'workspace.dart';

Future<String?> pickAvatar() async {
  final selected = await pickWebFile(true);
  if (selected == null) return null;
  final bytes = selected['bytes'];
  if (bytes.length == 0 || bytes.length > 5 * 1024 * 1024) {
    throw const FormatException('Ảnh đại diện tối đa 5 MB.');
  }
  final res = await http.post(
    api('avatar'),
    headers: {...apiHeaders, 'Content-Type': 'application/octet-stream'},
    body: bytes,
  );
  if (res.statusCode != 200) {
    throw const FormatException('Chọn ảnh JPEG, PNG hoặc WebP tối đa 5 MB.');
  }
  return jsonDecode(res.body)['url'];
}
