import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/workspace.dart';

Future<void> analyzePrivately(
  BuildContext context,
  String title,
  Data input,
) async {
  final repository = context.read<WorkspaceRepository>();
  final String note = switch (input['mode']) {
    'reviewReport' => 'Qwen3 chỉ đọc mô tả và nội dung báo cáo. Hãy tự kiểm tra minh chứng trước khi quyết định.',
    'document' => 'Tóm tắt tối đa 6.400 ký tự đầu, tối đa 16 trang PDF có chữ. Không đọc ảnh quét.',
    _ => 'Xét tối đa 10 việc trễ, sắp đến hạn hoặc lâu chưa cập nhật. Đề xuất không thay đổi người phụ trách.',
  };
  Future<Data>? response;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.auto_awesome,
                    color: Theme.of(ctx).colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(note),
              const SizedBox(height: 8),
              Text(
                'Xử lý trên máy tính · Chỉ bạn thấy',
                style: Theme.of(ctx).textTheme.labelMedium,
              ),
              const Divider(height: 28),
              if (response == null)
                FilledButton.icon(
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Phân tích với Qwen3'),
                  onPressed: () => setSheet(() {
                    response = repository.ask(input);
                  }),
                )
              else
                FutureBuilder<Data>(
                  future: response,
                  builder: (ctx, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Column(
                        children: [
                          LinearProgressIndicator(),
                          SizedBox(height: 14),
                          Text('Đang phân tích…'),
                        ],
                      );
                    }
                    if (snap.hasError) {
                      return Column(
                        children: [
                          Text(errorLabel(snap.error!)),
                          TextButton(
                            onPressed: () => setSheet(() {
                              response = repository.ask(input);
                            }),
                            child: const Text('Thử lại'),
                          ),
                        ],
                      );
                    }
                    final answer = snap.data!;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          answer['engine'] == 'qwen3'
                              ? 'Qwen3 ${answer['size']}'
                              : 'Thống kê cơ bản',
                          style: Theme.of(ctx).textTheme.labelLarge?.copyWith(
                            color: Theme.of(ctx).colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        SelectableText(
                          label(answer['content']),
                          style: const TextStyle(height: 1.5),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Đóng'),
                          ),
                        ),
                      ],
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
