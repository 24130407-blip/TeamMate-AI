import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:teammate_ai/core/workspace.dart';
import 'package:teammate_ai/features/ai_assistant/assistant_screen.dart';

class _Demo extends WorkspaceRepository {
  bool online = true;
  @override
  Future<Data> ask(Data fields) async {
    expect(fields['mode'], 'capabilities');
    return {'engine': online ? 'qwen3' : 'local', 'localDemo': true};
  }

  @override
  Future<Data> call(String action, [Data fields = const {}]) async {
    expect(action, 'teamChat');
    return {
      'messages': [
        {'engine': 'local', 'content': '4/5 nhiệm vụ'},
        {'engine': 'qwen3', 'content': 'Gợi ý diễn tập.'},
      ],
    };
  }
}

void main() {
  testWidgets(
    'Qwen3 status refresh keeps the original engine on past replies',
    (tester) async {
      final demo = _Demo();
      await tester.pumpWidget(
        Provider<WorkspaceRepository>.value(
          value: demo,
          child: MaterialApp(
            home: AssistantScreen(
              project: const {'name': 'TeamMate', 'leader': true},
              teamId: 'team',
              projectId: '',
              openTask: (_) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Qwen3 1.7B'), findsOneWidget);
      expect(find.text('Qwen3 · Cục bộ'), findsOneWidget);
      expect(find.text('Thống kê cơ bản'), findsOneWidget);
      demo.online = false;
      await tester.tap(find.byTooltip('Kiểm tra kết nối AI'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Qwen3 chưa sẵn sàng'), findsOneWidget);
      expect(find.text('Qwen3 · Cục bộ'), findsOneWidget);
      expect(find.textContaining('OpenAI'), findsNothing);
    },
  );
}
