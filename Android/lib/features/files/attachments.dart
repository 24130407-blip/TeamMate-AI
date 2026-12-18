import '../ai_assistant/analysis_sheet.dart';

import 'dart:async';
import 'dart:typed_data' show BytesBuilder;
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/workspace.dart';
import '../../core/widgets.dart';

const filesChannel = MethodChannel('vn.teammate/chat_files');
const maxBytes = 20 * 1024 * 1024;
String requestId() => List.generate(
  18,
  (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();
String fileSize(int n) => n < 1024
    ? '$n B'
    : n < 1048576
    ? '${(n / 1024).toStringAsFixed(1)} KB'
    : '${(n / 1048576).toStringAsFixed(1)} MB';
bool photo(String name) =>
    RegExp(r'\.(jpe?g|png|webp)$', caseSensitive: false).hasMatch(name);
IconData fileSymbol(String name) => photo(name)
    ? Icons.image_outlined
    : switch (name.split('.').last.toLowerCase()) {
        'm4a' => Icons.graphic_eq,
        'pdf' => Icons.picture_as_pdf_outlined,
        'xlsx' || 'csv' => Icons.table_chart_outlined,
        'pptx' => Icons.slideshow_outlined,
        'docx' => Icons.article_outlined,
        _ => Icons.description_outlined,
      };

Future<Data?> pickAttachment(
  BuildContext context,
  Data scope, {
  String use = 'chat',
  bool image = false,
}) async {
  String name;
  Uint8List bytes;
  if (image) {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null) return null;
    if (await picked.length() > maxBytes) {
      throw const FormatException('Hãy chọn ảnh tối đa 20 MB.');
    }
    name = picked.name;
    bytes = await picked.readAsBytes();
  } else {
    final picked = await filesChannel.invokeMapMethod<String, Object?>('pick');
    if (picked == null) return null;
    name = picked['name'] as String;
    bytes = picked['bytes'] as Uint8List;
  }
  if (bytes.isEmpty ||
      bytes.length > maxBytes ||
      !RegExp(
        r'\.(jpg|jpeg|png|webp|pdf|docx|xlsx|pptx|csv|txt)$',
        caseSensitive: false,
      ).hasMatch(name)) {
    throw const FormatException(
      'Chọn ảnh, PDF, DOCX, XLSX, PPTX, TXT hoặc CSV tối đa 20 MB.',
    );
  }
  if (!context.mounted) return null;
  return showDialog<Data>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _Upload(name, bytes, scope, use),
  );
}

class _Upload extends StatefulWidget {
  const _Upload(this.name, this.bytes, this.scope, this.use);
  final String name, use;
  final Uint8List bytes;
  final Data scope;
  @override
  State<_Upload> createState() => _UploadState();
}

class _UploadState extends State<_Upload> {
  final caption = TextEditingController();
  final uploadId = requestId();
  UploadTask? task;
  bool waiting = false, uploaded = false;
  double percent = 0;
  String? error;
  @override
  void dispose() {
    caption.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (waiting) return;
    setState(() {
      waiting = true;
      error = null;
    });
    final repo = context.read<WorkspaceRepository>();
    StreamSubscription<TaskSnapshot>? sub;
    try {
      if (!uploaded) {
        final uid = FirebaseAuth.instance.currentUser!.uid;
        final ref = FirebaseStorage.instance.ref('incoming/$uid/$uploadId');
        task = ref.putData(
          widget.bytes,
          SettableMetadata(contentType: 'application/octet-stream'),
        );
        sub = task!.snapshotEvents.listen((event) {
          if (mounted && event.totalBytes > 0) {
            setState(() => percent = event.bytesTransferred / event.totalBytes);
          }
        }, onError: (_) {});
        await task;
        if (mounted) setState(() => uploaded = true);
      }
      final file = await repo.call('publishAttachment', {
        ...widget.scope,
        'name': widget.name,
        'uploadId': uploadId,
        'caption': caption.text,
        'use': widget.use,
      });
      if (mounted) {
        Navigator.pop(context, {
          'id': file['id'],
          'fileName': widget.name,
          'bytes': widget.bytes.length,
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          waiting = false;
          error = e is FirebaseException && e.code == 'canceled'
              ? 'Đã hủy tải lên.'
              : errorLabel(e);
        });
      }
    } finally {
      await sub?.cancel();
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !waiting,
    child: AlertDialog(
      title: Text(widget.use == 'chat' ? 'Gửi tệp vào nhóm?' : 'Đính kèm tệp'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (photo(widget.name))
              Image.memory(
                widget.bytes,
                cacheWidth: 800,
                height: 160,
                errorBuilder: (_, _, _) => const Text('Không đọc được ảnh.'),
              ),
            Text(widget.name, style: Theme.of(context).textTheme.titleMedium),
            Text(fileSize(widget.bytes.length)),
            if (widget.name.toLowerCase().endsWith('.m4a'))
              TextButton.icon(
                onPressed: waiting
                    ? null
                    : () => perform(
                        context,
                        () => playVoice(context, widget.bytes),
                      ),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Nghe lại'),
              ),
            const SizedBox(height: 12),
            if (widget.use == 'chat')
              TextField(
                enabled: !waiting,
                controller: caption,
                decoration: const InputDecoration(labelText: 'Chú thích'),
                maxLength: 1000,
                maxLines: 2,
              ),
            Text(switch (widget.use) {
              'chat' => 'Mọi thành viên nhóm có thể tải tệp này.',
              'project' => 'Dành cho thành viên dự án.',
              _ => 'Chỉ người có quyền xem nhiệm vụ.',
            }),
            if (waiting) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(value: uploaded ? null : percent),
              Text(
                uploaded ? 'Đang kiểm tra tệp…' : '${(percent * 100).round()}%',
              ),
            ],
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: waiting
              ? (uploaded ? null : () => task?.cancel())
              : () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: waiting ? null : send,
          child: Text(
            error != null
                ? 'Thử lại'
                : widget.use == 'chat'
                ? 'Gửi tệp'
                : 'Đính kèm',
          ),
        ),
      ],
    ),
  );
}

