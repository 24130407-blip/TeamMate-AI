import '../projects/insights.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../design/theme.dart';
import '../../core/live.dart';
import '../notifications/notifications.dart';
import '../inbox/inbox.dart';
import '../teams/group_chat_screen.dart' show preview;
import '../reports/task_report.dart';
import '../ai_assistant/assistant_screen.dart';
import '../tasks/task_panel.dart';
import '../../core/widgets.dart';
import '../../core/reminders.dart';
import '../../core/workspace.dart';

class Dashboard extends StatefulWidget {
  const Dashboard({super.key});
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  int tab = 0;
  String? activeId;
  String? activeUser;
  SharedPreferences? preferences;
  Future<Data> loadHome(WorkspaceRepository repository, String? uid) async {
    if (uid != activeUser) {
      activeUser = uid;
      activeId = null;
      if (uid != null) {
        try {
          preferences = await SharedPreferences.getInstance();
          if (activeUser == uid) {
            activeId ??= preferences?.getString('lastTeam-$uid');
          }
        } catch (_) {
          // The dashboard can still load if device storage is unavailable.
        }
      }
    }
    return repository.call('home');
  }

  void rememberTeam(String id) {
    activeId = id;
    final uid = activeUser;
    if (uid != null) preferences?.setString('lastTeam-$uid', id);
  }

  String q = '', state = 'open';
  DateTime? date;
  bool calendar = false;
  final visited = <int>{0};
  void select(int index) => setState(() {
    visited.add(index);
    tab = index;
  });
  @override
  Widget build(BuildContext context) {
    final repository = context.read<WorkspaceRepository>();
    final session = context.read<Session>();
    final uid = session.user?.uid;
    return Loaded(
      watch: uid == null ? [] : ['users/$uid'],
      key: ValueKey(uid),
      fetch: () => loadHome(repository, uid),
      builder: (result, reload) {
        final teams = rows(result['teams']);
        final team =
            teams.where((t) => t['id'] == activeId).firstOrNull ??
            teams.firstOrNull;
        final teamId = team?['id'];
        final roster = rows(team?['roster']);
        final leader = team?['role'] == 'leader';
        final projects = rows(result['projects'])
            .where((p) => p['teamId'] == teamId)
            .toList();
        final tasks =
            rows(result['tasks']).where((t) => t['teamId'] == teamId).toList()
              ..sort((a, b) => (a['deadline'] as int).compareTo(b['deadline']));
        final own = tasks.where((t) => t['assigneeId'] == uid).toList();
        final profile = data(result['profile']);
        final fullName = label(
          profile['fullName'],
          session.user?.displayName ?? 'bạn',
        );
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final now = DateTime.now();
        final done = tasks.where((t) => t['status'] == 'done').length;
        final percent = tasks.isEmpty ? 0 : (100 * done / tasks.length).round();
        final pending = tasks.where((t) => t['status'] != 'done').toList();
        final due = pending
            .where((t) => t['deadline'] < now.millisecondsSinceEpoch)
            .toList();
        final today = pending
            .where(
              (t) => DateUtils.isSameDay(
                now,
                DateTime.fromMillisecondsSinceEpoch(t['deadline']),
              ),
            )
            .toList();
        final unread = alerts(result).where((a) => a['read'] != true).length;
        if (uid != null && tab == 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              final muted = teams
                  .where((t) => t['muted'] == true)
                  .map((t) => t['id'])
                  .toSet();
              showDeadlineReminder(
                uid,
                rows(result['tasks'])
                    .where(
                      (t) =>
                          t['assigneeId'] == uid &&
                          !muted.contains(t['teamId']),
                    )
                    .toList(),
              );
            }
          });
        }
        Future<void> route(String path) async {
          await context.push(path);
          if (mounted) reload();
        }

