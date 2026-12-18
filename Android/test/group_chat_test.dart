import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:teammate_ai/core/widgets.dart';
import 'package:teammate_ai/core/workspace.dart';
import 'package:teammate_ai/features/teams/group_chat_screen.dart';

class _Session extends Fake with ChangeNotifier implements Session {
  @override
  User? get user => null;
}

class _Repository extends WorkspaceRepository {
  final calls = <Data>[];
  bool offline = false;
  final history = <Data>[
    {
      'kind': 'completion',
      'taskTitle': 'Kiểm tra Kanban',
      'author': 'Bảo',
      'assignee': 'Hiệp',
      'projectName': 'Ứng dụng',
    },
    {'kind': 'text', 'text': 'Mình gửi bản nháp.', 'author': 'Uyên'},
  ];

  @override
  Future<Data> call(String action, [Data fields = const {}]) async {
    calls.add({'action': action, ...fields});
    if (action == 'groupMessages') {
      final from = int.tryParse(fields['after'] ?? '') ?? 0;
      final messages = [
        for (int i = from; i < history.length; i++)
          {
            ...history[i],
            'id': '${i + 1}',
            'authorId': 'u',
            'createdAt': 1200000 + i,
          },
      ];
      return {
        'messages': from == 0 ? messages.reversed.toList() : messages,
        'newest': '${history.length}',
      };
    }
    if (action == 'sendGroupMessage') {
      if (offline) throw const FormatException('Mất kết nối');
      history.add({'kind': 'text', 'text': fields['text']});
    }
    if (action == 'uploadChatFile') {
      history.add({'kind': 'file', 'fileName': fields['name'], 'bytes': 3});
    }
    if (action == 'downloadChatFile') {
      return {'name': 'demo.txt', 'bytes': 'YWJj'};
    }
    return {};
  }

  @override
  Future<Data> ask(Data fields) async {
    expect(fields['source'], 'group_chat');
    expect(fields['teamId'], 'demo');
    return {'engine': 'local', 'content': 'Tiến độ 80%'};
  }
}

void main() {
  testWidgets(
    'chat loads, sends text, exchanges a file and opens a private summary',
    (tester) async {
      const files = MethodChannel('vn.teammate/chat_files');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      bool saved = false;
      messenger.setMockMethodCallHandler(files, (call) async {
        if (call.method == 'pick') {
          return {
            'name': 'demo.txt',
            'bytes': Uint8List.fromList([97, 98, 99]),
          };
        }
        expect(call.method, 'save');
        expect(call.arguments['bytes'], [97, 98, 99]);
        saved = true;
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(files, null));
      final repo = _Repository();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<WorkspaceRepository>.value(value: repo),
            ChangeNotifierProvider<Session>.value(value: _Session()),
          ],
          child: const MaterialApp(
            home: GroupChatScreen(teamId: 'demo', name: 'TeamMate AI'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Đã hoàn thành'), findsOneWidget);
      expect(find.text('Phụ trách · Hiệp'), findsOneWidget);
      expect(find.text('Đã duyệt · Bảo'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Đồng ý');
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi tin nhắn'));
      await tester.pumpAndSettle();
      expect(repo.history.last['text'], 'Đồng ý');
      expect(find.text('Đồng ý'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.attach_file));
      await tester.pumpAndSettle();
      expect(find.text('Gửi tệp vào nhóm?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      repo.history.add({'kind': 'file', 'fileName': 'demo.txt', 'bytes': 3});
      await tester.enterText(find.byType(TextField), 'Xem tệp');
      await tester.pump();
      await tester.tap(find.byTooltip('Gửi tin nhắn'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('demo.txt'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Lưu về máy'));
      await tester.pumpAndSettle();
      expect(saved, true);
      await tester.tap(find.text('Tóm tắt'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hôm nay'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Tiến độ 80%'), findsOneWidget);
      expect(find.text('Thống kê cơ bản'), findsOneWidget);
      expect(repo.history.length, 5);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Mất kết nối giữ nguyên tin nhắn và gửi lại cùng mã', (
    tester,
  ) async {
    final repo = _Repository()..offline = true;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<WorkspaceRepository>.value(value: repo),
          ChangeNotifierProvider<Session>.value(value: _Session()),
        ],
        child: const MaterialApp(
          home: GroupChatScreen(teamId: 'demo', name: 'Nhóm thử'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Đợi mình nhé');
    await tester.pump();
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    await tester.pumpAndSettle();
    expect(find.text('Gửi lại'), findsOneWidget);
    expect(find.text('Đợi mình nhé'), findsOneWidget);
    repo.offline = false;
    await tester.tap(find.text('Gửi lại'));
    await tester.pumpAndSettle();
    final attempts = repo.calls
        .where((r) => r['action'] == 'sendGroupMessage')
        .toList();
    expect(attempts.length, 2);
    expect(attempts.first['clientId'], isNotNull);
    expect(attempts.first['clientId'], attempts.last['clientId']);
    expect(repo.history.where((m) => m['text'] == 'Đợi mình nhé').length, 1);
    expect(find.text('Gửi lại'), findsNothing);
  });
  testWidgets('reload displays the updated response', (tester) async {
    var count = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Loaded(
            fetch: () async => {'count': ++count},
            builder: (data, reload) =>
                TextButton(onPressed: reload, child: Text('${data['count']}')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
  });
}