Future<Uint8List> downloadBytes(
  WorkspaceRepository repo,
  String teamId,
  Data file,
) async {
  if (file['fileId'] == null) {
    final response = await repo.call('downloadChatFile', {
      'teamId': teamId,
      'messageId': file['id'],
    });
    return base64Decode(response['bytes']);
  }
  final project = Firebase.app().options.projectId;
  const host = String.fromEnvironment(
    'EMULATOR_HOST',
    defaultValue: '10.0.2.2',
  );
  const local = bool.fromEnvironment('USE_EMULATORS', defaultValue: true);
  final root = local
      ? 'http://$host:5001/$project/us-central1'
      : 'https://us-central1-$project.cloudfunctions.net';
  final uri = Uri.parse('$root/downloadAttachment')
      .replace(queryParameters: {'fileId': file['fileId'], 'teamId': teamId});
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    request.headers.set(
      'Authorization',
      'Bearer ${await FirebaseAuth.instance.currentUser!.getIdToken()}',
    );
    final res = await request.close().timeout(const Duration(seconds: 40));
    if (res.statusCode != 200) {
      throw const FormatException(
        'Tệp đã bị thu hồi hoặc bạn không có quyền truy cập.',
      );
    }
    final buffer = BytesBuilder(copy: false);
    await for (final chunk in res.timeout(const Duration(seconds: 30))) {
      if (buffer.length + chunk.length > maxBytes) {
        throw const FormatException('Tệp quá lớn.');
      }
      buffer.add(chunk);
    }
    return buffer.takeBytes();
  } finally {
    client.close(force: true);
  }
}

class FileTile extends StatefulWidget {
  const FileTile(this.teamId, this.file, {super.key});
  final String teamId;
  final Data file;
  @override
  State<FileTile> createState() => _FileTileState();
}