        Future<void> openTask(Data t) => route(
          '/home/team/${t['teamId']}/project/${t['projectId']}?task=${t['id']}',
        );
        Future<void> teamAction(bool join) async {
          final fields = await fieldsDialog(
            context,
            join ? 'Tham gia nhóm' : 'Tạo nhóm',
            join
                ? const [FieldSpec('code', 'Mã mời', required: true)]
                : const [
                    FieldSpec('name', 'Tên nhóm', required: true),
                    FieldSpec('description', 'Mô tả', lines: 3),
                    FieldSpec('avatarUrl', 'URL ảnh nhóm (HTTPS)'),
                  ],
          );
          if (fields == null || !context.mounted) return;
          await perform(context, () async {
            final response = await repository.call(
              join ? 'join' : 'createTeam',
              fields,
            );
            if (context.mounted) {
              rememberTeam(response['id']);
              final route = '/home/team/${response['id']}';
              await context.push(route);
              if (context.mounted) reload();
            }
          });
        }

        Future<void> chooseTeam() async {
          final value = await showModalBottomSheet<String>(
            context: context,
            showDragHandle: true,
            builder: (ctx) => SafeArea(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
                children: [
                  Text('Không gian nhóm', style: theme.textTheme.titleLarge),
                  for (final t in teams)
                    ListTile(
                      leading: Avatar(t['name'], label(t['avatarUrl'])),
                      title: Text(t['name']),
                      subtitle: Text('${t['memberCount']} thành viên'),
                      selected: t['id'] == teamId,
                      onTap: () => Navigator.pop(ctx, t['id']),
                      trailing: IconButton(
                        tooltip: 'Quản lý nhóm',
                        onPressed: () => Navigator.pop(ctx, 'open-${t['id']}'),
                        icon: const Icon(Icons.settings_outlined),
                      ),
                    ),
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.add),
                    title: const Text('Tạo nhóm'),
                    onTap: () => Navigator.pop(ctx, 'create'),
                  ),
                  ListTile(
                    leading: const Icon(Icons.login),
                    title: const Text('Nhập mã mời'),
                    onTap: () => Navigator.pop(ctx, 'join'),
                  ),
                ],
              ),
            ),
          );
          if (value == null || !context.mounted) return;
          if (value == 'create' || value == 'join') {
            await teamAction(value == 'join');
            return;
          }
          if (value.startsWith('open-')) {
            await route('/home/team/${value.substring(5)}');
            return;
          }
          setState(() {
            rememberTeam(value);
            q = '';
            date = null;
          });
        }

        Future<void> quick() async {
          final options = <String, IconData>{
            if (leader && projects.isNotEmpty) 'Tạo nhiệm vụ': Icons.add_task,
            if (own.any(
              (t) => t['status'] != 'done' && t['pendingReportId'] == null,
            ))
              'Gửi báo cáo': Icons.assignment_turned_in_outlined,
            if (leader) 'Tạo dự án': Icons.create_new_folder_outlined,
            'Tạo nhóm': Icons.group_add_outlined,
            'Tham gia nhóm': Icons.login,
          };
          final action = await showModalBottomSheet<String>(
            context: context,
            showDragHandle: true,
            builder: (ctx) => SafeArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                shrinkWrap: true,
                children: [
                  Text('Tạo nhanh', style: theme.textTheme.titleLarge),
                  for (final e in options.entries)
                    ListTile(
                      leading: Icon(e.value, color: colors.primary),
                      title: Text(e.key),
                      onTap: () => Navigator.pop(ctx, e.key),
                    ),
                ],
              ),
            ),
          );
          if (!context.mounted || action == null) return;
          if (action == 'Tạo nhóm' || action == 'Tham gia nhóm') {
            return teamAction(action == 'Tham gia nhóm');
          }
          if (action == 'Tạo dự án') {
            return route('/home/team/$teamId?create=1');
          }
          final report = action == 'Gửi báo cáo';
          final list = report
              ? own
                    .where(
                      (t) =>
                          t['status'] != 'done' && t['pendingReportId'] == null,
                    )
                    .toList()
              : projects;
          final entry = list.length == 1
              ? list.first
              : await showModalBottomSheet<Data>(
                  context: context,
                  showDragHandle: true,
                  builder: (ctx) => SafeArea(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final p in list)
                          ListTile(
                            title: Text(label(p[report ? 'title' : 'name'])),
                            onTap: () => Navigator.pop(ctx, p),
                          ),
                      ],
                    ),
                  ),
                );
          if (entry == null || !context.mounted) return;
          if (report) {
            if (await sendReport(context, entry, fullName)) reload();
            return;
          }
          final fields = await taskEditor(context, {}, {
            for (final p in roster)
              if (strings(entry['memberIds']).contains(p['id']))
                label(p['id']): p['fullName'],
          });
          if (!context.mounted || fields == null) return;
          await perform(context, () async {
            await repository.call('saveTask', {
              'teamId': teamId,
              'projectId': entry['id'],
              ...fields,
            });
            reload();
          });
        }

        Widget taskTile(Data t) {
          final late =
              t['status'] != 'done' &&
              t['deadline'] < now.millisecondsSinceEpoch;
          final color = stateColors[t['status']] ?? primary;
          final assignee = roster
              .where((p) => p['id'] == t['assigneeId'])
              .firstOrNull;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => openTask(t),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 12, 12),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: t['pendingReportId'] != null
                            ? 'Xem báo cáo'
                            : leader
                            ? 'Duyệt hoàn thành'
                            : 'Bắt đầu hoặc gửi báo cáo',
                        icon: Icon(
                          t['status'] == 'done'
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: color,
                        ),
                        onPressed: () async {
                          if (t['pendingReportId'] != null ||
                              t['status'] == 'done') {
                            await openTask(t);
                            return;
                          }
                          if (!leader && t['status'] != 'todo') {
                            if (await sendReport(context, t, fullName)) {
                              reload();
                            }
                            return;
                          }
                          if (leader &&
                              !await confirmAction(
                                context,
                                'Duyệt hoàn thành?',
                                t['title'],
                                'Hoàn thành',
                              )) {
                            return;
                          }
                          if (context.mounted) {
                            await perform(context, () async {
                              await repository.call('move', {
                                'teamId': teamId,
                                'projectId': t['projectId'],
                                'taskId': t['id'],
                                'status': leader ? 'done' : 'progress',
                              });
                              reload();
                            });
                          }
                        },
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t['title'],
                              style: theme.textTheme.titleMedium,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 7),
                            Wrap(
                              spacing: 7,
                              runSpacing: 5,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Tag(
                                  priorities[t['priority']] ?? '',
                                  priorityColors[t['priority']] ?? blue,
                                ),
                                Text(
                                  '${late ? 'Quá hạn · ' : ''}${dateLabel(t['deadline']).substring(0, 5)}',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: late
                                        ? colors.error
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                                if (tab == 1)
                                  Text(
                                    states[t['status']] ?? '',
                                    style: theme.textTheme.labelSmall,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      SizedBox.square(
                        dimension: 32,
                        child: Avatar(
                          label(assignee?['fullName'], '?'),
                          label(assignee?['avatarUrl']),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        Widget projectTile(Data p) {
          final value = p['summary']['percent'] as int;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(
              child: InkWell(
                onTap: () => route('/home/team/$teamId/project/${p['id']}'),
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colors.primary.withValues(alpha: .10),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.folder_rounded,
                              color: colors.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              p['name'],
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                      const SizedBox(height: 15),
                      Row(
                        children: [
                          Expanded(
                            child: LinearProgressIndicator(
                              value: value / 100,
                              minHeight: 7,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text('$value%', style: theme.textTheme.labelLarge),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (final person
                              in roster
                                  .where(
                                    (person) =>
                                        strings(p['memberIds'])
                                            .contains(person['id']),
                                  )
                                  .take(3))
                            Padding(
                              padding: const EdgeInsets.only(right: 3),
                              child: SizedBox.square(
                                dimension: 28,
                                child: Avatar(
                                  person['fullName'],
                                  label(person['avatarUrl']),
                                ),
                              ),
                            ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${projectStates[p['status']]} · ${dateLabel(p['deadline'])}',
                              textAlign: TextAlign.end,
                              style: theme.textTheme.labelMedium,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        Widget teamTile(Data t) => ListTile(
          leading: Avatar(t['name'], label(t['avatarUrl'])),
          title: Text(t['name']),
          subtitle: Text(t['role'] == 'leader' ? 'Trưởng nhóm' : 'Thành viên'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => route('/home/team/${t['id']}'),
        );
        Widget scrollPage(String key, List<Widget> items) => RefreshIndicator(
          onRefresh: () async => reload(),
          child: ListView(
            key: PageStorageKey('$key-$teamId'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(18, 10, 18, 100),
            children: items,
          ),
        );
        Widget welcome() => Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                const Icon(Icons.groups_rounded, size: 48, color: primary),
                const SizedBox(height: 12),
                Text(
                  'Bắt đầu cùng đồng đội',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Tạo nhóm hoặc nhập mã mời để cùng lên kế hoạch, trò chuyện và gửi báo cáo.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () => teamAction(false),
                      child: const Text('Tạo nhóm'),
                    ),
                    OutlinedButton(
                      onPressed: () => teamAction(true),
                      child: const Text('Nhập mã mời'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );

        final hour = now.hour;
        final greeting = hour < 12
            ? 'Chào buổi sáng'
            : hour < 18
            ? 'Chào buổi chiều'
            : 'Chào buổi tối';
        final focus = today.isNotEmpty ? today : pending;
        final matching = tasks
            .where(
              (t) =>
                  (q.isEmpty || label(t['title']).toLowerCase().contains(q)) &&
                  (state == 'all' ||
                      (state == 'open'
                          ? t['status'] != 'done'
                          : t['status'] == state)) &&
                  (!calendar ||
                      DateUtils.isSameDay(
                        date ?? now,
                        DateTime.fromMillisecondsSinceEpoch(t['deadline']),
                      )),
            )
            .toList();
        final home = scrollPage('home', [
          Row(
            children: [
              GestureDetector(
                onTap: () => select(4),
                child: Avatar(fullName, label(profile['avatarUrl'])),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(greeting, style: theme.textTheme.bodySmall),
                    Text(
                      fullName,
                      style: theme.textTheme.titleLarge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Thông báo',
                onPressed: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const NotificationCenter(),
                    ),
                  );
                  reload();
                },
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(Icons.notifications_none_rounded, size: 27),
                ),
              ),
              IconButton.filled(
                tooltip: 'Tạo nhanh',
                onPressed: quick,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (team == null)
            welcome()
          else ...[
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: chooseTeam,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Row(
                        children: [
                          Icon(
                            Icons.workspaces_outline,
                            color: colors.primary,
                            size: 21,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              team['name'],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          const Icon(Icons.keyboard_arrow_down_rounded),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Quản lý nhóm',
                  onPressed: () => route('/home/team/$teamId'),
                  icon: const Icon(Icons.tune_rounded),
                ),
              ],
            ),
            const SizedBox(height: 6),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: const LinearGradient(
                  colors: [Color(0xff4741c5), Color(0xff635bff)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(19),
                child: DefaultTextStyle(
                  style: const TextStyle(
                    fontFamily: 'BeVietnamPro',
                    color: Colors.white,
                    fontSize: 13,
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Tiến độ công việc',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${projects.length} dự án   ·   ${tasks.length} nhiệm vụ',
                                  style: const TextStyle(
                                    color: Color(0xffeeebff),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  leader ? 'Toàn nhóm' : 'Việc được giao',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xffe3e0ff),
                                  ),
                                ),
                                if (uid != null) const _ConnectionStatus(),
                              ],
                            ),
                          ),
                          SizedBox.square(
                            dimension: 82,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Positioned.fill(
                                  child: TweenAnimationBuilder<double>(
                                    tween: Tween(begin: 0, end: percent / 100),
                                    duration: const Duration(milliseconds: 550),
                                    builder: (_, v, _) =>
                                        CircularProgressIndicator(
                                          value: v,
                                          strokeWidth: 8,
                                          strokeCap: StrokeCap.round,
                                          color: const Color(0xff94f4dd),
                                          backgroundColor: Colors.white24,
                                        ),
                                  ),
                                ),
                                Text(
                                  '$percent%',
                                  style: const TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const Divider(color: Colors.white24, height: 32),
                      Row(
                        children: [
                          for (final e in {
                            'Đã xong': done,
                            'Đang làm': tasks
                                .where((t) => t['status'] == 'progress')
                                .length,
                            'Chờ duyệt': tasks
                                .where((t) => t['status'] == 'review')
                                .length,
                            'Quá hạn': due.length,
                          }.entries)
                            Expanded(
                              child: Column(
                                children: [
                                  Text(
                                    '${e.value}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 21,
                                      color: e.key == 'Quá hạn' && e.value > 0
                                          ? const Color(0xffffdca0)
                                          : Colors.white,
                                    ),
                                  ),
                                  Text(
                                    e.key,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 13),
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 4,
                ),
                leading: const Icon(Icons.auto_awesome_rounded, color: violet),
                title: Text(
                  due.isNotEmpty
                      ? '${due.length} việc cần ưu tiên'
                      : 'Gợi ý hôm nay',
                  style: theme.textTheme.titleMedium,
                ),
                subtitle: Text(
                  pending.isEmpty
                      ? 'Bạn đã xử lý hết việc đang mở.'
                      : label(pending.first['title']),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.arrow_forward_rounded, size: 21),
                onTap: () => select(2),
              ),
            ),
            Section(
              today.isNotEmpty ? 'Việc hôm nay' : 'Hạn gần nhất',
              action: TextButton(
                onPressed: () => select(1),
                child: const Text('Xem tất cả'),
              ),
            ),
            if (focus.isEmpty) const Empty('Chưa có nhiệm vụ đang mở.'),
            for (final t in focus.take(3)) taskTile(t),
            if (leader && tasks.isNotEmpty && roster.isNotEmpty)
              Contribution(tasks, {
                for (final p in roster) label(p['id']): label(p['fullName']),
              }),
            Section(
              'Dự án',
              action: leader
                  ? TextButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Tạo dự án'),
                      onPressed: () => route('/home/team/$teamId?create=1'),
                    )
                  : null,
            ),
            if (projects.isEmpty)
              const Empty(
                'Chưa có dự án. Hãy liên hệ trưởng nhóm để được thêm vào dự án.',
              ),
            for (final p in projects) ...[
              projectTile(p),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  icon: const Icon(Icons.view_timeline_outlined),
                  label: const Text('Gantt, rủi ro và Excel'),
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => Insights(teamId, p['id']),
                      ),
                    );
                    if (mounted) {
                      reload();
                    }
                  },
                ),
              ),
            ],
            const Section('Hoạt động gần đây'),
            if (team['last'] != null)
              ListTile(
                leading: const Icon(Icons.forum_outlined),
                title: Text(
                  preview(data(team['last'])),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => route('/home/team/$teamId/chat'),
              ),
            for (final a in rows(
              result['activity'],
            ).where((a) => a['teamId'] == teamId).take(6))
              ListTile(
                leading: const Icon(Icons.history),
                title: Text(
                  '${a['actor']} · ${a['newStatus'] == 'done' ? 'Hoàn thành' : activityLabels[a['activityType']] ?? 'Cập nhật'}',
                ),
                subtitle: Text(label(a['taskTitle'])),
                onTap: () => openTask({...a, 'id': a['taskId']}),
              ),
          ],
        ]);
        final work = scrollPage('work', [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Công việc',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Chuyển nhóm',
                onPressed: chooseTeam,
                icon: const Icon(Icons.groups_outlined),
              ),
              IconButton(
                tooltip: 'Lịch công việc',
                onPressed: () => setState(() => calendar = !calendar),
                icon: Icon(
                  calendar
                      ? Icons.view_list_outlined
                      : Icons.calendar_month_outlined,
                ),
              ),
              IconButton(
                tooltip: 'Tạo nhanh',
                onPressed: quick,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          if (team == null)
            welcome()
          else ...[
            if (projects.isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final p in projects)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ActionChip(
                          avatar: const Icon(Icons.view_kanban_outlined),
                          label: Text(p['name']),
                          onPressed: () =>
                              route('/home/team/$teamId/project/${p['id']}'),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 10),
            TextField(
              key: ValueKey(teamId),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Tìm nhiệm vụ',
              ),
              onChanged: (v) => setState(() => q = v.toLowerCase().trim()),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final option in {
                    'open': 'Đang mở',
                    'all': 'Tất cả',
                    ...states,
                  }.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        selected: state == option.key,
                        label: Text(option.value),
                        onSelected: (_) => setState(() => state = option.key),
                      ),
                    ),
                ],
              ),
            ),
            if (calendar)
              CalendarDatePicker(
                initialDate: date ?? now,
                firstDate: DateTime(2000),
                lastDate: DateTime(2100),
                onDateChanged: (v) => setState(() => date = v),
              ),
            Section('${matching.length} nhiệm vụ'),
            if (matching.isEmpty) const Empty('Không có việc phù hợp bộ lọc.'),
            for (final t in matching) taskTile(t),
          ],
        ]);
        final profilePage = scrollPage('me', [
          Section(
            'Cá nhân',
            action: IconButton(
              onPressed: chooseTeam,
              icon: const Icon(Icons.group_add_outlined),
            ),
          ),
          DropdownButtonFormField<ThemeMode>(
            initialValue: context.watch<Appearance>().mode,
            decoration: const InputDecoration(labelText: 'Giao diện'),
            items: [
              for (final m in {
                ThemeMode.system: 'Theo thiết bị',
                ThemeMode.light: 'Sáng',
                ThemeMode.dark: 'Tối',
              }.entries)
                DropdownMenuItem(value: m.key, child: Text(m.value)),
            ],
            onChanged: (v) {
              if (v != null) context.read<Appearance>().change(v);
            },
          ),
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: Avatar(fullName, label(profile['avatarUrl'])),
              title: Text(fullName),
              subtitle: Text(session.user?.email ?? ''),
            ),
          ),
          const Section('Vai trò theo nhóm'),
          for (final team in teams)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: teamTile(team),
            ),
          if (strings(profile['skills']).isNotEmpty) ...[
            const Section('Kỹ năng'),
            Wrap(
              spacing: 8,
              children: [
                for (final skill in strings(profile['skills']))
                  Chip(label: Text(skill)),
              ],
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Chỉnh sửa hồ sơ'),
            onPressed: () async {
              final fields = await fieldsDialog(context, 'Chỉnh sửa hồ sơ', [
                FieldSpec(
                  'fullName',
                  'Họ và tên',
                  value: fullName,
                  required: true,
                ),
                FieldSpec(
                  'avatarUrl',
                  'URL ảnh đại diện (HTTPS)',
                  value: profile['avatarUrl'],
                ),
                FieldSpec(
                  'skills',
                  'Kỹ năng, phân cách bằng dấu phẩy',
                  value: strings(profile['skills']).join(', '),
                ),
              ]);
              if (fields != null && context.mounted) {
                await perform(context, () async {
                  await repository.call('profile', fields);
                  reload();
                });
              }
            },
          ),
          TextButton.icon(
            onPressed: () async {
              await showDeadlineReminder('', []);
              await FirebaseAuth.instance.signOut();
            },
            icon: const Icon(Icons.logout),
            label: const Text('Đăng xuất'),
          ),
        ]);
        return Live(
          paths: [for (final t in teams) 'teams/${t['id']}'],
          refresh: reload,
          child: Scaffold(
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 880),
                  child: IndexedStack(
                    index: tab,
                    children: [
                      home,
                      work,
                      if (visited.contains(2) && team != null)
                        AssistantScreen(
                          key: ValueKey(teamId),
                          project: {...team, 'leader': leader, 'tasks': tasks},
                          teamId: teamId,
                          projectId: '',
                          openTask: (id) async {
                            final task = tasks
                                .where((t) => t['id'] == id)
                                .firstOrNull;
                            if (task != null) await openTask(task);
                          },
                        )
                      else
                        Center(child: welcome()),
                      Inbox(teams, reload, chooseTeam),
                      profilePage,
                    ],
                  ),
                ),
              ),
            ),
            bottomNavigationBar: Material(
              color: colors.surface,
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    for (final e in const [
                      'Trang chủ',
                      'Công việc',
                      'Trợ lý AI',
                      'Tin nhắn',
                      'Cá nhân',
                    ].asMap().entries)
                      Expanded(
                        child: InkWell(
                          onTap: () => select(e.key),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  height: 40,
                                  width: e.key == 2 ? 46 : 50,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    color: e.key == 2
                                        ? primary
                                        : tab == e.key
                                        ? colors.primary.withValues(alpha: .11)
                                        : Colors.transparent,
                                  ),
                                  child: Center(
                                    child: Badge(
                                      isLabelVisible:
                                          e.key == 3 &&
                                          teams.any(
                                            (t) =>
                                                (t['unread'] ?? 0) > 0 &&
                                                t['muted'] != true,
                                          ),
                                      child: Icon(
                                        [
                                          Icons.home_rounded,
                                          Icons.checklist_rounded,
                                          Icons.auto_awesome_rounded,
                                          Icons.forum_outlined,
                                          Icons.person_outline_rounded,
                                        ][e.key],
                                        color: e.key == 2
                                            ? Colors.white
                                            : tab == e.key
                                            ? colors.primary
                                            : colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    e.value,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: tab == e.key
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: tab == e.key
                                          ? colors.primary
                                          : colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class Metrics extends StatelessWidget {
  const Metrics(this.summary, {super.key});
  final Data summary;

  @override
  Widget build(BuildContext context) {
    final counts = data(summary['counts']);
    final metrics = {
      'Tổng': summary['total'] ?? 0,
      for (final state in states.entries) state.value: counts[state.key] ?? 0,
      'Quá hạn': strings(summary['overdue']).length,
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 580 ? 6 : 3;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in metrics.entries)
              SizedBox(
                width: (constraints.maxWidth - (columns - 1) * 8) / columns,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item.value}',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: item.key == 'Quá hạn'
                                ? const Color(0xffa83731)
                                : Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          item.key,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ConnectionStatus extends StatefulWidget {
  const _ConnectionStatus();
  @override
  State<_ConnectionStatus> createState() => _ConnectionStatusState();
}

class _ConnectionStatusState extends State<_ConnectionStatus>
    with WidgetsBindingObserver {
  String? status;
  bool busy = false;
  bool online = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    check();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      check();
    }
  }

  Future<void> check() async {
    if (busy) {
      return;
    }
    setState(() => busy = true);
    try {
      final result = await context
          .read<WorkspaceRepository>()
          .ask({'mode': 'capabilities'})
          .timeout(const Duration(seconds: 10));
      if (!mounted) {
        return;
      }
      online = true;
      status = switch (result['engine']) {
        'qwen3' => 'Qwen3 ${label(result['size'])} · Đã kết nối',
        'openai' => 'OpenAI · Đã kết nối',
        _ => 'Máy chủ · Thống kê cơ bản',
      };
    } catch (_) {
      online = false;
      status = 'Chưa rõ kết nối · Thử lại';
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Kiểm tra máy chủ',
    child: GestureDetector(
      onTap: check,
      child: Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 3),
        child: Row(
          children: [
            Icon(
              Icons.circle,
              size: 9,
              color: busy
                  ? Colors.white54
                  : online
                  ? const Color(0xff7df9be)
                  : const Color(0xffffde94),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: Text(
                  busy ? 'Đang kết nối…' : status ?? '',
                  key: ValueKey(busy),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
