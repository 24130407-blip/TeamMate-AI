import 'insights.dart';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../core/workspace.dart';
import '../dashboard/dashboard.dart';
import '../ai_assistant/assistant_screen.dart';
import '../tasks/task_panel.dart';
import '../files/attachments.dart';
import '../reports/export.dart';

class ProjectScreen extends StatefulWidget {
  const ProjectScreen({
    super.key,
    required this.teamId,
    required this.projectId,
  });
  final String teamId;
  final String projectId;

  @override
  State<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends State<ProjectScreen> {
  String member = '';
  String priority = '';
  String deadline = '';
  bool openingTask = false;
  int tab = 0;

  Future<Data> call(String action, [Data fields = const {}]) =>
      context.read<WorkspaceRepository>().call(action, {
        ...fields,
        'teamId': widget.teamId,
        'projectId': widget.projectId,
      });

  @override
  Widget build(BuildContext context) {
    final requestedTask = GoRouterState.of(context).uri.queryParameters['task'];
    return Loaded(
      watch: ['teams/${widget.teamId}'],
      fetch: () => call('project'),
      builder: (project, reload) {
        Future<void> insights(int initial) async {
          await Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  Insights(widget.teamId, widget.projectId, initial: initial),
            ),
          );
          if (mounted) {
            reload();
          }
        }

        final leader = project['leader'] == true;
        final people = {
          for (final person in rows(project['people']))
            label(person['id']): label(person['fullName']),
        };
        final tasks = rows(project['tasks']);
        final time = DateTime.now();
        final visible = tasks.where((task) {
          final due = task['deadline'] as int;
          return (member.isEmpty || member == task['assigneeId']) &&
              (priority.isEmpty || priority == task['priority']) &&
              (deadline != 'overdue' ||
                  (due < time.millisecondsSinceEpoch &&
                      task['status'] != 'done')) &&
              (deadline != 'soon' ||
                  (due >= time.millisecondsSinceEpoch &&
                      due <=
                          time
                              .add(const Duration(days: 7))
                              .millisecondsSinceEpoch));
        }).toList();
        Future<void> openTask(String taskId) =>
            showTaskPanel(context, call, taskId, people, reload);
        if (!openingTask && requestedTask != null) {
          openingTask = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) openTask(requestedTask);
          });
        }
        Future<void> createTask() async {
          final fields = await taskEditor(context, {}, people);
          if (!context.mounted || fields == null) return;
          await perform(context, () async {
            await call('saveTask', fields);
            reload();
          });
        }

        Widget card(Data task, {bool board = false}) {
          final color = switch (task['priority']) {
            'urgent' => const Color(0xffb33435),
            'high' => const Color(0xff98551a),
            _ => const Color(0xff206456),
          };
          final item = Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 4,
              ),
              title: Text(
                label(task['title']),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${people[task['assigneeId']] ?? 'Chưa phân công'} · ${dateLabel(task['deadline'])}'
                '${board ? '' : '\n${states[task['status']] ?? ''}'}',
              ),
              trailing: Text(
                priorities[task['priority']] ?? '',
                style: TextStyle(color: color),
              ),
              onTap: () => openTask(label(task['id'])),
            ),
          );
          if (!board || task['pendingReportId'] != null) return item;
          return LongPressDraggable<Data>(
            data: task,
            feedback: Material(
              elevation: 5,
              borderRadius: BorderRadius.circular(20),
              child: SizedBox(width: 260, child: item),
            ),
            childWhenDragging: Opacity(opacity: .35, child: item),
            child: item,
          );
        }

        Widget filter(
          String value,
          String title,
          Map<String, String> choices,
          ValueChanged<String> changed,
        ) => DropdownButton<String>(
          value: choices.containsKey(value) ? value : '',
          items: choices.entries
              .map(
                (item) => DropdownMenuItem(
                  value: item.key,
                  child: Text(item.key.isEmpty ? title : item.value),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) changed(value);
          },
        );

        return Scaffold(
          appBar: AppBar(
            title: Text(label(project['name'])),
            actions: [
              IconButton(
                tooltip: 'Trò chuyện nhóm',
                icon: const Icon(Icons.forum_outlined),
                onPressed: () async {
                  await context.push('/home/team/${widget.teamId}/chat');
                  if (mounted) reload();
                },
              ),
              IconButton(
                tooltip: 'Trợ lý AI',
                icon: const Icon(Icons.auto_awesome_outlined),
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AssistantScreen(
                        project: project,
                        teamId: widget.teamId,
                        projectId: widget.projectId,
                        openTask: openTask,
                      ),
                    ),
                  );
                  if (mounted) reload();
                },
              ),
              IconButton(
                tooltip: 'Làm mới',
                icon: const Icon(Icons.refresh),
                onPressed: reload,
              ),
            ],
          ),
          floatingActionButton: leader && (tab == 1 || tab == 2)
              ? FloatingActionButton(
                  onPressed: createTask,
                  tooltip: 'Tạo nhiệm vụ',
                  child: const Icon(Icons.add),
                )
              : null,
          bottomNavigationBar: NavigationBar(
            selectedIndex: tab,
            onDestinationSelected: (index) => setState(() => tab = index),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.insights_outlined),
                label: 'Tiến độ',
              ),
              NavigationDestination(
                icon: Icon(Icons.view_kanban_outlined),
                label: 'Kanban',
              ),
              NavigationDestination(
                icon: Icon(Icons.checklist_outlined),
                label: 'Nhiệm vụ',
              ),
              NavigationDestination(
                icon: Icon(Icons.article_outlined),
                label: 'Báo cáo',
              ),
            ],
          ),
          body: switch (tab) {
            0 => ListView(
              padding: const EdgeInsets.all(18),
              children: [
                Card(
                  child: ListTile(
                    title: Text(label(project['name'])),
                    subtitle: Text(
                      '${projectStates[project['status']]} · ${dateLabel(project['startDate'])} – ${dateLabel(project['deadline'])}'
                      '${label(project['description']).isEmpty ? '' : '\n${project['description']}'}',
                    ),
                    trailing: Text(
                      '${data(project['summary'])['percent']}%',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                if (label(project['goal']).isNotEmpty)
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: const Text('Mục tiêu'),
                    subtitle: Text(project['goal']),
                  ),
                ListTile(
                  leading: const Icon(Icons.folder_open_outlined),
                  title: const Text('Tài liệu dự án'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Documents({
                        'teamId': widget.teamId,
                        'projectId': widget.projectId,
                      }),
                    ),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.view_timeline_outlined),
                      onPressed: () => insights(0),
                      label: const Text('Gantt'),
                    ),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.insights_outlined),
                      onPressed: () => insights(1),
                      label: const Text('Rủi ro'),
                    ),
                    IconButton(
                      tooltip: 'Lịch sử',
                      onPressed: () => insights(2),
                      icon: const Icon(Icons.history),
                    ),
                  ],
                ),
                const Section('Tiến độ nhiệm vụ'),
                Metrics(data(project['summary'])),
                if (leader && tasks.isNotEmpty) Contribution(tasks, people),
                const Section('Thành viên dự án'),
                for (final person in rows(project['people']))
                  ListTile(
                    leading: Avatar(label(person['fullName']), ''),
                    title: Text(label(person['fullName'])),
                    subtitle: Text(
                      person['role'] == 'leader' ? 'Trưởng nhóm' : 'Thành viên',
                    ),
                  ),
                if (leader) ...[
                  const Section('Đề xuất AI'),
                  if (rows(project['suggestions']).isEmpty)
                    const Empty('Chưa có đề xuất cho dự án.'),
                  for (final suggestion in rows(project['suggestions']))
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.auto_awesome_outlined),
                        title: Text(
                          suggestion['suggestionType'] == 'assign'
                              ? 'Đề xuất phân công'
                              : 'Đề xuất chia nhỏ công việc',
                        ),
                        subtitle: Text(
                          label(suggestion['content']),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: suggestion['status'] == 'confirmed'
                            ? const Icon(Icons.check_circle_outline)
                            : const Icon(Icons.chevron_right),
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SuggestionScreen(
                                suggestion: suggestion,
                                people: people,
                                call: call,
                              ),
                            ),
                          );
                          if (mounted) reload();
                        },
                      ),
                    ),
                ],
              ],
            ),
            1 || 2 => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: Row(
                    children: [
                      filter(member, 'Thành viên', {
                        '': 'Tất cả',
                        ...people,
                      }, (v) => setState(() => member = v)),
                      const SizedBox(width: 12),
                      filter(priority, 'Ưu tiên', {
                        '': 'Tất cả',
                        ...priorities,
                      }, (v) => setState(() => priority = v)),
                      const SizedBox(width: 12),
                      filter(deadline, 'Hạn chót', const {
                        '': 'Tất cả',
                        'overdue': 'Quá hạn',
                        'soon': '7 ngày tới',
                      }, (v) => setState(() => deadline = v)),
                    ],
                  ),
                ),
                Expanded(
                  child: tab == 2
                      ? ListView(
                          padding: const EdgeInsets.fromLTRB(18, 10, 18, 90),
                          children: [
                            if (visible.isEmpty)
                              const Empty('Không có nhiệm vụ phù hợp.'),
                            for (final task in visible)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: card(task),
                              ),
                          ],
                        )
                      : LayoutBuilder(
                          builder: (context, layout) => ListView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
                            children: [
                              for (final state in states.entries)
                                Padding(
                                  padding: const EdgeInsets.only(right: 12),
                                  child: SizedBox(
                                    width: layout.maxWidth > 1136
                                        ? (layout.maxWidth - 84) / 4
                                        : 266,
                                    child: DragTarget<Data>(
                                      onWillAcceptWithDetails: (details) =>
                                          details.data['status'] != state.key &&
                                          (leader ||
                                              memberMove(
                                                label(details.data['status']),
                                                state.key,
                                              )),
                                      onAcceptWithDetails: (details) =>
                                          perform(context, () async {
                                            await call('move', {
                                              'taskId': details.data['id'],
                                              'status': state.key,
                                            });
                                            reload();
                                          }),
                                      builder: (context, candidates, rejected) {
                                        final cards = visible
                                            .where(
                                              (task) =>
                                                  task['status'] == state.key,
                                            )
                                            .toList();
                                        return DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: candidates.isNotEmpty
                                                ? Theme.of(context)
                                                      .colorScheme
                                                      .primaryContainer
                                                : Theme.of(context)
                                                      .colorScheme
                                                      .surfaceContainerHigh,
                                            borderRadius: BorderRadius.circular(
                                              18,
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Padding(
                                                padding: const EdgeInsets.all(
                                                  14,
                                                ),
                                                child: Text(
                                                  '${state.value} · ${cards.length}',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                child: ListView(
                                                  padding:
                                                      const EdgeInsets.fromLTRB(
                                                        7,
                                                        0,
                                                        7,
                                                        66,
                                                      ),
                                                  children: [
                                                    for (final task in cards)
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets.only(
                                                              bottom: 7,
                                                            ),
                                                        child: card(
                                                          task,
                                                          board: true,
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
            _ => ListView(
              padding: const EdgeInsets.all(18),
              children: [
                const Section('Báo cáo đã lưu'),
                if (rows(project['reports']).isEmpty)
                  const Empty('Chưa có báo cáo được hiển thị.'),
                for (final report in rows(project['reports']))
                  Card(
                    child: ExpansionTile(
                      title: Text(label(report['title'])),
                      subtitle: Text(dateLabel(report['createdAt'])),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: SelectableText(label(report['content'])),
                        ),
                        ReportExport(
                          report: report,
                          teamId: widget.teamId,
                          allowShare: leader,
                        ),
                        if (leader)
                          SwitchListTile(
                            title: const Text('Chia sẻ với thành viên dự án'),
                            value: report['shared'] == true,
                            onChanged: (value) => perform(context, () async {
                              await call('shareReport', {
                                'reportId': report['id'],
                                'shared': value,
                              });
                              reload();
                            }),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          },
        );
      },
    );
  }
}
