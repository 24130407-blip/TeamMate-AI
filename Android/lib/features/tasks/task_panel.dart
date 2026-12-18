import '../reports/task_report.dart';
import '../files/attachments.dart';

import 'package:material_ui/material_ui.dart';

import '../../core/widgets.dart';
import '../../core/live.dart';
import '../../core/workspace.dart';

typedef WorkspaceCall = Future<Data> Function(String, [Data]);

bool memberMove(String from, String to) =>
    (from == 'todo' && to == 'progress') ||
    (from == 'progress' && to == 'review') ||
    (from == 'review' && to == 'progress');

Future<Data?> taskEditor(
  BuildContext context,
  Data task,
  Map<String, String> people, {
  bool assignmentOnly = false,
}) {
  final date = DateTime.now();
  return fieldsDialog(
    context,
    assignmentOnly ? 'Người phụ trách' : 'Thông tin nhiệm vụ',
    [
      if (!assignmentOnly) ...[
        FieldSpec(
          'title',
          'Tên nhiệm vụ',
          value: task['title'],
          required: true,
        ),
        FieldSpec('description', 'Mô tả', value: task['description'], lines: 3),
      ],
      FieldSpec(
        'assigneeId',
        'Người phụ trách',
        value: task['assigneeId'] ?? '',
        choices: {'': 'Chưa phân công', ...people},
      ),
      if (!assignmentOnly) ...[
        FieldSpec(
          'priority',
          'Mức ưu tiên',
          value: task['priority'] ?? 'medium',
          choices: priorities,
        ),
        FieldSpec(
          'startDate',
          'Ngày bắt đầu',
          value: task['startDate'] ?? date.millisecondsSinceEpoch,
          date: true,
        ),
        FieldSpec(
          'deadline',
          'Hạn chót',
          value:
              task['deadline'] ??
              date.add(const Duration(days: 7)).millisecondsSinceEpoch,
          date: true,
        ),
      ],
    ],
  );
}