class _FileTileState extends State<FileTile> {
  bool busy = false;
  Future<void> open() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final file = widget.file;
      final bytes = await downloadBytes(
        context.read<WorkspaceRepository>(),
        widget.teamId,
        file,
      );
      if (!mounted) return;
      final name = label(file['fileName']);
      final action = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (photo(name))
                  SizedBox(
                    height: 270,
                    child: InteractiveViewer(
                      child: Image.memory(
                        bytes,
                        cacheWidth: 1200,
                        errorBuilder: (_, _, _) =>
                            const Icon(Icons.broken_image_outlined),
                      ),
                    ),
                  ),
                Text(name, style: Theme.of(ctx).textTheme.titleMedium),
                if (RegExp(
                      r'\.(pdf|docx|txt|csv)$',
                      caseSensitive: false,
                    ).hasMatch(name) &&
                    (file['fileId'] != null || file['id'] != null))
                  ListTile(
                    leading: const Icon(Icons.auto_awesome_outlined),
                    title: const Text('Tóm tắt bằng Qwen3'),
                    onTap: () => Navigator.pop(ctx, 'ai'),
                  ),
                if (name.toLowerCase().endsWith('.m4a'))
                  ListTile(
                    leading: const Icon(Icons.play_arrow_rounded),
                    title: const Text('Phát tin nhắn thoại'),
                    onTap: () => Navigator.pop(ctx, 'audio'),
                  ),
                ListTile(
                  leading: const Icon(Icons.download_outlined),
                  title: const Text('Lưu về máy'),
                  onTap: () => Navigator.pop(ctx, 'save'),
                ),
                ListTile(
                  leading: const Icon(Icons.open_in_new),
                  title: const Text('Mở bằng ứng dụng khác'),
                  onTap: () => Navigator.pop(ctx, 'open'),
                ),
              ],
            ),
          ),
        ),
      );
      if (action == null) return;
      if (action == 'audio' && mounted) {
        await playVoice(context, bytes);
        return;
      }
      if (action == 'ai') {
        if (mounted) {
          await analyzePrivately(context, 'Tóm tắt tài liệu', {
            'mode': 'document',
            'teamId': widget.teamId,
            'fileId': file['fileId'] ?? file['id'],
            'legacy': file['fileId'] == null && file['kind'] == 'file',
          });
        }
        return;
      }
      final ok = await filesChannel.invokeMethod<bool>(action, {
        'name': name,
        'bytes': bytes,
        'mime': file['mime'] ?? 'text/plain',
      });
      if (ok == true && action == 'save' && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Đã lưu tệp.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              e is PlatformException
                  ? e.message ?? 'Không mở được tệp.'
                  : errorLabel(e),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final file = widget.file;
    final name = label(file['fileName']);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      leading: Icon(
        fileSymbol(name),
        color: Theme.of(context).colorScheme.primary,
      ),
      title: Text(
        name,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${name.split('.').last.toUpperCase()} · ${fileSize((file['bytes'] as num).toInt())}',
      ),
      trailing: busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.download_outlined),
      onTap: open,
    );
  }
}

class Documents extends StatefulWidget {
  const Documents(this.scope, {super.key, this.allowUpload = true});
  final Data scope;
  final bool allowUpload;
  @override
  State<Documents> createState() => _DocumentsState();
}

