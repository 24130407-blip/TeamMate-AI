import 'dart:convert';
import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/workspace.dart';
import '../../core/widgets.dart';
import '../../core/live.dart';
import '../../design/theme.dart';
import '../reports/task_report.dart';
import '../files/attachments.dart';
import '../ai_assistant/assistant_screen.dart';

String preview(Data m) => m['kind'] == 'task_report'
    ? 'Báo cáo · ${m['taskTitle']}'
    : m['kind'] == 'completion'
    ? 'Đã hoàn thành · ${m['taskTitle']}'
    : m['kind'] == 'review'
    ? 'Chờ kiểm tra · ${m['taskTitle']}'
    : label(m['fileName'] ?? m['text'], 'Bắt đầu trò chuyện');
const emojis = ['👍', '❤️', '🎉', '😂', '😮', '🙏'];

class GroupChatScreen extends StatefulWidget {
  const GroupChatScreen({
    super.key,
    required this.teamId,
    required this.name,
    this.messageId,
  });
  final String? messageId;
  final String teamId, name;
  @override
  State<GroupChatScreen> createState() => _GroupChatScreenState();
}

class _GroupChatScreenState extends State<GroupChatScreen>
    with WidgetsBindingObserver {
  Timer? heartbeat, typingPause;
  bool inFront = true, typing = false, polling = false, flushing = false;
  List<Data> attendance = [], outbox = [];
  String get queueKey => 'queued-$myId-${widget.teamId}';
  String personName(Object? id) => label(
    people.where((p) => p['id'] == id).firstOrNull?['fullName'],
    'Thành viên',
  );
  bool get visible =>
      mounted && inFront && ModalRoute.of(context)?.isCurrent == true;
  String get roomStatus {
    final writers = attendance
        .where((p) => p['typing'] == true)
        .map((p) => personName(p['id']))
        .toList();
    if (writers.isNotEmpty) {
      return '${writers.take(2).join(', ')} đang nhập…';
    }
    final count = attendance.where((p) => p['online'] == true).length;
    return '${people.length} thành viên${count > 0 ? ' · ${count + 1} trong phòng' : ''}';
  }

  String readReceipt(Data m) {
    if (m['privateUid'] != null ||
        m['projectId'] != null ||
        m['deletedAt'] != null) {
      return '✓ Đã gửi';
    }
    final names = attendance
        .where((p) => (p['readAt'] ?? 0) >= m['createdAt'])
        .map((p) => personName(p['id']))
        .toList();
    return names.isEmpty ? '✓ Đã gửi' : '✓✓ Đã xem · ${names.join(', ')}';
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    inFront = state == AppLifecycleState.resumed;
    if (!inFront) {
      typing = false;
    }
    pulse();
  }

  void noteTyping(String text) {
    typingPause?.cancel();
    final changed =
        text.trim().isNotEmpty &&
        !text.trimLeft().toUpperCase().startsWith('@AI');
    if (typing != changed) {
      typing = changed;
      pulse();
    }
    if (changed) {
      typingPause = Timer(const Duration(seconds: 4), () {
        typing = false;
        pulse();
      });
    }
  }

  Future<void> pulse() async {
    if (!mounted || myId == null || polling) {
      return;
    }
    polling = true;
    try {
      final page = await call('presence', {
        'typing': typing,
        'leave': !visible,
      });
      if (mounted) {
        final fresh = rows(page['people']);
        if (jsonEncode(fresh) != jsonEncode(attendance)) {
          setState(() => attendance = fresh);
        }
        if (visible && !loading) {
          if (issue != null) {
            await load();
          }
          if (mounted && issue == null) {
            await flushOutbox();
          }
        }
      }
    } catch (_) {
      if (mounted && attendance.isNotEmpty) {
        setState(() => attendance = []);
      }
    } finally {
      polling = false;
    }
  }

  Future<void> saveQueue() async {
    if (myId == null) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(queueKey, jsonEncode(outbox));
  }

  Future<void> flushOutbox() async {
    if (flushing || sending || outbox.isEmpty || !visible || myId == null) {
      return;
    }
    flushing = true;
    var delivered = false;
    try {
      while (mounted &&
          visible &&
          outbox.isNotEmpty &&
          context.read<Session>().user?.uid == myId) {
        final first = outbox.first;
        if (first['blocked'] == true) {
          break;
        }
        final packet = Map<String, dynamic>.of(first)..remove('blocked');
        await call('sendGroupMessage', packet);
        if (!mounted) {
          return;
        }
        setState(() => outbox.removeAt(0));
        await saveQueue();
        delivered = true;
      }
    } catch (e) {
      if (mounted &&
          outbox.isNotEmpty &&
          e is FirebaseFunctionsException &&
          !transient(e)) {
        setState(() => outbox.first['blocked'] = true);
        await saveQueue();
      }
    } finally {
      flushing = false;
      if (mounted) {
        setState(() {});
      }
    }
    if (delivered && mounted) {
      await load();
    }
  }

  bool transient(Object e) =>
      e is FirebaseFunctionsException &&
      ['deadline-exceeded', 'unavailable', 'cancelled'].contains(e.code);
  Future<void> enqueue(Data packet) async {
    if (outbox.length >= 50) {
      throw const FormatException(
        'Hàng đợi đã có 50 tin. Hãy thử lại khi có mạng.',
      );
    }
    if (!outbox.any((m) => m['clientId'] == packet['clientId'])) {
      outbox.add(packet);
    }
    await saveQueue();
  }

  final input = TextEditingController(), search = TextEditingController();
  final scroll = ScrollController();
  late final repository = context.read<WorkspaceRepository>();
  late final myId = context.read<Session>().user?.uid;
  String get draftKey => 'draft-$myId-${widget.teamId}';
  String get root => '/home/team/${widget.teamId}';
  List<Data> messages = [], people = [], pinned = [];
  Data? reply, focus;
  bool showTarget = false;
  String name = '', avatar = '', query = '';
  String? before, issue, failure, clientId;
  int readAt = 0;
  bool leader = false,
      loading = true,
      fetching = false,
      queued = false,
      sending = false,
      floating = false,
      searching = false,
      pins = false;
  Timer? draftTimer;
  @override
  void initState() {
    super.initState();
    name = widget.name;
    showTarget = widget.messageId != null;
    scroll.addListener(() {
      final show = scroll.offset > 250;
      if (floating != show) setState(() => floating = show);
    });
    load();
    if (myId != null) {
      WidgetsBinding.instance.addObserver(this);
      restoreDraft();
      heartbeat = Timer.periodic(const Duration(seconds: 5), (_) {
        if (inFront) {
          pulse();
        }
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        pulse();
      });
    }
  }

  Future<void> restoreDraft() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    try {
      outbox = rows(jsonDecode(prefs.getString(queueKey) ?? '[]'));
    } on FormatException {
      outbox = [];
    }
    if (input.text.isEmpty) input.text = prefs.getString(draftKey) ?? '';
    if (outbox.isNotEmpty) {
      setState(() {});
    }
    input.addListener(() {
      draftTimer?.cancel();
      final text = input.text;
      draftTimer = Timer(
        const Duration(milliseconds: 300),
        () => prefs.setString(draftKey, text),
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    typingPause?.cancel();
    heartbeat?.cancel();
    if (myId != null) {
      unawaited(
        call('presence', {
          'leave': true,
        }).catchError((_) => <String, dynamic>{}),
      );
    }
    draftTimer?.cancel();
    if (myId != null) {
      final key = draftKey;
      final text = input.text;
      unawaited(
        SharedPreferences.getInstance().then((p) => p.setString(key, text)),
      );
    }
    input.dispose();
    search.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<Data> call(String action, [Data fields = const {}]) =>
      repository.call(action, {...fields, 'teamId': widget.teamId});
  void togglePins() {
    setState(() {
      pins = !pins;
      showTarget = false;
      focus = null;
    });
    if (pins) load();
  }

  Future<void> load({bool older = false}) async {
    if (fetching) {
      queued = true;
      return;
    }
    if (older && before == null) return;
    fetching = true;
    try {
      final page = await call('groupMessages', {
        if (older) 'before': before,
        if (pins) 'pinned': true,
      });
      if (!mounted) return;
      final incoming = rows(page['messages']);
      Data? target;
      if (showTarget) {
        target = incoming.where((m) => m['id'] == widget.messageId).firstOrNull;
        if (target == null) {
          final item = await call('chatItem', {'messageId': widget.messageId});
          if (!mounted) return;
          target = data(item['message']);
        }
      }
      final prior = messages.firstOrNull?['id'];
      final wasNear = !scroll.hasClients || scroll.offset < 100;
      final prevLeader = leader;
      setState(() {
        pinned = rows(page['pinned']);
        focus = showTarget ? target : null;
        people = rows(page['people']);
        leader = page['leader'] == true;
        name = label(page['name'], name);
        avatar = label(page['avatarUrl']);
        if (loading) readAt = page['readAt'] ?? 0;
        if (older) {
          messages = [...messages, ...incoming];
          before = page['nextBefore'];
        } else {
          final firstOverlap = messages.indexWhere(
            (m) => m['id'] == incoming.lastOrNull?['id'],
          );
          final keepTail =
              firstOverlap >= 0 &&
              prevLeader == leader &&
              page['nextBefore'] != null;
          messages = [
            ...incoming,
            if (keepTail)
              ...messages
                  .skip(firstOverlap + 1)
                  .where((m) => leader || m['projectId'] == null),
          ];
          if (!keepTail) before = page['nextBefore'];
        }
        loading = false;
        issue = null;
      });
      if (!older && incoming.isNotEmpty && prior != incoming.first['id']) {
        if (wasNear) bottom();
        if (!showTarget &&
            myId != null &&
            ModalRoute.of(context)?.isCurrent == true) {
          await call('preferences', {
            'markRead': true,
            'until': incoming.first['createdAt'],
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          if (e is FirebaseFunctionsException &&
              ['permission-denied', 'unauthenticated'].contains(e.code)) {
            messages = [];
            pinned = [];
            focus = null;
            showTarget = false;
            people = [];
            leader = false;
            reply = null;
            before = null;
          }
          issue = errorLabel(e);
          loading = false;
        });
      }
    } finally {
      fetching = false;
      if (mounted && queued) {
        queued = false;
        unawaited(load());
      }
    }
  }

  void bottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && scroll.hasClients) scroll.jumpTo(0);
  });
  void insert(String text) {
    clientId = null;
    final selection = input.selection;
    final start = selection.isValid ? selection.start : input.text.length;
    input.value = TextEditingValue(
      text: input.text.replaceRange(
        start,
        selection.isValid ? selection.end : start,
        text,
      ),
      selection: TextSelection.collapsed(offset: start + text.length),
    );
  }

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty || sending) return;
    if (text.toUpperCase().startsWith('@AI')) {
      final question = text.substring(3).trim();
      if (question.isEmpty) {
        insert('Nhóm mình làm tới đâu rồi?');
        return;
      }
      await ask(question);
      return;
    }
    setState(() {
      sending = true;
      failure = null;
      clientId ??= requestId();
    });
    try {
      final packet = <String, dynamic>{
        'text': text,
        'clientId': clientId,
        if (reply != null) 'replyTo': reply!['id'],
        'mentions': people
            .where((p) => text.contains('@${p['fullName']}'))
            .map((p) => p['id'])
            .toList(),
      };
      if (myId != null && outbox.isNotEmpty) {
        await enqueue(packet);
      } else {
        try {
          await call('sendGroupMessage', packet);
        } catch (e) {
          if (myId == null || !transient(e)) {
            rethrow;
          }
          await enqueue(packet);
        }
      }
      if (!mounted) return;
      noteTyping('');
      if (input.text.trim() == text) input.clear();
      setState(() {
        clientId = null;
        showTarget = false;
        pins = false;
        focus = null;
        reply = null;
      });
      await load();
      bottom();
    } catch (e) {
      if (mounted) setState(() => failure = errorLabel(e));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> ask(String question, {bool summary = false}) async {
    final usesChat =
        summary ||
        RegExp(
          'tóm tắt|tom tat|trò chuyện|tin nhắn|đoạn chat',
          caseSensitive: false,
        ).hasMatch(question);
    final now = DateTime.now();
    DateTime? since, until;
    if (usesChat) {
      final range = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
            children: [
              Text(
                'Tóm tắt trò chuyện',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              const Text(
                'Trợ lý đọc tối đa 60 mục gần nhất trong khoảng chọn, bỏ qua nội dung tệp. Qwen3 xử lý trên máy tính. Nếu máy chủ dùng OpenAI, dữ liệu được gửi đến OpenAI. Chỉ bạn thấy kết quả.',
              ),
              for (final key in [
                'Hôm nay',
                '24 giờ qua',
                '7 ngày qua',
                'Từ tin chưa đọc',
                'Chọn khoảng ngày',
              ])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(key),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(ctx, key),
                ),
            ],
          ),
        ),
      );
      if (range == null || !mounted) return;
      since = switch (range) {
        'Hôm nay' => DateUtils.dateOnly(now),
        '24 giờ qua' => now.subtract(const Duration(hours: 24)),
        '7 ngày qua' => now.subtract(const Duration(days: 7)),
        'Từ tin chưa đọc' => DateTime.fromMillisecondsSinceEpoch(readAt + 1),
        _ => null,
      };
      if (since == null) {
        final dates = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2000),
          lastDate: now,
        );
        if (dates == null || !mounted) return;
        since = dates.start;
        until = dates.end
            .add(const Duration(days: 1))
            .subtract(const Duration(milliseconds: 1));
      }
    } else if (!await confirmAction(
      context,
      'Hỏi riêng trong phòng chat?',
      'Trợ lý dùng câu hỏi và dữ liệu bạn được phép xem. Qwen3 xử lý trên máy tính. Nếu máy chủ dùng OpenAI, dữ liệu được gửi đến OpenAI. Chỉ bạn thấy câu trả lời.',
      'Hỏi trợ lý',
    )) {
      return;
    }
    if (!mounted || sending) return;
    setState(() => sending = true);
    try {
      String? weeklyProject;
      if (leader &&
          !usesChat &&
          RegExp(
            r'báo cáo (?:tiến độ )?tuần|bao cao (?:tien do )?tuan',
            caseSensitive: false,
          ).hasMatch(question)) {
        final team = await call('team');
        if (!mounted) return;
        final projects = rows(team['projects']);
        if (projects.isEmpty) {
          throw const FormatException('Cần có dự án để lưu báo cáo tuần.');
        }
        final selection = await fieldsDialog(
          context,
          'Lưu báo cáo riêng cho dự án',
          [
            FieldSpec(
              'projectId',
              'Dự án',
              choices: {
                for (final p in projects) label(p['id']): label(p['name']),
              },
              value: projects.first['id'],
              required: true,
            ),
          ],
        );
        if (selection == null || !mounted) return;
        weeklyProject = selection['projectId'];
      }
      final answer = await repository.ask({
        'teamId': widget.teamId,
        if (weeklyProject != null) ...{
          'projectId': weeklyProject,
          'mode': 'report',
        },
        'question': question,
        'inRoom': !summary,
        if (usesChat) ...{
          'source': 'group_chat',
          'consent': true,
          'since': since?.millisecondsSinceEpoch,
          'until': until?.millisecondsSinceEpoch,
        },
      });
      if (!mounted) return;
      if (weeklyProject != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Đã lưu trong mục Báo cáo của dự án. Bạn có thể xuất PDF hoặc chia sẻ tại đó.',
            ),
          ),
        );
      }
      if (summary) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Tóm tắt riêng cho bạn'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    aiEngineLabel(answer['engine']),
                    style: Theme.of(ctx).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(answer['content']),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Đóng'),
              ),
            ],
          ),
        );
      } else {
        input.clear();
        showTarget = false;
        pins = false;
        focus = null;
        await load();
        bottom();
      }
    } catch (e) {
      if (mounted) {
        if (summary) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(errorLabel(e))));
        } else {
          setState(() => failure = errorLabel(e));
        }
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> attach(bool image) => perform(context, () async {
    final file = await pickAttachment(context, {
      'teamId': widget.teamId,
    }, image: image);
    if (file != null && mounted) {
      showTarget = false;
      focus = null;
      await load();
      bottom();
    }
  });
  Future<void> modify(Data m, String op, [Data fields = const {}]) =>
      perform(context, () async {
        await call('messageAction', {
          'messageId': m['id'],
          'operation': op,
          ...fields,
        });
        if (mounted) await load();
      });
  Future<void> propose(Data m) async {
    final team = await call('team');
    if (!mounted) return;
    final projects = rows(team['projects']);
    if (projects.isEmpty) throw const FormatException('Hãy tạo dự án trước.');
    final selection = await fieldsDialog(context, 'Đề xuất từ tin nhắn', [
      FieldSpec(
        'projectId',
        'Chọn dự án',
        choices: {for (final p in projects) label(p['id']): label(p['name'])},
        required: true,
        value: projects.first['id'],
      ),
      FieldSpec(
        'question',
        'Nội dung gửi cho trợ lý AI',
        lines: 4,
        value: m['text'],
        required: true,
      ),
    ]);
    if (selection == null || !mounted) return;
    final answer = await repository.ask({
      ...selection,
      'teamId': widget.teamId,
      'mode': 'plan',
    });
    if (!mounted) return;
    if (answer['suggestionId'] == null) {
      throw FormatException(label(answer['content']));
    }
    final project = await call('project', {
      'projectId': selection['projectId'],
    });
    if (!mounted) return;
    final suggestion = rows(project['suggestions'])
        .firstWhere((s) => s['id'] == answer['suggestionId']);
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SuggestionScreen(
          suggestion: suggestion,
          people: {
            for (final p in rows(project['people']))
              label(p['id']): p['fullName'],
          },
          call: (action, [fields = const {}]) =>
              call(action, {...fields, 'projectId': selection['projectId']}),
        ),
      ),
    );
  }

  Future<void> actions(Data m) async {
    if (m['deletedAt'] != null) return;
    final mine = m['authorId'] == myId;
    final text = m['kind'] == 'text';
    final result = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          children: [
            if (m['privateUid'] == null)
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (final emoji in emojis)
                    IconButton(
                      onPressed: () => Navigator.pop(ctx, emoji),
                      icon: Text(emoji, style: const TextStyle(fontSize: 24)),
                    ),
                ],
              ),
            for (final entry in <String, String>{
              if (m['projectId'] == null && m['privateUid'] == null)
                'reply': 'Trả lời',
              'copy': 'Sao chép',
              if (leader && m['privateUid'] == null)
                'pin': m['pinned'] == true ? 'Bỏ ghim' : 'Ghim tin nhắn',
              if (leader && text) 'propose': 'Đề xuất nhiệm vụ từ tin nhắn',
              if (mine && text) 'edit': 'Chỉnh sửa',
              if (mine && ['text', 'image', 'file'].contains(m['kind']))
                'delete': 'Thu hồi',
            }.entries)
              ListTile(
                title: Text(entry.value),
                onTap: () => Navigator.pop(ctx, entry.key),
              ),
          ],
        ),
      ),
    );
    if (!mounted || result == null) return;
    switch (result) {
      case 'copy':
        await Clipboard.setData(ClipboardData(text: preview(m)));
      case 'reply':
        setState(() => reply = m);
      case 'propose':
        await perform(context, () => propose(m));
      case 'edit':
        final fields = await fieldsDialog(context, 'Sửa tin nhắn', [
          FieldSpec(
            'text',
            'Nội dung',
            value: m['text'],
            lines: 3,
            required: true,
          ),
        ]);
        if (fields != null && mounted) await modify(m, 'edit', fields);
      case 'delete':
        if (await confirmAction(
              context,
              'Thu hồi tin nhắn?',
              'Nội dung sẽ bị ẩn với mọi thành viên.',
              'Thu hồi',
            ) &&
            mounted) {
          await modify(m, 'delete');
        }
      case 'pin':
        await modify(m, 'pin');
      default:
        await modify(m, 'react', {'emoji': result});
    }
  }

  Widget bubble(Data m) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mine = m['authorId'] == myId && myId != null;
    final kind = m['kind'];
    final time = TimeOfDay.fromDateTime(
      DateTime.fromMillisecondsSinceEpoch(m['createdAt']),
    ).format(context);
    final author = label(m['author'], 'Thành viên');
    if (kind == 'system') {
      return Center(
        child: Text(
          preview(m),
          style: theme.textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
      );
    }
    if (kind == 'task_report') {
      return ReportCard(widget.teamId, m, leader, load, key: ValueKey(m['id']));
    }
    if (kind == 'completion' || kind == 'review') {
      final done = kind == 'completion';
      return Card(
        child: InkWell(
          onTap: () async {
            await context.push(
              '$root/project/${m['projectId']}?task=${m['taskId']}',
            );
            if (mounted) await load();
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      done
                          ? Icons.check_circle_rounded
                          : Icons.pending_actions_rounded,
                      color: done ? success : warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        done ? 'Đã hoàn thành' : 'Chờ kiểm tra',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Text(time, style: theme.textTheme.labelSmall),
                  ],
                ),
                const SizedBox(height: 6),
                Text(m['taskTitle'], style: theme.textTheme.titleMedium),
                if (m['assignee'] != null) Text('Phụ trách · ${m['assignee']}'),
                Text(done ? 'Đã duyệt · $author' : 'Gửi duyệt · $author'),
                const Divider(),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label(m['projectName']),
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }
    final ai = kind == 'ai';
    final file = kind == 'file' || kind == 'image';
    final replied = messages.where((x) => x['id'] == m['replyTo']).firstOrNull;
    final user = people.where((p) => p['id'] == m['authorId']).firstOrNull;
    final reactions = data(m['reactions']).values;
    final org = mine && !file ? Colors.white : colors.onSurface;
    return GestureDetector(
      onLongPress: () => actions(m),
      child: Row(
        mainAxisAlignment: mine
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mine) ...[
            if (ai)
              const CircleAvatar(
                backgroundColor: primary,
                child: Icon(Icons.auto_awesome, color: Colors.white),
              )
            else
              Avatar(author, label(user?['avatarUrl'])),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .76,
              ),
              child: Column(
                crossAxisAlignment: mine
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Text(
                    '${mine ? 'Bạn' : author}  ·  $time${m['editedAt'] != null ? '  ·  Đã sửa' : ''}${m['pinned'] == true ? '  📌' : ''}',
                    style: theme.textTheme.labelSmall,
                  ),
                  const SizedBox(height: 4),
                  Material(
                    color: mine && !file
                        ? primary
                        : ai
                        ? colors.primaryContainer
                        : colors.surface,
                    borderRadius: BorderRadius.circular(17),
                    child: InkWell(
                      onLongPress: () => actions(m),
                      onTap: () => actions(m),
                      borderRadius: BorderRadius.circular(17),
                      child: Padding(
                        padding: EdgeInsets.all(file ? 4 : 13),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (m['replyTo'] != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Text(
                                  '↳ ${replied == null ? 'Tin nhắn trước' : preview(replied)}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: org.withValues(alpha: .85),
                                    fontSize: 12,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ),
                            if (ai) ...[
                              Text(
                                '${aiEngineLabel(m['engine'])} · Chỉ bạn thấy',
                                style: theme.textTheme.labelMedium,
                              ),
                              Text(
                                m['question'],
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 8),
                            ],
                            if (file) ...[
                              FileTile(widget.teamId, m),
                              if (label(m['caption']).isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Text(m['caption']),
                                ),
                            ] else
                              Text(
                                label(m['text']),
                                style: TextStyle(
                                  color: org,
                                  fontSize: 15,
                                  height: 1.42,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (reactions.isNotEmpty)
                    Wrap(
                      children: [
                        for (final emoji in reactions.toSet())
                          ActionChip(
                            onPressed: () =>
                                modify(m, 'react', {'emoji': emoji}),
                            label: Text(
                              '$emoji ${reactions.where((r) => r == emoji).length}',
                            ),
                          ),
                      ],
                    ),
                  if (mine)
                    Text(readReceipt(m), style: theme.textTheme.labelSmall),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> tools() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (final e in emojis)
                  IconButton(
                    onPressed: () => Navigator.pop(ctx, e),
                    icon: Text(e, style: const TextStyle(fontSize: 25)),
                  ),
              ],
            ),
            ListTile(
              leading: const Icon(Icons.auto_awesome, color: primary),
              title: const Text('Hỏi @AI'),
              onTap: () => Navigator.pop(ctx, '@AI '),
            ),
            for (final p in people)
              ListTile(
                leading: Avatar(label(p['fullName']), label(p['avatarUrl'])),
                title: Text('@${p['fullName']}'),
                onTap: () => Navigator.pop(ctx, '@${p['fullName']} '),
              ),
          ],
        ),
      ),
    );
    if (mounted && choice != null) {
      if (choice == '@AI ') {
        input.text = '@AI ${input.text}';
      } else {
        insert(choice);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = showTarget && focus != null
        ? [focus!]
        : (pins ? pinned : messages)
              .where(
                (m) =>
                    (!pins || m['pinned'] == true) &&
                    [
                      preview(m),
                      m['author'],
                      m['result'],
                      m['caption'],
                    ].join(' ').toLowerCase().contains(query),
              )
              .toList();
    return Live(
      paths: myId == null ? [] : ['teams/${widget.teamId}'],
      refresh: load,
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: InkWell(
            onTap: () => context.push(root),
            child: Row(
              children: [
                if (MediaQuery.sizeOf(context).width > 360) ...[
                  Avatar(name, avatar),
                  const SizedBox(width: 9),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? 'Trò chuyện nhóm' : name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        roomStatus,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Tìm tin nhắn',
              icon: const Icon(Icons.search),
              onPressed: () => setState(() {
                searching = !searching;
                search.clear();
                query = '';
              }),
            ),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'info') context.push(root);
                if (v == 'pins') togglePins();
                if (v == 'docs') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Documents({'teamId': widget.teamId}),
                    ),
                  );
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'info',
                  child: Text('Thông tin nhóm'),
                ),
                const PopupMenuItem(
                  value: 'docs',
                  child: Text('Tài liệu nhóm'),
                ),
                PopupMenuItem(
                  value: 'pins',
                  child: Text(pins ? 'Tất cả tin nhắn' : 'Tin đã ghim'),
                ),
              ],
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              if (searching)
                TextField(
                  autofocus: true,
                  controller: search,
                  decoration: const InputDecoration(
                    hintText: 'Tìm trong tin đã tải',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (v) =>
                      setState(() => query = v.trim().toLowerCase()),
                ),
              if (MediaQuery.viewInsetsOf(context).bottom == 0)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      TextButton.icon(
                        onPressed: sending
                            ? null
                            : () => ask(
                                'Tóm tắt các trao đổi, quyết định và việc cần làm.',
                                summary: true,
                              ),
                        icon: const Icon(Icons.auto_awesome, size: 18),
                        label: const Text('Tóm tắt'),
                      ),
                      TextButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) =>
                                Documents({'teamId': widget.teamId}),
                          ),
                        ),
                        icon: const Icon(Icons.folder_outlined, size: 18),
                        label: const Text('Tài liệu'),
                      ),
                      TextButton.icon(
                        onPressed: togglePins,
                        icon: const Icon(Icons.push_pin_outlined, size: 18),
                        label: Text(pins ? 'Bỏ lọc' : 'Đã ghim'),
                      ),
                    ],
                  ),
                ),
              if (showTarget)
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      showTarget = false;
                      focus = null;
                      messages = [];
                      before = null;
                    });
                    load();
                  },
                  icon: const Icon(Icons.forum_outlined),
                  label: const Text('Xem toàn bộ cuộc trò chuyện'),
                ),
              if (issue != null)
                ListTile(
                  title: Text(issue!),
                  trailing: TextButton(
                    onPressed: load,
                    child: const Text('Thử lại'),
                  ),
                ),
              Expanded(
                child: loading
                    ? const Skeleton()
                    : Stack(
                        children: [
                          if (visible.isEmpty && (before == null || pins))
                            Center(
                              child: Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  query.isNotEmpty || pins
                                      ? 'Không có tin nhắn phù hợp.'
                                      : 'Bắt đầu trò chuyện bằng tin nhắn, hình ảnh hoặc tệp tối đa 20 MB.',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ListView.builder(
                            controller: scroll,
                            reverse: true,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            itemCount:
                                visible.length +
                                (before == null || showTarget || pins ? 0 : 1),
                            itemBuilder: (_, i) {
                              if (i == visible.length) {
                                return TextButton(
                                  onPressed: () => load(older: true),
                                  child: const Text('Xem tin nhắn cũ hơn'),
                                );
                              }
                              final m = visible[i];
                              return Padding(
                                key: ValueKey(m['id']),
                                padding: const EdgeInsets.only(bottom: 14),
                                child: Column(
                                  children: [
                                    if (i == visible.length - 1 ||
                                        dateLabel(
                                              visible[i + 1]['createdAt'],
                                            ) !=
                                            dateLabel(m['createdAt']))
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 12,
                                        ),
                                        child: Text(
                                          dateLabel(m['createdAt']),
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelMedium,
                                        ),
                                      ),
                                    bubble(m),
                                  ],
                                ),
                              );
                            },
                          ),
                          if (floating)
                            Positioned(
                              bottom: 12,
                              right: 12,
                              child: FloatingActionButton.small(
                                heroTag: null,
                                onPressed: () => scroll.animateTo(
                                  0,
                                  duration: const Duration(milliseconds: 250),
                                  curve: Curves.easeOut,
                                ),
                                child: const Icon(Icons.arrow_downward),
                              ),
                            ),
                        ],
                      ),
              ),
              if (reply != null)
                ListTile(
                  dense: true,
                  title: Text(
                    '↳ ${preview(reply!)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => reply = null),
                  ),
                ),
              if (outbox.isNotEmpty)
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.cloud_upload_outlined),
                  title: Text(
                    outbox.first['blocked'] == true
                        ? 'Tin bị từ chối'
                        : '${outbox.length} tin chờ kết nối',
                  ),
                  subtitle: Text(
                    label(outbox.first['text']),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Thử gửi lại',
                        icon: const Icon(Icons.refresh),
                        onPressed: flushing
                            ? null
                            : () async {
                                outbox.first.remove('blocked');
                                await flushOutbox();
                              },
                      ),
                      IconButton(
                        tooltip: 'Hủy tin đang chờ',
                        icon: const Icon(Icons.close),
                        onPressed: flushing
                            ? null
                            : () async {
                                if (!flushing && outbox.isNotEmpty) {
                                  setState(() => outbox.removeAt(0));
                                  await saveQueue();
                                }
                              },
                      ),
                    ],
                  ),
                ),
              if (failure != null)
                ListTile(
                  title: Text(failure!),
                  trailing: TextButton(
                    onPressed: send,
                    child: const Text('Gửi lại'),
                  ),
                ),
              if (sending)
                const LinearProgressIndicator(semanticsLabel: 'Đang gửi'),
              Material(
                color: Theme.of(context).colorScheme.surface,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      if (MediaQuery.viewInsetsOf(context).bottom == 0)
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Đính kèm tệp',
                              onPressed: sending ? null : () => attach(false),
                              icon: const Icon(Icons.attach_file),
                            ),
                            IconButton(
                              tooltip: 'Gửi ảnh',
                              onPressed: sending ? null : () => attach(true),
                              icon: const Icon(Icons.image_outlined),
                            ),
                            IconButton(
                              tooltip: 'Cảm xúc và nhắc tên',
                              onPressed: tools,
                              icon: const Icon(Icons.emoji_emotions_outlined),
                            ),
                            IconButton(
                              tooltip: 'Tin nhắn thoại',
                              icon: const Icon(Icons.mic_none_rounded),
                              onPressed: sending
                                  ? null
                                  : () => perform(context, () async {
                                      final file = await recordVoice(
                                        context,
                                        widget.teamId,
                                      );
                                      if (file != null && mounted) {
                                        await load();
                                        bottom();
                                      }
                                    }),
                            ),
                            TextButton.icon(
                              onPressed: () => input.text = '@AI ${input.text}',
                              icon: const Icon(Icons.auto_awesome, size: 18),
                              label: const Text('@AI'),
                            ),
                          ],
                        ),
                      Row(
                        children: [
                          if (MediaQuery.viewInsetsOf(context).bottom > 0)
                            IconButton(
                              onPressed: tools,
                              icon: const Icon(Icons.alternate_email),
                            ),
                          Expanded(
                            child: TextField(
                              controller: input,
                              enabled: !sending,
                              minLines: 1,
                              maxLines: 3,
                              maxLength: 3000,
                              onChanged: (v) {
                                noteTyping(v);
                                clientId = null;
                                if (failure != null) {
                                  setState(() => failure = null);
                                }
                                if (v.endsWith('@')) {
                                  input.text = v.substring(0, v.length - 1);
                                  tools();
                                }
                              },
                              decoration: const InputDecoration(
                                hintText: 'Nhập tin nhắn…',
                                counterText: '',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          ValueListenableBuilder<TextEditingValue>(
                            valueListenable: input,
                            builder: (_, v, _) => IconButton.filled(
                              tooltip: 'Gửi tin nhắn',
                              onPressed: sending || v.text.trim().isEmpty
                                  ? null
                                  : send,
                              icon: const Icon(Icons.send_rounded),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