Future<void> showTaskPanel(
  BuildContext context,
  WorkspaceCall call,
  String taskId,
  Map<String, String> people,
  VoidCallback onChanged,
) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => Loaded(
        fetch: () => call('task', {'taskId': taskId}),
        builder: (task, reload) {
          final leader = task['leader'] == true;
          Future<void> change(
            String action,
            Data fields,
          ) => perform(context, () async {
            await call(action, {...fields, 'taskId': taskId});
            if (context.mounted &&
                action == 'move' &&
                ['review', 'done'].contains(fields['status'])) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    fields['status'] == 'done'
                        ? 'Đã đăng báo cáo hoàn thành vào trò chuyện nhóm.'
                        : 'Đã gửi thông báo chờ kiểm tra vào trò chuyện nhóm.',
                  ),
                ),
              );
            }
            reload();
            onChanged();
          });
          return Live(
            paths: ['teams/${task["teamId"]}'],
            refresh: reload,
            child: Scaffold(
              appBar: AppBar(
                title: const Text('Chi tiết nhiệm vụ'),
                actions: [
                  if (leader)
                    IconButton(
                      tooltip: 'Sửa nhiệm vụ',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () async {
                        final fields = await taskEditor(context, task, people);
                        if (context.mounted && fields != null) {
                          await change('saveTask', fields);
                        }
                      },
                    ),
                ],
              ),
              body: ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  Text(
                    label(task['title']),
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 8),
                  Text(label(task['description'], '')),
                  const SizedBox(height: 16),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.person_outline),
                          title: Text(
                            people[task['assigneeId']] ?? 'Chưa phân công',
                          ),
                          subtitle: const Text('Người phụ trách'),
                        ),
                        ListTile(
                          leading: const Icon(Icons.event_outlined),
                          title: Text(
                            '${dateLabel(task['startDate'])} – ${dateLabel(task['deadline'])}',
                          ),
                          subtitle: Text(
                            'Ưu tiên ${priorities[task['priority']] ?? ''}',
                          ),
                        ),
                        ListTile(
                          leading: const Icon(Icons.view_kanban_outlined),
                          title: Text(states[task['status']] ?? ''),
                          trailing: PopupMenuButton<String>(
                            tooltip: 'Đổi trạng thái',
                            enabled:
                                task['pendingReportId'] == null &&
                                (leader || task['status'] != 'done'),
                            onSelected: (status) =>
                                change('move', {'status': status}),
                            itemBuilder: (context) => [
                              for (final status in states.entries)
                                if (status.key != task['status'] &&
                                    (leader ||
                                        memberMove(
                                          label(task['status']),
                                          status.key,
                                        )))
                                  PopupMenuItem(
                                    value: status.key,
                                    child: Text(status.value),
                                  ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (task['canReport'] == true &&
                      task['status'] != 'done' &&
                      task['pendingReportId'] == null)
                    FilledButton.icon(
                      onPressed: () async {
                        if (await sendReport(
                          context,
                          task,
                          people[task['assigneeId']] ?? 'Bạn',
                        )) {
                          reload();
                          onChanged();
                        }
                      },
                      icon: const Icon(Icons.send_outlined),
                      label: const Text('Gửi báo cáo'),
                    ),
                  ListTile(
                    leading: const Icon(Icons.folder_outlined),
                    title: const Text('Tệp của nhiệm vụ'),
                    subtitle: Text('Người tạo · ${task['creator']}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => Documents({
                          'teamId': task['teamId'],
                          'projectId': task['projectId'],
                          'taskId': taskId,
                        }),
                      ),
                    ),
                  ),
                  Section(
                    'Việc cần làm',
                    action: IconButton(
                      icon: const Icon(Icons.add),
                      tooltip: 'Thêm việc nhỏ',
                      onPressed: () async {
                        final row = await fieldsDialog(
                          context,
                          'Thêm việc nhỏ',
                          const [
                            FieldSpec('title', 'Nội dung', required: true),
                          ],
                        );
                        if (row != null && context.mounted) {
                          await change('checklist', row);
                        }
                      },
                    ),
                  ),
                  for (final item in rows(task['checklist']))
                    CheckboxListTile(
                      title: Text(item['title']),
                      value: item['done'],
                      onChanged: (v) => change('checklist', {
                        'itemId': item['id'],
                        'done': v,
                      }),
                    ),
                  for (final report in rows(task['taskReports']))
                    ReportCard(task['teamId'], report, leader, () {
                      reload();
                      onChanged();
                    }),
                  Section(
                    'Trao đổi',
                    action: TextButton.icon(
                      icon: const Icon(Icons.add_comment_outlined),
                      label: const Text('Thêm'),
                      onPressed: () async {
                        final fields = await fieldsDialog(
                          context,
                          'Thêm cập nhật',
                          const [
                            FieldSpec(
                              'kind',
                              'Loại cập nhật',
                              choices: {
                                'comment': 'Bình luận',
                                'progress': 'Tự báo cáo tiến độ',
                              },
                              value: 'comment',
                            ),
                            FieldSpec(
                              'content',
                              'Nội dung',
                              lines: 4,
                              required: true,
                            ),
                          ],
                        );
                        if (context.mounted && fields != null) {
                          await change('comment', fields);
                        }
                      },
                    ),
                  ),
                  if (rows(task['comments']).isEmpty)
                    const Empty('Chưa có bình luận hoặc cập nhật tiến độ.'),
                  for (final comment in rows(task['comments']))
                    Card(
                      child: ListTile(
                        title: Text(label(comment['author'])),
                        subtitle: Text(
                          '${comment['kind'] == 'progress' ? 'Tự báo cáo tiến độ' : 'Bình luận'} · ${dateLabel(comment['createdAt'])}\n${comment['content']}',
                        ),
                      ),
                    ),
                  const Section('Lịch sử'),
                  for (final event in rows(task['history']))
                    ListTile(
                      leading: const Icon(Icons.history),
                      title: Text(
                        activityLabels[event['activityType']] ?? 'Cập nhật',
                      ),
                      subtitle: event['activityType'] == 'status'
                          ? Text(
                              '${states[event['oldStatus']]} → ${states[event['newStatus']]} ${event['note'] ?? ''}',
                            )
                          : Text(label(event['note'])),
                      trailing: Text(dateLabel(event['createdAt'])),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
