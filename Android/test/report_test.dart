import 'package:flutter/services.dart';
import 'package:teammate_ai/features/reports/export.dart';
import 'package:teammate_ai/features/files/attachments.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:teammate_ai/core/workspace.dart';
import 'package:teammate_ai/features/reports/task_report.dart';

class _Repo extends WorkspaceRepository {
  final calls = <Data>[];
  @override
  Future<Data> call(String action, [Data fields = const {}]) async {
    calls.add({'action': action, ...fields});
    return {};
  }
}

void main() {
  testWidgets('Tạo dữ liệu PDF tiếng Việt trước khi gọi bộ chọn tệp Android', (
    t,
  ) async {
    final platform =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Uint8List? saved;
    platform.setMockMethodCallHandler(filesChannel, (call) async {
      expect(call.method, 'save');
      expect(call.arguments['name'], 'Bao-cao-TeamMate.pdf');
      saved = call.arguments['bytes'] as Uint8List;
      return true;
    });
    addTearDown(() => platform.setMockMethodCallHandler(filesChannel, null));
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReportExport(
            teamId: 'team',
            allowShare: false,
            report: {
              'createdAt': 12345000,
              'content': 'Đã nghiệm thu bộ lọc.\nBảo, Hiệp, Linh và Uyên.',
            },
          ),
        ),
      ),
    );
    expect(find.text('Chia sẻ vào chat'), findsNothing);
    final callback = t
        .widget<TextButton>(find.widgetWithText(TextButton, 'Lưu PDF'))
        .onPressed!;
    await t.runAsync(() async {
      await rootBundle.load('assets/fonts/BeVietnamPro-Regular.ttf');
      callback();
      for (int n = 0; n < 40 && saved == null; n++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    await t.pumpAndSettle();
    expect(saved, isNotNull);
    final pdf = saved!;
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    expect(String.fromCharCodes(pdf.skip(pdf.length - 20)), contains('%%EOF'));
  });

  const task = {
    'teamId': 'team',
    'projectId': 'proj',
    'id': 'work',
    'title': 'Làm Kanban',
  };
  const report = {
    'projectId': 'proj',
    'taskId': 'work',
    'taskTitle': 'Làm Kanban',
    'projectName': 'Ứng dụng',
    'author': 'Hiệp',
    'reportId': 'report',
    'result': 'Hoàn tất kéo thả',
    'status': 'review',
    'createdAt': 1200000,
  };
  testWidgets('Người phụ trách xem trước rồi xác nhận báo cáo', (t) async {
    final repo = _Repo();
    await t.pumpWidget(
      Provider<WorkspaceRepository>.value(
        value: repo,
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () => sendReport(ctx, task, 'Hiệp'),
                child: const Text('Mở biểu mẫu'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Mở biểu mẫu'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, 'Hoàn tất kéo thả');
    await t.drag(find.byType(ListView).first, const Offset(0, -600));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Xem trước và gửi'));
    await t.pumpAndSettle();
    await t.tap(find.text('Xem trước và gửi'));
    await t.pumpAndSettle();
    expect(find.text('Xem trước báo cáo'), findsOneWidget);
    expect(repo.calls, isEmpty);
    await t.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Gửi báo cáo'),
      ),
    );
    await t.pumpAndSettle();
    expect(repo.calls.single['action'], 'submitReport');
    expect(repo.calls.single['result'], 'Hoàn tất kéo thả');
    expect(repo.calls.single['taskId'], 'work');
  });
  for (final leader in [true, false]) {
    testWidgets('Quyền phê duyệt thẻ báo cáo · trưởng nhóm $leader', (t) async {
      final repo = _Repo();
      var refreshed = false;
      await t.pumpWidget(
        Provider<WorkspaceRepository>.value(
          value: repo,
          child: MaterialApp(
            home: Scaffold(
              body: ListView(
                children: [
                  ReportCard('team', report, leader, () => refreshed = true),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('Phê duyệt'), leader ? findsOneWidget : findsNothing);
      expect(
        find.text('Yêu cầu chỉnh sửa'),
        leader ? findsOneWidget : findsNothing,
      );
      if (leader) {
        await t.tap(find.text('Phê duyệt'));
        await t.pumpAndSettle();
        expect(repo.calls, isEmpty);
        await t.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Phê duyệt'),
          ),
        );
        await t.pumpAndSettle();
        expect(repo.calls.single['decision'], 'approve');
        expect(repo.calls.single['reportId'], 'report');
        expect(refreshed, true);
      }
    });
  }
}
