import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teammate_ai/features/dashboard/dashboard.dart';
import 'package:teammate_ai/features/tasks/task_panel.dart';

void main() {
  testWidgets('tổng quan hiển thị đúng số liệu đã nhận', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Metrics({
            'total': 14,
            'counts': {'todo': 5, 'progress': 3, 'review': 2, 'done': 4},
            'overdue': ['a', 'b'],
          }),
        ),
      ),
    );
    expect(find.text('14'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Hoàn thành'), findsOneWidget);
    expect(find.text('Quá hạn'), findsOneWidget);
  });

  testWidgets('trình sửa nhiệm vụ kiểm tra tên và trả dữ liệu khi lưu', (
    tester,
  ) async {
    Map<String, dynamic>? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                saved = await taskEditor(context, {}, const {'u1': 'Uyên'});
              },
              child: const Text('Tạo nhiệm vụ'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Tạo nhiệm vụ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập'), findsOneWidget);
    expect(saved, isNull);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Tên nhiệm vụ'),
      'Hoàn thiện đặc tả',
    );
    await tester.tap(find.text('Lưu'));
    await tester.pumpAndSettle();
    expect(saved?['title'], 'Hoàn thiện đặc tả');
    expect(saved?['priority'], 'medium');
    expect(saved?['deadline'], greaterThan(saved?['startDate']));
  });
}
