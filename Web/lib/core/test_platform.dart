import 'workspace.dart';

bool get pageVisible => true;
bool get canRecordVoice => false;
Data? testSelection;
Future<Data?> pickWebFile(bool image) async => testSelection;
void downloadWeb(String action, Data? data) =>
    throw UnsupportedError('Browser');
Future<T?> voiceWeb<T>(String action, Data? args) async => null;
