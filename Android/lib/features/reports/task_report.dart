import '../ai_assistant/analysis_sheet.dart';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../core/workspace.dart';
import '../../design/theme.dart';
import '../files/attachments.dart';

Future<bool> confirmAction(
  BuildContext context,
  String title,
  String body,
  String button,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(button),
          ),
        ],
      ),
    ) ??
    false;

Future<bool> sendReport(BuildContext context, Data task, String person) async =>
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => ReportForm(task, person)),
    ) ??
    false;

class ReportForm extends StatefulWidget {
  const ReportForm(this.task, this.person, {super.key});
  final Data task;
  final String person;
  @override
  State<ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<ReportForm> {
  final form = GlobalKey<FormState>();
  final fields = {
    'result': 'Nội dung đã hoàn thành',
    'remaining': 'Việc còn tồn đọng',
    'obstacles': 'Khó khăn gặp phải',
    'link': 'Đường dẫn sản phẩm',
  };
  final values = <String, String>{};
  final files = <Data>[];
  final clientId = requestId();
  bool busy = false;
  Data get scope => {
    'teamId': widget.task['teamId'],
    'projectId': widget.task['projectId'],
    'taskId': widget.task['id'],
  };
  Future<void> send() async {
    if (busy || !form.currentState!.validate()) return;
    final review = [
      'Chỉ người phụ trách và trưởng nhóm được xem nội dung này trong chat.',
      widget.task['title'],
      widget.person,
      for (final f in fields.entries)
        if ((values[f.key] ?? '').isNotEmpty) '${f.value}\n${values[f.key]}',
      for (final f in files) f['fileName'],
    ].join('\n\n');
    if (!await confirmAction(
          context,
          'Xem trước báo cáo',
          review,
          'Gửi báo cáo',
        ) ||
        !mounted) {
      return;
    }
    setState(() => busy = true);
    try {
      await context.read<WorkspaceRepository>().call('submitReport', {
        ...scope,
        ...values,
        'clientId': clientId,
        'files': files.map((f) => f['id']).toList(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã gửi báo cáo vào chat để trưởng nhóm duyệt.'),
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(errorLabel(e))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> attach(bool image) => perform(context, () async {
    final file = await pickAttachment(
      context,
      scope,
      use: 'report',
      image: image,
    );
    if (file != null && mounted) setState(() => files.add(file));
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Gửi báo cáo')),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.task_alt, color: primary),
                title: Text(widget.task['title']),
                subtitle: Text(widget.person),
              ),
            ),
            const SizedBox(height: 8),
            for (final f in fields.entries)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: TextFormField(
                  minLines: f.key == 'result' ? 4 : 1,
                  maxLines: f.key == 'link' ? 1 : 6,
                  maxLength: f.key == 'result'
                      ? 3000
                      : f.key == 'link'
                      ? 1200
                      : 1500,
                  onChanged: (text) => values[f.key] = text.trim(),
                  validator: (text) =>
                      f.key == 'result' && (text ?? '').trim().isEmpty
                      ? 'Hãy mô tả kết quả'
                      : null,
                  decoration: InputDecoration(
                    labelText: f.value,
                    alignLabelWithHint: true,
                    counterText: '',
                  ),
                ),
              ),
            const Section('Tệp kết quả và minh chứng'),
            for (final file in files)
              ListTile(
                title: Text(file['fileName']),
                trailing: IconButton(
                  onPressed: () => setState(() {
                    files.remove(file);
                  }),
                  icon: const Icon(Icons.close),
                ),
              ),
            if (files.length < 4)
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () => attach(false),
                    icon: const Icon(Icons.attach_file),
                    label: const Text('Chọn tệp'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => attach(true),
                    icon: const Icon(Icons.image_outlined),
                    label: const Text('Chọn ảnh'),
                  ),
                ],
              ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: busy ? null : send,
              icon: const Icon(Icons.preview_outlined),
              label: Text(busy ? 'Đang gửi…' : 'Xem trước và gửi'),
            ),
          ],
        ),
      ),
    ),
  );
}

