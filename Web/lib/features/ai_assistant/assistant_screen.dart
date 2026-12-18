import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../core/workspace.dart';
import '../tasks/task_panel.dart';

String aiEngineLabel(Object? engine) => switch (engine) {
  'qwen3' => 'Qwen3 · Cục bộ',
  'openai' => 'OpenAI',
  _ => 'Thống kê cơ bản',
};

class AssistantScreen extends StatefulWidget {
  const AssistantScreen({
    super.key,
    required this.project,
    required this.teamId,
    required this.projectId,
    required this.openTask,
  });
  final Data project;
  final String teamId;
  final String projectId;
  final Future<void> Function(String) openTask;
  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final input = TextEditingController();
  final scroll = ScrollController();
  List<Data> conversations = [];
  List<Data> messages = [];
  String? conversationId;
  String mode = 'ask';
  bool loading = true;
  bool sending = false;
  String? loadError;
  String? engine;
  String size = '1.7B';
  bool localDemo = false;
  bool checking = false;
  Future<void> checkAssistant() async {
    if (checking) return;
    setState(() => checking = true);
    try {
      final reply = await repository.ask({'mode': 'capabilities'});
      if (mounted) {
        setState(() {
          engine =
              reply['engine'] ??
              (reply['configured'] == true ? 'openai' : 'local');
          size = label(reply['size'], '1.7B');
          localDemo = reply['localDemo'] == true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => engine = null);
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  bool get teamScope => widget.projectId.isEmpty;
  Data get scope => {
    'teamId': widget.teamId,
    if (!teamScope) 'projectId': widget.projectId,
  };
  late final repository = context.read<WorkspaceRepository>();
  bool get leader => !teamScope && widget.project['leader'] == true;

  @override
  void initState() {
    super.initState();
    load();
    checkAssistant();
  }

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  void scrollEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && scroll.hasClients) {
      scroll.jumpTo(scroll.position.maxScrollExtent);
    }
  });

  Future<void> load([String? selected]) async {
    setState(() {
      loading = true;
      loadError = null;
    });
    try {
      final answer = await repository.call(teamScope ? 'teamChat' : 'chat', {
        ...scope,
        'conversationId': selected,
      });
      if (!mounted) return;
      setState(() {
        conversations = rows(answer['conversations']);
        messages = rows(answer['messages']);
        conversationId = selected;
      });
      scrollEnd();
    } catch (error) {
      if (mounted) setState(() => loadError = errorLabel(error));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> send() async {
    final question = input.text.trim();
    if (question.isEmpty || sending || loading) return;
    setState(() {
      sending = true;
      input.clear();
      messages = [
        ...messages,
        {'content': question, 'senderType': 'user'},
      ];
    });
    scrollEnd();
    try {
      final result = await repository.ask({
        ...scope,
        'conversationId': conversationId,
        'question': question,
        'mode': mode,
      });
      if (!mounted) return;
      await load(label(result['conversationId']));
      if (mounted && result['engine'] != engine) checkAssistant();
      if (mounted &&
          (mode == 'report' || result['suggestionCreated'] == true)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              mode == 'report'
                  ? 'Đã lưu báo cáo trong mục Báo cáo.'
                  : 'Xem kết quả trong mục Tiến độ của dự án.',
            ),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          messages = messages.take(messages.length - 1).toList();
          input.text = question;
        });
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errorLabel(error))));
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final modes = {
      'ask': 'Hỏi đáp',
      if (leader) ...{
        'plan': 'Chia nhỏ công việc',
        'assign': 'Đề xuất phân công',
        'report': 'Báo cáo tuần',
      },
    };
    final suggestions = switch (mode) {
      'plan' => ['Chia dự án thành các giai đoạn và nhiệm vụ cụ thể.'],
      'assign' => ['Đề xuất người phụ trách cho các nhiệm vụ còn mở.'],
      'report' => ['Tổng hợp báo cáo tiến độ tuần này.'],
      _ => [
        teamScope
            ? 'Nhóm mình đang làm tới đâu rồi?'
            : 'Dự án đang làm tới đâu rồi?',
        'Tuần này tôi cần làm gì?',
        'Dự án có nguy cơ trễ hạn không?',
        if (engine == 'qwen3' || engine == 'openai')
          'Gợi ý lời mở đầu thuyết trình.',
      ],
    };
    final tasks = {
      for (final task in rows(widget.project['tasks'])) label(task['id']): task,
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trợ lý AI'),
        actions: [
          PopupMenuButton<String>(
            enabled: !sending && !loading,
            tooltip: 'Danh sách hội thoại',
            icon: const Icon(Icons.history),
            onSelected: (value) => load(value.isEmpty ? null : value),
            itemBuilder: (context) => [
              const PopupMenuItem(value: '', child: Text('Hội thoại mới')),
              for (final conversation in conversations)
                PopupMenuItem(
                  value: label(conversation['id']),
                  child: Text(label(conversation['title'])),
                ),
            ],
          ),
          IconButton(
            tooltip: 'Hội thoại mới',
            onPressed: sending || loading ? null : () => load(),
            icon: const Icon(Icons.add_comment_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.auto_awesome_outlined),
              title: Text(label(widget.project['name'])),
              subtitle: Text(
                [
                  widget.project['leader'] == true
                      ? (teamScope ? 'Dữ liệu toàn nhóm' : 'Dữ liệu dự án')
                      : 'Dữ liệu nhiệm vụ được giao',
                  if (checking)
                    'Đang kiểm tra kết nối…'
                  else
                    switch (engine) {
                      'qwen3' => 'Qwen3 $size · Chạy trên máy tính',
                      'openai' => 'OpenAI · Gửi câu hỏi và dữ liệu theo quyền để phân tích.',
                      'local' =>
                        localDemo
                            ? 'Thống kê cơ bản · Qwen3 chưa sẵn sàng'
                            : 'Thống kê cơ bản',
                      _ => 'Chưa xác định được kết nối AI',
                    },
                ].join('\n'),
              ),
              trailing: IconButton(
                tooltip: 'Kiểm tra kết nối AI',
                icon: const Icon(Icons.refresh),
                onPressed: checking || sending ? null : checkAssistant,
              ),
            ),
            if (leader)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    for (final entry in modes.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(entry.value),
                          selected: entry.key == mode,
                          onSelected: sending
                              ? null
                              : (_) => setState(() => mode = entry.key),
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : loadError != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(loadError!),
                          TextButton(
                            onPressed: () => load(conversationId),
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    )
                  : ListView(
                      controller: scroll,
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (messages.isEmpty) ...[
                          const Section('Câu hỏi gợi ý'),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final suggestion in suggestions)
                                ActionChip(
                                  label: Text(suggestion),
                                  onPressed: () {
                                    input.text = suggestion;
                                    send();
                                  },
                                ),
                            ],
                          ),
                        ],
                        for (final message in messages)
                          Align(
                            alignment: message['senderType'] == 'user'
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 600),
                              margin: const EdgeInsets.only(bottom: 9),
                              padding: const EdgeInsets.all(13),
                              decoration: BoxDecoration(
                                color: message['senderType'] == 'user'
                                    ? theme.colorScheme.primaryContainer
                                    : theme.colorScheme.surface,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (message['engine'] != null)
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Text(
                                        aiEngineLabel(message['engine']),
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(
                                              color: theme.colorScheme.primary,
                                            ),
                                      ),
                                    ),
                                  SelectableText(label(message['content'])),
                                  if (strings(message['relatedTaskIds'])
                                      .any(tasks.containsKey))
                                    const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 5,
                                    children: [
                                      for (final id in strings(
                                        message['relatedTaskIds'],
                                      ).where(tasks.containsKey))
                                        ActionChip(
                                          label: Text(
                                            label(tasks[id]?['title']),
                                          ),
                                          onPressed: () => widget.openTask(id),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (sending)
                          ListTile(
                            leading: const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            title: Text(
                              engine == 'qwen3'
                                  ? 'Qwen3 đang trả lời…'
                                  : 'Đang xử lý…',
                            ),
                          ),
                      ],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      minLines: 1,
                      maxLines: 4,
                      decoration: const InputDecoration(
                        hintText: 'Nhập câu hỏi về dự án',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Gửi',
                    onPressed: loading || sending || loadError != null
                        ? null
                        : send,
                    icon: const Icon(Icons.arrow_upward),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SuggestionScreen extends StatefulWidget {
  const SuggestionScreen({
    super.key,
    required this.suggestion,
    required this.people,
    required this.call,
  });
  final Data suggestion;
  final Map<String, String> people;
  final WorkspaceCall call;
  @override
  State<SuggestionScreen> createState() => _SuggestionScreenState();
}

class _SuggestionScreenState extends State<SuggestionScreen> {
  late final tasks = rows(widget.suggestion['tasks']);
  bool saving = false;

  @override
  Widget build(BuildContext context) {
    final confirmed = widget.suggestion['status'] == 'confirmed';
    final assignmentOnly = widget.suggestion['suggestionType'] == 'assign';
    return Scaffold(
      appBar: AppBar(title: const Text('Duyệt đề xuất AI')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          SelectableText(label(widget.suggestion['content'])),
          const Section('Nhiệm vụ đề xuất'),
          for (var i = 0; i < tasks.length; i++)
            Card(
              child: ListTile(
                title: Text(label(tasks[i]['title'])),
                subtitle: Text(
                  '${widget.people[tasks[i]['assigneeId']] ?? 'Chưa phân công'} · ${dateLabel(tasks[i]['deadline'])}'
                  '${label(tasks[i]['phase']).isEmpty ? '' : '\n${tasks[i]['phase']}'}',
                ),
                onTap: confirmed || saving
                    ? null
                    : () async {
                        final fields = await taskEditor(
                          context,
                          tasks[i],
                          widget.people,
                          assignmentOnly: assignmentOnly,
                        );
                        if (mounted && fields != null) {
                          setState(() => tasks[i] = {...tasks[i], ...fields});
                        }
                      },
                trailing: confirmed || saving
                    ? null
                    : IconButton(
                        tooltip: 'Bỏ khỏi đề xuất',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => tasks.removeAt(i)),
                      ),
              ),
            ),
          const SizedBox(height: 18),
          if (confirmed)
            const Text('Đã xác nhận')
          else
            FilledButton(
              onPressed: tasks.isEmpty || saving
                  ? null
                  : () async {
                      setState(() => saving = true);
                      await perform(context, () async {
                        await widget.call('confirm', {
                          'suggestionId': widget.suggestion['id'],
                          'tasks': tasks,
                        });
                        if (context.mounted) Navigator.of(context).pop();
                      });
                      if (mounted) setState(() => saving = false);
                    },
              child: Text(saving ? 'Đang lưu…' : 'Xác nhận và lưu'),
            ),
        ],
      ),
    );
  }
}
