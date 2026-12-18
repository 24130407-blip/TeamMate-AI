import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../core/workspace.dart';
import '../files/attachments.dart';
import 'task_report.dart';

class ReportExport extends StatelessWidget {
  const ReportExport({
    super.key,
    required this.report,
    required this.teamId,
    required this.allowShare,
  });
  final Data report;
  final String teamId;
  final bool allowShare;
  @override
  Widget build(BuildContext context) {
    final text = label(report['content']);
    return Wrap(
      spacing: 6,
      children: [
        TextButton.icon(
          icon: const Icon(Icons.copy),
          label: const Text('Sao chép'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Đã sao chép báo cáo.')),
              );
            }
          },
        ),
        TextButton.icon(
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: const Text('Lưu PDF'),
          onPressed: () => perform(context, () async {
            final doc = pw.Document();
            final font = pw.Font.ttf(
              await rootBundle.load('assets/fonts/BeVietnamPro-Regular.ttf'),
            );
            final bold = pw.Font.ttf(
              await rootBundle.load('assets/fonts/BeVietnamPro-Bold.ttf'),
            );
            doc.addPage(
              pw.MultiPage(
                theme: pw.ThemeData.withFont(base: font, bold: bold),
                build: (_) => [
                  pw.Header(level: 0, text: 'TeamMate AI · Báo cáo tiến độ'),
                  pw.Text(dateLabel(report['createdAt'])),
                  pw.SizedBox(height: 20),
                  for (final line in text.split('\n')) pw.Paragraph(text: line),
                ],
              ),
            );
            await filesChannel.invokeMethod('save', {
              'name': 'Bao-cao-TeamMate.pdf',
              'bytes': await doc.save(),
            });
          }),
        ),
        if (allowShare)
          TextButton.icon(
            icon: const Icon(Icons.forum_outlined),
            label: const Text('Chia sẻ vào chat'),
            onPressed: () async {
              if (!await confirmAction(
                    context,
                    'Chia sẻ với thành viên dự án?',
                    text,
                    'Chia sẻ',
                  ) ||
                  !context.mounted) {
                return;
              }
              await perform(context, () async {
                await context.read<WorkspaceRepository>().call('postReport', {
                  'teamId': teamId,
                  'projectId': report['projectId'],
                  'reportId': report['id'],
                });
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Đã đăng vào chat cho thành viên dự án.'),
                    ),
                  );
                }
              });
            },
          ),
      ],
    );
  }
}