class _DocumentsState extends State<Documents> {
  String q = '', type = 'all', sender = '';
  DateTime? day;
  @override
  Widget build(BuildContext context) {
    final repo = context.read<WorkspaceRepository>();
    return Loaded(
      watch: ['teams/${widget.scope['teamId']}'],
      fetch: () async {
        final docs = <Data>[];
        String? before;
        do {
          final r = await repo.call('documents', {
            ...widget.scope,
            'before': ?before,
          });
          docs.addAll(rows(r['documents']));
          before = r['nextBefore'];
        } while (before != null);
        return {'docs': docs};
      },
      builder: (result, reload) {
        final all = rows(result['docs']);
        final authors = {
          for (final f in all) label(f['authorId']): label(f['author']),
        };
        final docs = all
            .where(
              (f) =>
                  label(f['fileName']).toLowerCase().contains(q) &&
                  (sender.isEmpty || sender == f['authorId']) &&
                  (day == null ||
                      dateLabel(day!.millisecondsSinceEpoch) ==
                          dateLabel(f['createdAt'])) &&
                  switch (type) {
                    'image' => photo(f['fileName']),
                    'report' => f['use'] == 'report',
                    'doc' => !photo(f['fileName']),
                    _ => true,
                  },
            )
            .toList();
        return Scaffold(
          appBar: AppBar(
            title: const Text('Tài liệu'),
            actions: [
              if (widget.allowUpload)
                IconButton(
                  tooltip: 'Thêm tệp',
                  icon: const Icon(Icons.upload_file),
                  onPressed: () => perform(context, () async {
                    await pickAttachment(
                      context,
                      widget.scope,
                      use: widget.scope['taskId'] != null
                          ? 'task'
                          : widget.scope['projectId'] != null
                          ? 'project'
                          : 'chat',
                    );
                    reload();
                  }),
                ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Tìm tên tệp',
                ),
                onChanged: (v) => setState(() => q = v.trim().toLowerCase()),
              ),
              Wrap(
                spacing: 6,
                children: [
                  for (final option in const {
                    'all': 'Tất cả',
                    'image': 'Ảnh',
                    'doc': 'Tài liệu',
                    'report': 'Báo cáo',
                  }.entries)
                    ChoiceChip(
                      label: Text(option.value),
                      selected: type == option.key,
                      onSelected: (_) => setState(() => type = option.key),
                    ),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: authors.containsKey(sender) ? sender : '',
                      items: [
                        for (final a in {'': 'Mọi người', ...authors}.entries)
                          DropdownMenuItem(
                            value: a.key,
                            child: Text(
                              a.value,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => sender = v ?? ''),
                    ),
                  ),
                  TextButton.icon(
                    icon: Icon(
                      day == null ? Icons.calendar_month : Icons.close,
                    ),
                    label: Text(
                      day == null
                          ? 'Ngày gửi'
                          : dateLabel(day!.millisecondsSinceEpoch),
                    ),
                    onPressed: () async {
                      final v = day != null
                          ? null
                          : await showDatePicker(
                              context: context,
                              firstDate: DateTime(2000),
                              lastDate: DateTime.now(),
                            );
                      if (mounted) setState(() => day = v);
                    },
                  ),
                ],
              ),
              if (docs.isEmpty) const Empty('Chưa có tệp phù hợp.'),
              for (final f in docs)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: Column(
                      children: [
                        FileTile(widget.scope['teamId'], f),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            '${f['author']} · ${dateLabel(f['createdAt'])}',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

const voiceChannel = MethodChannel('vn.teammate/voice');

Future<void> playVoice(BuildContext context, Uint8List bytes) async {
  final duration =
      await voiceChannel.invokeMethod<int>('play', {'bytes': bytes}) ?? 0;
  if (!context.mounted) {
    await voiceChannel.invokeMethod('close');
    return;
  }
  Timer? end;
  try {
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        end ??= Timer(Duration(milliseconds: duration + 250), () {
          if (ctx.mounted && ModalRoute.of(ctx)?.isCurrent == true) {
            Navigator.pop(ctx);
          }
        });
        return AlertDialog(
          title: const Text('Đang phát tin thoại'),
          content: const LinearProgressIndicator(),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Dừng'),
            ),
          ],
        );
      },
    );
  } finally {
    end?.cancel();
    await voiceChannel.invokeMethod('close');
  }
}

Future<Data?> recordVoice(BuildContext context, String teamId) async {
  final bytes = await showDialog<Uint8List>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _Recorder(),
  );
  if (bytes == null || !context.mounted) {
    return null;
  }
  return showDialog<Data>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _Upload(
      'Tin-thoai-${DateTime.now().millisecondsSinceEpoch}.m4a',
      bytes,
      {'teamId': teamId},
      'chat',
    ),
  );
}

class _Recorder extends StatefulWidget {
  const _Recorder();
  @override
  State<_Recorder> createState() => _RecorderState();
}

class _RecorderState extends State<_Recorder> {
  Timer? timer;
  int seconds = 0;
  bool waiting = false;
  String? error;
  Future<void> record() async {
    if (waiting) {
      return;
    }
    setState(() {
      waiting = true;
      error = null;
    });
    try {
      if (timer == null) {
        await voiceChannel.invokeMethod('start');
        if (!mounted) {
          await voiceChannel.invokeMethod('close');
          return;
        }
        timer = Timer.periodic(const Duration(seconds: 1), (t) {
          setState(() => seconds = t.tick);
          if (seconds >= 60) {
            record();
          }
        });
      } else {
        timer?.cancel();
        final bytes = await voiceChannel.invokeMethod<Uint8List>('finish');
        if (mounted) {
          Navigator.pop(context, bytes);
        }
      }
    } on PlatformException catch (e) {
      timer?.cancel();
      timer = null;
      seconds = 0;
      error = e.message ?? 'Không ghi âm được.';
    } finally {
      if (mounted) {
        setState(() => waiting = false);
      }
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    unawaited(voiceChannel.invokeMethod('close'));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Tin nhắn thoại'),
    content: Text(
      error ??
          (timer == null
              ? 'Ghi tối đa 60 giây. Bạn có thể nghe lại trước khi gửi.'
              : 'Đang ghi âm · $seconds / 60 giây'),
    ),
    actions: [
      TextButton(
        onPressed: waiting ? null : () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton.icon(
        onPressed: waiting || (timer != null && seconds < 1) ? null : record,
        icon: Icon(timer == null ? Icons.mic : Icons.stop),
        label: Text(timer == null ? 'Bắt đầu' : 'Dừng ghi'),
      ),
    ],
  );
}