class ReportCard extends StatefulWidget {
  const ReportCard(
    this.teamId,
    this.item,
    this.leader,
    this.refresh, {
    super.key,
  });
  final String teamId;
  final Data item;
  final bool leader;
  final VoidCallback refresh;
  @override
  State<ReportCard> createState() => _ReportCardState();
}

class _ReportCardState extends State<ReportCard> {
  bool busy = false;
  Future<void> decide(bool approve) async {
    if (busy) return;
    final item = widget.item;
    String? reason;
    if (approve) {
      if (!await confirmAction(
        context,
        'Phê duyệt kết quả?',
        item['taskTitle'],
        'Phê duyệt',
      )) {
        return;
      }
    } else {
      final fields = await fieldsDialog(context, 'Yêu cầu chỉnh sửa', const [
        FieldSpec('reason', 'Lý do và phần cần sửa', required: true, lines: 4),
      ]);
      if (fields == null) return;
      reason = fields['reason'];
    }
    if (!mounted) return;
    setState(() => busy = true);
    await perform(context, () async {
      await context.read<WorkspaceRepository>().call('decideReport', {
        'teamId': widget.teamId,
        'projectId': item['projectId'],
        'taskId': item['taskId'],
        'reportId': item['reportId'],
        'decision': approve ? 'approve' : 'revise',
        'reason': ?reason,
      });
      widget.refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              approve
                  ? 'Đã duyệt và cập nhật tiến độ.'
                  : 'Đã gửi yêu cầu chỉnh sửa.',
            ),
          ),
        );
      }
    });
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.item;
    final status = m['status'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.assignment_turned_in_outlined, color: primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Báo cáo nhiệm vụ',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: Tag(
                status == 'revision' ? 'Cần chỉnh sửa' : states[status] ?? '',
                stateColors[status] ?? danger,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              m['taskTitle'],
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              '${m['author']} · ${m['projectName']}\n${dateLabel(m['createdAt'])}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const Divider(height: 24),
            SelectableText(label(m['result'])),
            if (label(m['reason']).isNotEmpty)
              Text(
                'Cần sửa · ${m['reason']}',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (m['reviewer'] != null) Text('Người duyệt · ${m['reviewer']}'),
            for (final f in rows(m['attachments']))
              FileTile(widget.teamId, {...f, 'fileId': f['id']}),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Xem chi tiết'),
              children: [
                ListTile(
                  title: const Text('Tồn đọng'),
                  subtitle: Text(
                    label(m['remaining']).isEmpty
                        ? 'Không ghi nhận'
                        : m['remaining'],
                  ),
                ),
                ListTile(
                  title: const Text('Khó khăn'),
                  subtitle: Text(
                    label(m['obstacles']).isEmpty
                        ? 'Không ghi nhận'
                        : m['obstacles'],
                  ),
                ),
                if (label(m['link']).isNotEmpty)
                  ListTile(
                    title: Text(m['link']),
                    trailing: const Icon(Icons.open_in_new),
                    onTap: () => perform(context, () async {
                      await filesChannel.invokeMethod('link', {
                        'url': m['link'],
                      });
                    }),
                  ),
              ],
            ),
            if (widget.leader && status == 'review' && m['reportId'] != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => analyzePrivately(context, 'Nhận xét báo cáo', {
                          'mode': 'reviewReport',
                          'teamId': widget.teamId,
                          'projectId': m['projectId'],
                          'taskId': m['taskId'],
                          'reportId': m['reportId'],
                        }),
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Nhờ AI rà soát báo cáo'),
                ),
              ),
            if (widget.leader && status == 'review')
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  FilledButton(
                    onPressed: busy ? null : () => decide(true),
                    child: const Text('Phê duyệt'),
                  ),
                  OutlinedButton(
                    onPressed: busy ? null : () => decide(false),
                    child: const Text('Yêu cầu chỉnh sửa'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
