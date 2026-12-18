import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../core/workspace.dart';
import '../teams/group_chat_screen.dart';

class Inbox extends StatefulWidget {
  const Inbox(this.teams, this.reload, this.create, {super.key});
  final List<Data> teams;
  final VoidCallback reload, create;
  @override
  State<Inbox> createState() => _InboxState();
}

class _InboxState extends State<Inbox> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final teams =
        widget.teams
            .where((m) => label(m['name']).toLowerCase().contains(query))
            .toList()
          ..sort((a, b) {
            if (a['pinned'] != b['pinned']) return a['pinned'] == true ? -1 : 1;
            return ((b['last']?['createdAt'] ?? 0) as int).compareTo(
              a['last']?['createdAt'] ?? 0,
            );
          });
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tin nhắn'),
        actions: [
          IconButton(
            onPressed: widget.create,
            icon: const Icon(Icons.add_comment_outlined),
            tooltip: 'Thêm nhóm',
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => widget.reload(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            TextField(
              onChanged: (v) => setState(() => query = v.toLowerCase().trim()),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Tìm nhóm trò chuyện',
              ),
            ),
            const SizedBox(height: 18),
            if (teams.isEmpty) const Empty('Không tìm thấy cuộc trò chuyện.'),
            if (widget.teams.isEmpty)
              FilledButton(
                onPressed: widget.create,
                child: const Text('Tạo hoặc tham gia nhóm'),
              ),
            for (final t in teams)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    onTap: () async {
                      await context.push(
                        Uri(
                          path: '/home/team/${t['id']}/chat',
                          queryParameters: {'name': label(t['name'])},
                        ).toString(),
                      );
                      if (mounted) widget.reload();
                    },
                    leading: Badge(
                      isLabelVisible: (t['unread'] ?? 0) > 0,
                      label: Text('${t['unread']}'),
                      child: Avatar(t['name'], label(t['avatarUrl'])),
                    ),
                    title: Text(
                      '${t['pinned'] == true ? '📌 ' : ''}${t['name']}',
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${preview(data(t['last']))}\n${t['last'] == null ? '' : '${dateLabel(t['last']['createdAt'])} · ${TimeOfDay.fromDateTime(DateTime.fromMillisecondsSinceEpoch(t['last']['createdAt'])).format(context)}'}',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) => perform(context, () async {
                        if (v == 'info') {
                          await context.push('/home/team/${t['id']}');
                        } else {
                          await context.read<WorkspaceRepository>().call(
                            'preferences',
                            {'teamId': t['id'], v: t[v] != true},
                          );
                        }
                        if (mounted) widget.reload();
                      }),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'pinned',
                          child: Text(
                            t['pinned'] == true ? 'Bỏ ghim' : 'Ghim nhóm',
                          ),
                        ),
                        PopupMenuItem(
                          value: 'muted',
                          child: Text(
                            t['muted'] == true
                                ? 'Bật thông báo'
                                : 'Tắt thông báo',
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'info',
                          child: Text('Thông tin nhóm'),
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
  }
}
