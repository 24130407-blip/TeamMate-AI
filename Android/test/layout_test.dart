import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:teammate_ai/core/workspace.dart';
import 'package:teammate_ai/design/theme.dart';
import 'package:teammate_ai/features/dashboard/dashboard.dart';

class _Session extends Fake with ChangeNotifier implements Session {
  @override
  User? get user => null;
}

class _Repo extends WorkspaceRepository {
  @override
  Future<Data> call(String action, [Data fields = const {}]) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return {
      'profile': {'fullName': 'Người kiểm thử có tên rất dài'},
      'teams': [
        {
          'id': 't',
          'name': 'Nhóm TeamMate AI phát triển ứng dụng di động',
          'role': 'leader',
          'memberCount': 4,
          'roster': [],
          'unread': 2,
        },
      ],
      'projects': [
        {
          'teamId': 't',
          'id': 'p',
          'name': 'Ứng dụng Flutter',
          'summary': {'percent': 50},
          'status': 'active',
          'deadline': now,
        },
      ],
      'tasks': [
        {
          'id': 'task',
          'teamId': 't',
          'title': 'Rà soát hiển thị trang chủ khi bàn phím đang mở',
          'deadline': now,
          'status': 'progress',
          'priority': 'urgent',
        },
      ],
    };
  }
}

void main() {
  for (final width in [320.0, 411.0, 768.0]) {
    testWidgets('Thanh điều hướng, chế độ màu và bảng công việc rộng $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 720);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<Appearance>(create: (_) => Appearance()),
            ChangeNotifierProvider<Session>.value(value: _Session()),
            Provider<WorkspaceRepository>.value(value: _Repo()),
          ],
          child: MaterialApp(
            theme: design(width == 320 ? Brightness.dark : Brightness.light),
            home: const Dashboard(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Trang chủ'), findsOneWidget);
      expect(find.text('Tiến độ công việc'), findsOneWidget);
      await tester.tap(find.text('Công việc').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Rà soát');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tin nhắn').last);
      await tester.pumpAndSettle();
      expect(find.text('Tìm nhóm trò chuyện'), findsOneWidget);
      await tester.tap(find.text('Công việc').last);
      await tester.pumpAndSettle();
      expect(find.text('Rà soát'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
