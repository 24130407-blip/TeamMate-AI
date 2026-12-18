import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'workspace.dart';

bool get pageVisible => !web.document.hidden;
@JS('tmPick')
external JSPromise<JSObject?> _pick(JSBoolean image);
Future<Data?> pickWebFile(bool image) async {
  final file = await _pick(image.toJS).toDart;
  if (file == null) return null;
  return data(file.dartify());
}

@JS('tmDownload')
external void _download(JSString action, JSAny? data);
void downloadWeb(String action, Data? fields) =>
    _download(action.toJS, fields.jsify());
@JS('tmVoice')
external JSPromise<JSAny?> _voice(JSString action, JSAny? data);
@JS('tmCanRecord')
external bool get canRecordVoice;
Future<T?> voiceWeb<T>(String action, Data? args) async {
  final result = await _voice(action.toJS, args.jsify()).toDart;
  return result?.dartify() as T?;
}
