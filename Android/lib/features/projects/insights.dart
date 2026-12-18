import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../core/workspace.dart';
import '../../design/theme.dart';
import '../files/attachments.dart';
import '../reports/workbook.dart';
import '../ai_assistant/analysis_sheet.dart';
import '../tasks/task_panel.dart';

class Contribution extends StatelessWidget {
  const Contribution(
    this.tasks,
    this.people, {
    super.key,
    this.onSelect,
    this.selected,
  });
  final List<Data> tasks;
  final Map<String, String> people;
  final ValueChanged<String>? onSelect;
  final String? selected;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final persons = {
      ...people,
      if (tasks.any((t) => !people.containsKey(t['assigneeId'])))
        '': 'Chưa giao',
    };
    final groups = {
      for (final p in persons.keys)
        p: tasks
            .where(
              (t) => p.isEmpty
                  ? !people.containsKey(t['assigneeId'])
                  : t['assigneeId'] == p,
            )
            .toList(),
    };
    final total = groups.values.fold<int>(1, (v, g) => math.max(g.length, v));
    final now = DateTime.now().millisecondsSinceEpoch;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Đóng góp thành viên',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 3),
            Text(
              'Đã hoàn thành / được giao',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            for (final e in groups.entries)
              Builder(
                builder: (ctx) {
                  final done = e.value
                      .where((t) => t['status'] == 'done')
                      .length;
                  final late = e.value
                      .where(
                        (t) =>
                            t['status'] != 'done' &&
                            t['deadline'] is int &&
                            t['deadline'] < now,
                      )
                      .length;
                  return InkWell(
                    onTap: onSelect == null ? null : () => onSelect!(e.key),
                    borderRadius: BorderRadius.circular(9),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: selected == e.key
                            ? colors.primaryContainer
                            : null,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 4,
                            child: Text(
                              persons[e.key]!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          Expanded(
                            flex: 7,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(5),
                              child: SizedBox(
                                height: 12,
                                child: Row(
                                  children: [
                                    for (final s in [
                                      'done',
                                      'progress',
                                      'review',
                                      'todo',
                                    ])
                                      if (e.value.any((t) => t['status'] == s))
                                        Expanded(
                                          flex: e.value
                                              .where((t) => t['status'] == s)
                                              .length,
                                          child: ColoredBox(
                                            color: stateColors[s]!,
                                            child: const SizedBox.expand(),
                                          ),
                                        ),
                                    if (e.value.length < total)
                                      Spacer(flex: total - e.value.length),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '$done/${e.value.length}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          SizedBox(
                            width: 24,
                            child: late > 0
                                ? Tooltip(
                                    message: '$late việc trễ hạn',
                                    child: Icon(
                                      Icons.schedule,
                                      color: colors.error,
                                      size: 17,
                                    ),
                                  )
                                : null,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            const SizedBox(height: 8),
            const Legend(),
          ],
        ),
      ),
    );
  }
}

class Legend extends StatelessWidget {
  const Legend({super.key});
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 6,
    children: [
      for (final s in ['done', 'progress', 'review', 'todo'])
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.circle, size: 9, color: stateColors[s]),
            const SizedBox(width: 4),
            Text(states[s]!, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
    ],
  );
}

DateTime _day(Object? ms) {
  final d = ms is int
      ? DateTime.fromMillisecondsSinceEpoch(ms)
      : DateTime.now();
  return DateTime.utc(d.year, d.month, d.day);
}

class Gantt extends StatefulWidget {
  const Gantt(this.tasks, this.people, this.open, {super.key});
  final List<Data> tasks;
  final Map<String, String> people;
  final ValueChanged<Data> open;
  @override
  State<Gantt> createState() => _GanttState();
}

class _GanttState extends State<Gantt> {
  final today = _day(null);
  late DateTime start;
  late DateTime first, last;
  static const span = 7;
  @override
  void initState() {
    super.initState();
    reset();
  }

  @override
  void didUpdateWidget(Gantt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tasks.map((t) => t['id']).join('|') !=
        widget.tasks.map((t) => t['id']).join('|')) {
      reset();
    }
  }

  void reset() {
    first = widget.tasks
        .map((t) => _day(t['startDate'] ?? t['deadline']))
        .fold(today, (a, b) => b.isBefore(a) ? b : a);
    last = widget.tasks
        .map((t) => _day(t['deadline']))
        .fold(today, (a, b) => b.isAfter(a) ? b : a);
    start = today.subtract(const Duration(days: 2));
    if (widget.tasks.isNotEmpty) {
      final min = widget.tasks
          .map((t) => _day(t['startDate'] ?? t['deadline']))
          .reduce((a, b) => a.isBefore(b) ? a : b);
      final max = widget.tasks
          .map((t) => _day(t['deadline']))
          .reduce((a, b) => a.isAfter(b) ? a : b);
      if (min.isAfter(start.add(const Duration(days: 6))) ||
          max.isBefore(start)) {
        start = min;
      }
    }
  }

  void shift(int n) => setState(() => start = start.add(Duration(days: n)));
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final end = start.add(const Duration(days: span - 1));
    final ix = today.difference(start).inDays;
    final list =
        widget.tasks
            .where(
              (t) =>
                  !_day(t['deadline']).isBefore(start) &&
                  !_day(t['startDate'] ?? t['deadline']).isAfter(end),
            )
            .toList()
          ..sort((a, b) => _day(a['deadline']).compareTo(_day(b['deadline'])));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Tuần trước',
              onPressed: start.isAfter(first) ? () => shift(-span) : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                '${start.day}/${start.month} – ${end.day}/${end.month}/${end.year}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            IconButton(
              tooltip: 'Hôm nay',
              onPressed: () => setState(
                () => start = today.subtract(const Duration(days: 2)),
              ),
              icon: const Icon(Icons.today_outlined),
            ),
            IconButton(
              tooltip: 'Tuần sau',
              onPressed: end.isBefore(last) ? () => shift(span) : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const Legend(),
        const SizedBox(height: 14),
        Row(
          children: [
            const Expanded(flex: 4, child: Text('Nhiệm vụ')),
            Expanded(
              flex: 6,
              child: Row(
                children: [
                  for (int i = 0; i < span; i++)
                    Expanded(
                      child: Center(
                        child: Text(
                          '${start.add(Duration(days: i)).day}',
                          style: TextStyle(
                            fontSize: 12,
                            color: i == ix
                                ? colors.primary
                                : colors.onSurfaceVariant,
                            fontWeight: i == ix ? FontWeight.w800 : null,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (list.isEmpty) const Empty('Không có việc trong tuần này.'),
        for (final task in list)
          Builder(
            builder: (context) {
              final left = _day(task['startDate'] ?? task['deadline'])
                  .difference(start)
                  .inDays
                  .clamp(0, span - 1);
              final right = _day(task['deadline'])
                  .difference(start)
                  .inDays
                  .clamp(left, span - 1);
              final late =
                  task['status'] != 'done' &&
                  task['deadline'] is int &&
                  task['deadline'] < DateTime.now().millisecondsSinceEpoch;
              final color = stateColors[task['status']] ?? primary;
              return InkWell(
                onTap: () => widget.open(task),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: colors.outlineVariant.withValues(alpha: .4),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 9, 6, 9),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                label(task['title']),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                '${widget.people[task['assigneeId']] ?? 'Chưa giao'}${late ? ' · Trễ' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: late
                                      ? colors.error
                                      : colors.onSurfaceVariant,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        flex: 6,
                        child: Tooltip(
                          message:
                              '${dateLabel(task['startDate'])} – ${dateLabel(task['deadline'])} · ${states[task['status']]}',
                          child: SizedBox(
                            height: 66,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Row(
                                  children: [
                                    for (int d = 0; d < span; d++)
                                      Expanded(
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: d == ix
                                                ? colors.primary.withValues(
                                                    alpha: .09,
                                                  )
                                                : null,
                                            border: Border(
                                              left: BorderSide(
                                                color: colors.outlineVariant
                                                    .withValues(alpha: .45),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    if (left > 0) Spacer(flex: left),
                                    Expanded(
                                      flex: right - left + 1,
                                      child: Container(
                                        height: 18,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: color,
                                          borderRadius: BorderRadius.circular(
                                            5,
                                          ),
                                          border: late
                                              ? Border.all(
                                                  width: 2,
                                                  color: colors.error,
                                                )
                                              : null,
                                        ),
                                      ),
                                    ),
                                    if (right < span - 1)
                                      Spacer(flex: span - right - 1),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class Insights extends StatefulWidget {
  const Insights(this.teamId, this.projectId, {super.key, this.initial = 0});
  final String teamId, projectId;
  final int initial;
  @override
  State<Insights> createState() => _InsightsState();
}

class _InsightsState extends State<Insights> {
  String? member;
  bool activeOnly = false;
  Future<Data> call(String action, [Data fields = const {}]) =>
      context.read<WorkspaceRepository>().call(action, {
        'teamId': widget.teamId,
        'projectId': widget.projectId,
        ...fields,
      });
  @override
  Widget build(BuildContext context) => Loaded(
    watch: ['teams/${widget.teamId}'],
    fetch: () => call('project'),
    builder: (p, reload) {
      final people = {
        for (final person in rows(p['people']))
          label(person['id']): label(person['fullName']),
      };
      final tasks = rows(p['tasks']);
      final leader = p['leader'] == true;
      if (!leader) {
        people.removeWhere((id, _) => !tasks.any((t) => t['assigneeId'] == id));
      }
      final filtered = tasks
          .where(
            (t) =>
                (member == null ||
                    (member == ''
                        ? !people.containsKey(t['assigneeId'])
                        : t['assigneeId'] == member)) &&
                (!activeOnly || t['status'] != 'done'),
          )
          .toList();
      final open = filtered.where((t) => t['status'] != 'done').toList()
        ..sort((a, b) => (a['deadline'] as int).compareTo(b['deadline']));
      final now = DateTime.now().millisecondsSinceEpoch;
      final risks = open
          .where(
            (t) =>
                t['deadline'] < now + 7 * 86400000 ||
                (t['updatedAt'] ?? now) < now - 3 * 86400000,
          )
          .toList();
      void show(Data task) =>
          showTaskPanel(context, call, label(task['id']), people, reload);
      Widget filters() => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            FilterChip(
              label: const Text('Chưa xong'),
              selected: activeOnly,
              onSelected: (v) => setState(() => activeOnly = v),
            ),
            for (final e in people.entries)
              Padding(
                padding: const EdgeInsets.only(left: 7),
                child: FilterChip(
                  label: Text(e.value),
                  selected: member == e.key,
                  onSelected: (v) => setState(() => member = v ? e.key : null),
                ),
              ),
            if (member != null)
              IconButton(
                tooltip: 'Bỏ lọc thành viên',
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => member = null),
              ),
          ],
        ),
      );
      return DefaultTabController(
        length: 3,
        initialIndex: widget.initial,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Phân tích dự án'),
            actions: [
              IconButton(
                icon: const Icon(Icons.file_download_outlined),
                tooltip: 'Xuất Excel',
                onPressed: () => perform(context, () async {
                  final ok = await filesChannel.invokeMethod<bool>('save', {
                    'name': 'Tien-do-TeamMate.xlsx',
                    'mime': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                    'bytes': projectWorkbook(label(p['name']), tasks, people),
                  });
                  if (ok == true && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Đã lưu Excel cho toàn bộ việc bạn được xem.',
                        ),
                      ),
                    );
                  }
                }),
              ),
            ],
            bottom: const TabBar(
              tabs: [
                Tab(text: 'Gantt'),
                Tab(text: 'Rủi ro'),
                Tab(text: 'Lịch sử'),
              ],
            ),
          ),
          body: SafeArea(
            child: TabBarView(
              children: [
                ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    Text(
                      label(p['name']),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    filters(),
                    Gantt(filtered, people, show),
                    const SizedBox(height: 12),
                    if (leader)
                      Contribution(
                        tasks,
                        people,
                        selected: member,
                        onSelect: (v) =>
                            setState(() => member = member == v ? null : v),
                      ),
                  ],
                ),
                ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (leader)
                      FilledButton.icon(
                        icon: const Icon(Icons.auto_awesome),
                        label: const Text('AI phân tích rủi ro dự án'),
                        onPressed: () => analyzePrivately(
                          context,
                          'Rủi ro và khối lượng công việc',
                          {
                            'mode': 'risk',
                            'teamId': widget.teamId,
                            'projectId': widget.projectId,
                          },
                        ),
                      ),
                    if (leader)
                      Contribution(
                        tasks,
                        people,
                        selected: member,
                        onSelect: (v) =>
                            setState(() => member = member == v ? null : v),
                      ),
                    filters(),
                    Section('Cần theo dõi (${risks.length})'),
                    if (risks.isEmpty)
                      const Empty('Không có cảnh báo trong bộ lọc này.'),
                    for (final t in risks)
                      Card(
                        child: ListTile(
                          onTap: () => show(t),
                          leading: Icon(
                            Icons.schedule,
                            color: t['deadline'] < now ? danger : warning,
                          ),
                          title: Text(label(t['title'])),
                          subtitle: Text(
                            '${people[t['assigneeId']] ?? 'Chưa giao'} · ${dateLabel(t['deadline'])}\n${t['deadline'] < now
                                ? 'Quá hạn'
                                : t['deadline'] < now + 7 * 86400000
                                ? 'Đến hạn trong 7 ngày'
                                : 'Hơn 3 ngày chưa cập nhật'} · ${states[t['status']]}',
                          ),
                        ),
                      ),
                  ],
                ),
                ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    const Section('Thay đổi gần đây'),
                    if (rows(p['recentChanges']).isEmpty)
                      const Empty('Chưa có thay đổi trong phạm vi của bạn.'),
                    for (final e in rows(p['recentChanges']))
                      Builder(
                        builder: (context) {
                          final task = tasks
                              .where((t) => t['id'] == e['taskId'])
                              .firstOrNull;
                          final date = DateTime.fromMillisecondsSinceEpoch(
                            e['createdAt'],
                          );
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            onTap: task == null ? null : () => show(task),
                            leading: CircleAvatar(
                              radius: 18,
                              backgroundColor:
                                  (stateColors[e['newStatus']] ?? primary)
                                      .withValues(alpha: .14),
                              child: Icon(
                                e['newStatus'] == 'done'
                                    ? Icons.check_rounded
                                    : Icons.history,
                                size: 19,
                                color: stateColors[e['newStatus']] ?? primary,
                              ),
                            ),
                            title: Text(label(task?['title'], 'Nhiệm vụ')),
                            subtitle: Text(
                              [
                                people[e['uid']] ?? 'Thành viên',
                                activityLabels[e['activityType']] ?? 'Cập nhật',
                                if (states.containsKey(e['newStatus']))
                                  states[e['newStatus']] ?? '',
                                MaterialLocalizations.of(context)
                                    .formatShortDate(date),
                                TimeOfDay.fromDateTime(date).format(context),
                              ].join(' · '),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
