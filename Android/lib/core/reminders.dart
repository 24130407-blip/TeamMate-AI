import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'workspace.dart';

Future<void> showDeadlineReminder(String uid, List<Data> tasks) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  final now = DateTime.now();
  final until = now.add(const Duration(hours: 24)).millisecondsSinceEpoch;
  final due = tasks.where(
    (task) =>
        task['status'] != 'done' &&
        task['deadline'] is int &&
        (task['deadline'] as int) >= now.millisecondsSinceEpoch &&
        (task['deadline'] as int) <= until,
  );
  final future =
      tasks
          .where((t) => t['status'] != 'done' && t['deadline'] is int)
          .map((t) => t['deadline'] as int)
          .where((ms) => ms > now.millisecondsSinceEpoch + 3600000)
          .toList()
        ..sort();
  try {
    final next = future.firstOrNull;
    await const MethodChannel('vn.teammate/reminders').invokeMethod<void>(
      'schedule',
      {'at': next == null ? null : next - (next > until ? 86400000 : 3600000)},
    );
    if (due.isEmpty) return;
    await const MethodChannel('vn.teammate/reminders')
        .invokeMethod<void>('deadline', {
          'uid': uid,
          'day': now.toIso8601String().substring(0, 10),
          'count': due.length,
        });
  } on PlatformException catch (_) {
    // A failed notification must not interrupt the dashboard.
  } on MissingPluginException catch (_) {
    // Native reminders are available in the Android application.
  }
}
