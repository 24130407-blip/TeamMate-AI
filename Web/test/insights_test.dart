import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:teammate_ai/core/workspace.dart';
import 'package:teammate_ai/features/projects/insights.dart';
import 'package:teammate_ai/features/reports/task_report.dart';
import 'package:teammate_ai/features/reports/workbook.dart';

final now = DateTime.now().millisecondsSinceEpoch;
final tasks = <Data>[
  {
    'id': 'a',
    'title': '=SUM(2,3) & <kiểm tra>',
    'assigneeId': 'bao',
    'status': 'done',
    'startDate': now - 86400000,
    'deadline': now + 86400000,
  },
  {
    'id': 'b',
    'title': 'Nghiệm thu bộ lọc',
    'assigneeId': 'hiep',
    'status': 'review',
    'startDate': now - 86400000,
    'deadline': now - 1000,
  },
];
const people = {'bao': 'Bảo', 'hiep': 'Hiệp'};

class _Repo extends WorkspaceRepository {
  final queries = <Data>[];
  @override
  Future<Data> ask(Data fields) async {
    queries.add(fields);
    return {
      'content': 'Đối chiếu với kịch bản.',
      'engine': 'qwen3',
      'size': '4B',
    };
  }

  @override
  Future<Data> call(String action, [Data fields = const {}]) async {
    expect(action, 'project');
    return {
      'name': 'TeamMate',
      'leader': true,
      'people': [
        for (final p in people.entries) {'id': p.key, 'fullName': p.value},
      ],
      'tasks': tasks,
      'recentChanges': [
        {
          'taskId': 'b',
          'uid': 'bao',
          'createdAt': now,
          'activityType': 'report',
        },
      ],
    };
  }
}

void main() {
  test('Workbook has 2 worksheets with literal text and correct counts', () {
    final zipped = ZipDecoder().decodeBytes(
      projectWorkbook('Bài tập', tasks, people),
    );
    String sheet(int i) =>
        utf8.decode(zipped.findFile('xl/worksheets/sheet$i.xml')!.content);
    expect(sheet(1), contains('=SUM(2,3) &amp; &lt;kiểm tra&gt;'));
    expect(sheet(1), isNot(contains('<f>')));
    expect(sheet(2), contains('Hiệp'));
    expect(sheet(2), contains('<v>50</v>'));
    expect(sheet(2), contains('Tổng cộng'));
  });
  testWidgets('Gantt and history use authorised data on compact Android', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 720);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _Repo();
    await tester.pumpWidget(
      Provider<WorkspaceRepository>.value(
        value: repo,
        child: const MaterialApp(home: Insights('team', 'project')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nghiệm thu bộ lọc'), findsOneWidget);
    await tester.tap(find.text('Chưa xong').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('SUM('), findsNothing);
    await tester.tap(find.byTooltip('Tuần trước'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rủi ro'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Quá hạn'), findsWidgets);
    await tester.tap(find.text('Lịch sử'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Gửi báo cáo'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
  testWidgets('AI review is an explicit private read, never a decision', (
    tester,
  ) async {
    final repo = _Repo();
    await tester.pumpWidget(
      Provider<WorkspaceRepository>.value(
        value: repo,
        child: MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                ReportCard(
                  'team',
                  {
                    'reportId': 'report',
                    'projectId': 'project',
                    'taskId': 'task',
                    'status': 'review',
                    'createdAt': now,
                    'author': 'Hiệp',
                    'assignee': 'Hiệp',
                    'taskTitle': 'Kanban',
                    'projectName': 'TeamMate',
                    'result': 'Đã thử',
                  },
                  true,
                  () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nhờ AI rà soát báo cáo'));
    await tester.pumpAndSettle();
    expect(repo.queries, isEmpty);
    await tester.tap(find.text('Phân tích với Qwen3'));
    await tester.pumpAndSettle();
    expect(repo.queries.single['reportId'], 'report');
    expect(repo.queries.single['mode'], 'reviewReport');
    expect(find.text('Đối chiếu với kịch bản.'), findsOneWidget);
  });
}
