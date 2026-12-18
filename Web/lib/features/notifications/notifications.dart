import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../core/workspace.dart';
import '../teams/group_chat_screen.dart';
import '../reports/task_report.dart';
import '../../core/live.dart';

List<Data> alerts(Data home) {
  final now = DateTime.now().millisecondsSinceEpoch;
  final teams = rows(home['teams']).where((t) => t['muted'] != true).toList();
  final result = <Data>[
    ...rows(home['notifications']),
    for (final t in teams)
      if ((t['unread'] ?? 0) > 0 && t['last'] != null)
        {
          'teamId': t['id'],
          'title': '${t['unread']} tin mới · ${t['name']}',
          'text': preview(data(t['last'])),
          'messageId': t['last']['id'],
          'createdAt': t['last']['createdAt'],
        },
    for (final t in rows(home['tasks']))
      if (t['status'] != 'done' &&
          t['deadline'] <= now + 86400000 &&
          teams.any((team) => team['id'] == t['teamId']))
        {
          'title': t['deadline'] < now ? 'Nhiệm vụ quá hạn' : 'Sắp đến hạn',
          'text': t['title'],
          'teamId': t['teamId'],
          'taskId': t['id'],
          'projectId': t['projectId'],
          'createdAt': t['deadline'],
          'read': strings(data(home['profile'])['readReminders'])
              .contains('${t['id']}-${t['deadline']}-${t['deadline'] < now}'),
          'reminder': '${t['id']}-${t['deadline']}-${t['deadline'] < now}',
        },
  ];
  result.sort((a, b) => (b['createdAt'] as int).compareTo(a['createdAt']));
  return result;
}

class NotificationCenter extends StatelessWidget {
  const NotificationCenter({super.key});
  @override
  Widget build(BuildContext context) {
    final repo = context.read<WorkspaceRepository>();
    return Loaded(
      watch: ['users/${context.read<Session>().user?.uid}'],
      fetch: () => repo.call('home'),
      builder: (home, reload) {
        final entries = alerts(home);
        Future<void> mark([Data? item]) async {
          final selected = item == null ? entries : [item];
          if (item == null || item['id'] != null || item['reminder'] != null) {
            await repo.call('markNotifications', {
              'notificationId': ?item?['id'],
              'all': item == null,
              'reminders': selected
                  .map((e) => e['reminder'])
                  .whereType<String>()
                  .toList(),
            });
          }
          for (final n in selected.where(
            (e) => e['messageId'] != null && e['id'] == null,
          )) {
            await repo.call('preferences', {
              'teamId': n['teamId'],
              'markRead': true,
            });
          }
          reload();
        }

        return Live(
          paths: [for (final t in rows(home['teams'])) 'teams/${t['id']}'],
          refresh: reload,
          child: Scaffold(
            appBar: AppBar(
              title: const Text('Thông báo'),
              actions: [
                IconButton(
                  tooltip: 'Đánh dấu tất cả đã đọc',
                  onPressed: () => perform(context, mark),
                  icon: const Icon(Icons.done_all),
                ),
              ],
            ),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (entries.isEmpty) const Empty('Bạn đã xem hết thông báo.'),
                for (final n in entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: Badge(
                          isLabelVisible: n['read'] != true,
                          child: Icon(
                            n['messageId'] != null
                                ? Icons.chat_bubble_outline
                                : Icons.notifications_outlined,
                          ),
                        ),
                        title: Text(n['title']),
                        subtitle: Text(
                          '${n['text'] ?? ''} · ${dateLabel(n['createdAt'])}',
                        ),
                        onTap: () => perform(context, () async {
                          if (n['inviteCode'] != null) {
                            if (!await confirmAction(
                              context,
                              n['title'],
                              'Tham gia để xem thành viên và phòng chat chung?',
                              'Tham gia',
                            )) {
                              return;
                            }
                            await repo.call('join', {'code': n['inviteCode']});
                          }
                          await mark(n);
                          if (!context.mounted) return;
                          final path = '/home/team/${n['teamId']}';
                          await context.push(
                            n['messageId'] != null
                                ? '$path/chat?message=${n['messageId']}'
                                : n['projectId'] != null
                                ? '$path/project/${n['projectId']}${n['taskId'] == null ? '' : '?task=${n['taskId']}'}'
                                : path,
                          );
                          reload();
                        }),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
