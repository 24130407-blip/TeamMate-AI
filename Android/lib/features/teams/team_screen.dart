import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../core/workspace.dart';
import '../ai_assistant/assistant_screen.dart';
import '../tasks/task_panel.dart';
import '../reports/task_report.dart';
import '../files/attachments.dart';

class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key, required this.teamId});
  final String teamId;
  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  String get teamId => widget.teamId;
  bool opened = false;

  @override
  Widget build(BuildContext context) {
    final repository = context.read<WorkspaceRepository>();
    Future<Data> call(String action, [Data fields = const {}]) =>
        repository.call(action, {...fields, 'teamId': teamId});
    return Loaded(
      watch: ['teams/$teamId'],
      fetch: () => call('team'),
      builder: (team, reload) {
        final leader = team['leader'] == true;
        final members = rows(team['members']);
        final projects = rows(team['projects']);
        Future<void> editProject([Data? existing]) async {
          final today = DateTime.now();
          final fields = await fieldsDialog(
            context,
            existing == null ? 'Tạo dự án' : 'Chỉnh sửa dự án',
            [
              FieldSpec(
                'name',
                'Tên dự án',
                required: true,
                value: existing?['name'],
              ),
              FieldSpec(
                'description',
                'Mô tả',
                lines: 3,
                value: existing?['description'],
              ),
              FieldSpec('goal', 'Mục tiêu', value: existing?['goal'], lines: 2),
              FieldSpec(
                'startDate',
                'Ngày bắt đầu',
                date: true,
                value: existing?['startDate'] ?? today.millisecondsSinceEpoch,
              ),
              FieldSpec(
                'deadline',
                'Hạn chót',
                date: true,
                value:
                    existing?['deadline'] ??
                    today.add(const Duration(days: 7)).millisecondsSinceEpoch,
              ),
              FieldSpec(
                'status',
                'Trạng thái',
                choices: projectStates,
                value: existing?['status'] ?? 'active',
              ),
              FieldSpec(
                'memberIds',
                'Thành viên dự án',
                many: true,
                value:
                    existing?['memberIds'] ??
                    [context.read<Session>().user?.uid],
                choices: {
                  for (final member in members)
                    label(member['id']): label(member['fullName']),
                },
              ),
            ],
          );
          if (!context.mounted || fields == null) return;
          await perform(context, () async {
            await call('saveProject', {
              ...fields,
              if (existing != null) 'projectId': existing['id'],
            });
            reload();
          });
        }

        if (leader &&
            !opened &&
            GoRouterState.of(context).uri.queryParameters['create'] == '1') {
          opened = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) editProject();
          });
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(label(team['name'])),
            actions: [
              IconButton(
                tooltip: 'Trợ lý AI của nhóm',
                icon: const Icon(Icons.auto_awesome_outlined),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AssistantScreen(
                      project: team,
                      teamId: teamId,
                      projectId: '',
                      openTask: (taskId) async {
                        final matches = rows(team['tasks'])
                            .where((task) => task['id'] == taskId);
                        if (matches.isEmpty) return;
                        final projectId = matches.first['projectId'];
                        await showTaskPanel(
                          context,
                          (action, [fields = const {}]) =>
                              call(action, {...fields, 'projectId': projectId}),
                          taskId,
                          {
                            for (final member in members)
                              label(member['id']): label(member['fullName']),
                          },
                          reload,
                        );
                      },
                    ),
                  ),
                ),
              ),
              if (leader)
                IconButton(
                  tooltip: 'Sửa nhóm',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () async {
                    final fields = await fieldsDialog(
                      context,
                      'Chỉnh sửa nhóm',
                      [
                        FieldSpec(
                          'name',
                          'Tên nhóm',
                          value: team['name'],
                          required: true,
                        ),
                        FieldSpec(
                          'description',
                          'Mô tả',
                          value: team['description'],
                          lines: 3,
                        ),
                        FieldSpec(
                          'avatarUrl',
                          'URL ảnh nhóm (HTTPS)',
                          value: team['avatarUrl'],
                        ),
                      ],
                    );
                    if (!context.mounted || fields == null) return;
                    await perform(context, () async {
                      await call('editTeam', fields);
                      reload();
                    });
                  },
                ),
              IconButton(
                tooltip: 'Làm mới',
                onPressed: reload,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Card(
                child: ListTile(
                  leading: Avatar(
                    label(team['name']),
                    label(team['avatarUrl']),
                  ),
                  title: Text(label(team['name'])),
                  subtitle: Text(label(team['description'])),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: ListTile(
                  leading: const Icon(Icons.forum_outlined),
                  title: const Text(
                    'Trò chuyện nhóm',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('Tin nhắn, tệp và báo cáo nhiệm vụ'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await context.push(
                      Uri(
                        path: '/home/team/$teamId/chat',
                        queryParameters: {'name': label(team['name'])},
                      ).toString(),
                    );
                    if (context.mounted) reload();
                  },
                ),
              ),
              Section(
                'Dự án',
                action: leader
                    ? TextButton.icon(
                        onPressed: editProject,
                        icon: const Icon(Icons.add),
                        label: const Text('Tạo dự án'),
                      )
                    : null,
              ),
              if (projects.isEmpty)
                const Empty('Chưa có dự án trong phạm vi của bạn.'),
              for (final project in projects)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      title: Text(label(project['name'])),
                      subtitle: Text(
                        '${projectStates[project['status']]} · ${data(project['summary'])['percent'] ?? 0}%'
                        ' · ${dateLabel(project['startDate'])} – ${dateLabel(project['deadline'])}'
                        '${label(project['description']).isEmpty ? '' : '\n${project['description']}'}',
                      ),
                      leading: const Icon(Icons.folder_open_outlined),
                      trailing: leader
                          ? IconButton(
                              tooltip: 'Sửa dự án',
                              onPressed: () => editProject(project),
                              icon: const Icon(Icons.edit_outlined),
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: () async {
                        await context.push(
                          '/home/team/$teamId/project/${project['id']}',
                        );
                        if (context.mounted) reload();
                      },
                    ),
                  ),
                ),
              Section(
                'Thành viên',
                action: leader
                    ? TextButton.icon(
                        icon: const Icon(Icons.person_add_alt_1_outlined),
                        label: const Text('Tạo mã mời'),
                        onPressed: () => perform(context, () async {
                          final target = await fieldsDialog(
                            context,
                            'Mời vào nhóm',
                            const [
                              FieldSpec(
                                'email',
                                'Email tài khoản (để trống để lấy mã chung)',
                              ),
                            ],
                          );
                          if (target == null || !context.mounted) return;
                          final result = await call('invite', target);
                          if (label(target['email']).trim().isNotEmpty) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Đã gửi lời mời vào mục Thông báo của tài khoản.',
                                  ),
                                ),
                              );
                              reload();
                            }
                            return;
                          }
                          if (context.mounted) {
                            await showDialog<void>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Mã mời mới'),
                                content: SelectableText(result['code']),
                                actions: [
                                  TextButton(
                                    onPressed: () async {
                                      await Clipboard.setData(
                                        ClipboardData(text: result['code']),
                                      );
                                      if (ctx.mounted) Navigator.pop(ctx);
                                    },
                                    child: const Text('Sao chép'),
                                  ),
                                  FilledButton(
                                    onPressed: () => filesChannel.invokeMethod(
                                      'share',
                                      {
                                        'text':
                                            'Tham gia ${team['name']} trên TeamMate AI bằng mã ${result['code']}',
                                      },
                                    ),
                                    child: const Text('Chia sẻ'),
                                  ),
                                ],
                              ),
                            );
                          }
                          reload();
                        }),
                      )
                    : null,
              ),
              for (final member in members)
                Card(
                  child: ListTile(
                    leading: Avatar(
                      label(member['fullName']),
                      label(member['avatarUrl']),
                    ),
                    title: Text(label(member['fullName'])),
                    onTap: () => showModalBottomSheet<void>(
                      context: context,
                      showDragHandle: true,
                      builder: (ctx) => SafeArea(
                        child: ListView(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(20),
                          children: [
                            ListTile(
                              leading: Avatar(
                                member['fullName'],
                                label(member['avatarUrl']),
                              ),
                              title: Text(member['fullName']),
                              subtitle: Text(
                                member['role'] == 'leader'
                                    ? 'Trưởng nhóm'
                                    : 'Thành viên',
                              ),
                            ),
                            Text(
                              strings(member['skills']).isEmpty
                                  ? 'Chưa cập nhật kỹ năng'
                                  : strings(member['skills']).join(' · '),
                            ),
                            if (leader && member['role'] != 'leader')
                              TextButton.icon(
                                icon: const Icon(
                                  Icons.manage_accounts_outlined,
                                ),
                                label: const Text('Chuyển quyền trưởng nhóm'),
                                onPressed: () async {
                                  if (await confirmAction(
                                        ctx,
                                        'Chuyển quyền cho ${member['fullName']}?',
                                        'Bạn sẽ trở thành thành viên và mất quyền quản trị nhóm.',
                                        'Chuyển quyền',
                                      ) &&
                                      ctx.mounted) {
                                    Navigator.pop(ctx);
                                    if (context.mounted) {
                                      await perform(context, () async {
                                        await call('transferLeader', {
                                          'userId': member['id'],
                                        });
                                        reload();
                                      });
                                    }
                                  }
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                    subtitle: Text(
                      member['role'] == 'leader' ? 'Trưởng nhóm' : 'Thành viên',
                    ),
                    trailing: leader && member['role'] != 'leader'
                        ? IconButton(
                            tooltip: 'Loại thành viên',
                            icon: const Icon(Icons.person_remove_outlined),
                            onPressed: () async {
                              final confirmed = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Loại thành viên?'),
                                  content: Text(
                                    'Thu hồi quyền truy cập nhóm của ${member['fullName']}.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text('Hủy'),
                                    ),
                                    FilledButton(
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: const Text('Xác nhận'),
                                    ),
                                  ],
                                ),
                              );
                              if (confirmed == true && context.mounted) {
                                await perform(context, () async {
                                  await call('removeMember', {
                                    'userId': member['id'],
                                  });
                                  reload();
                                });
                              }
                            },
                          )
                        : null,
                  ),
                ),
              if (!leader)
                TextButton.icon(
                  icon: const Icon(Icons.logout),
                  label: const Text('Rời nhóm'),
                  onPressed: () async {
                    if (await confirmAction(
                          context,
                          'Rời nhóm?',
                          'Bạn sẽ mất quyền truy cập dự án, tin nhắn và tài liệu trong nhóm.',
                          'Rời nhóm',
                        ) &&
                        context.mounted) {
                      await perform(context, () async {
                        await call('leaveTeam');
                        if (context.mounted) context.go('/home');
                      });
                    }
                  },
                ),
              if (leader) ...[
                const Section('Mã mời còn hiệu lực'),
                if (rows(team['invitations']).isEmpty)
                  const Empty('Tạo mã mời để thêm thành viên.'),
                for (final invite in rows(team['invitations']))
                  if (label(invite['recipient']).isNotEmpty)
                    Card(
                      child: ListTile(
                        title: const Text('Lời mời đích danh'),
                        subtitle: Text(
                          'Hết hạn ${dateLabel(invite["expiresAt"])}',
                        ),
                        trailing: IconButton(
                          tooltip: 'Thu hồi lời mời',
                          icon: const Icon(Icons.block),
                          onPressed: () => perform(context, () async {
                            if (await confirmAction(
                              context,
                              'Thu hồi lời mời?',
                              'Người nhận sẽ không thể dùng lời mời này nữa.',
                              'Thu hồi',
                            )) {
                              await call('revoke', {'code': invite['code']});
                              reload();
                            }
                          }),
                        ),
                      ),
                    )
                  else
                    Card(
                      child: ListTile(
                        title: SelectableText(label(invite['code'])),
                        onTap: () => filesChannel.invokeMethod('share', {
                          'text':
                              'Tham gia ${team['name']} trên TeamMate AI bằng mã ${invite['code']}',
                        }),
                        subtitle: Text(
                          'Hết hạn ${dateLabel(invite['expiresAt'])}',
                        ),
                        leading: IconButton(
                          tooltip: 'Sao chép',
                          icon: const Icon(Icons.copy),
                          onPressed: () => Clipboard.setData(
                            ClipboardData(text: label(invite['code'])),
                          ),
                        ),
                        trailing: IconButton(
                          tooltip: 'Thu hồi mã',
                          icon: const Icon(Icons.block),
                          onPressed: () => perform(context, () async {
                            await call('revoke', {'code': invite['code']});
                            reload();
                          }),
                        ),
                      ),
                    ),
              ],
            ],
          ),
        );
      },
    );
  }
}
