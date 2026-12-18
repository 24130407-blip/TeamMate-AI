import 'package:material_ui/material_ui.dart';

import 'workspace.dart';
import 'avatar_upload.dart';
import '../design/theme.dart';
import 'live.dart';

Future<void> perform(BuildContext context, Future<void> Function() work) async {
  try {
    await work();
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(errorLabel(error))));
    }
  }
}

class Loaded extends StatefulWidget {
  const Loaded({
    super.key,
    required this.fetch,
    required this.builder,
    this.watch = const [],
  });
  final List<String> watch;
  final Future<Data> Function() fetch;
  final Widget Function(Data, VoidCallback) builder;
  @override
  State<Loaded> createState() => _LoadedState();
}

class _LoadedState extends State<Loaded> {
  late Future<Data> pending = widget.fetch();
  void reload() {
    if (!mounted) return;
    final request = widget.fetch();
    setState(() {
      pending = request;
    });
  }

  @override
  Widget build(BuildContext context) => Live(
    paths: widget.watch,
    refresh: reload,
    child: FutureBuilder<Data>(
      future: pending,
      builder: (context, snapshot) {
        if (!snapshot.hasData &&
            snapshot.connectionState == ConnectionState.waiting) {
          return const Skeleton();
        }
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      errorLabel(snapshot.error!),
                      textAlign: TextAlign.center,
                    ),
                    TextButton(onPressed: reload, child: const Text('Thử lại')),
                  ],
                ),
              ),
            ),
          );
        }
        return widget.builder(snapshot.data ?? {}, reload);
      },
    ),
  );
}

class Section extends StatelessWidget {
  const Section(this.title, {super.key, this.action});
  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        ?action,
      ],
    ),
  );
}

class Empty extends StatelessWidget {
  const Empty(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(padding: const EdgeInsets.all(18), child: Text(message)),
  );
}

class Avatar extends StatelessWidget {
  const Avatar(this.name, this.url, {super.key});
  final String name;
  final String url;
  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme;
    final uri = Uri.tryParse(url);
    final canLoad =
        uri != null &&
        uri.host == '10.0.2.2' &&
        uri.port == 9199 &&
        uri.pathSegments.last.startsWith('avatars/');
    final img = canLoad
        ? api('avatar')
              .replace(queryParameters: {'path': uri.pathSegments.last})
              .toString()
        : '';
    return CircleAvatar(
      backgroundColor: color.primaryContainer,
      foregroundColor: color.onPrimaryContainer,
      foregroundImage: canLoad ? NetworkImage(img) : null,
      onForegroundImageError: canLoad ? (_, _) {} : null,
      child: Text(
        name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase(),
      ),
    );
  }
}

Future<Data?> fieldsDialog(
  BuildContext context,
  String title,
  List<FieldSpec> fields,
) {
  return showDialog<Data>(
    context: context,
    builder: (_) => Editor(title: title, fields: fields),
  );
}

class FieldSpec {
  const FieldSpec(
    this.key,
    this.name, {
    this.value,
    this.choices,
    this.date = false,
    this.required = false,
    this.lines = 1,
    this.many = false,
  });
  final String key;
  final String name;
  final Object? value;
  final Map<String, String>? choices;
  final bool date;
  final bool required;
  final int lines;
  final bool many;
}

class Editor extends StatefulWidget {
  const Editor({super.key, required this.title, required this.fields});
  final String title;
  final List<FieldSpec> fields;
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  final form = GlobalKey<FormState>();
  bool uploading = false;
  late final values = {
    for (final spec in widget.fields)
      spec.key: spec.many ? strings(spec.value).toSet() : spec.value,
  };

  Widget field(FieldSpec spec) {
    if (spec.key == 'avatarUrl') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (label(values[spec.key]).isNotEmpty)
            ListTile(
              leading: Avatar('Ảnh', label(values[spec.key])),
              title: const Text('Ảnh đại diện'),
              trailing: IconButton(
                icon: const Icon(Icons.clear),
                tooltip: 'Bỏ ảnh',
                onPressed: () => setState(() => values[spec.key] = ''),
              ),
            ),
          TextButton.icon(
            onPressed: uploading ? null : chooseAvatar,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: Text(uploading ? 'Đang tải ảnh…' : 'Chọn ảnh từ thiết bị'),
          ),
        ],
      );
    }
    final choices = spec.choices;
    if (spec.many && choices != null) {
      final picked = values[spec.key] as Set<String>;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(spec.name),
          Wrap(
            spacing: 6,
            children: [
              for (final option in choices.entries)
                FilterChip(
                  label: Text(option.value),
                  selected: picked.contains(option.key),
                  onSelected: (enabled) => setState(() {
                    if (enabled) {
                      picked.add(option.key);
                    } else {
                      picked.remove(option.key);
                    }
                  }),
                ),
            ],
          ),
        ],
      );
    }
    if (choices != null) {
      final value = label(values[spec.key]);
      return DropdownButtonFormField<String>(
        initialValue: choices.containsKey(value) ? value : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: spec.name),
        items: choices.entries
            .map(
              (option) => DropdownMenuItem(
                value: option.key,
                child: Text(option.value),
              ),
            )
            .toList(),
        onChanged: (value) => values[spec.key] = value,
        validator: (value) => spec.required && (value == null || value.isEmpty)
            ? 'Vui lòng chọn'
            : null,
      );
    }
    if (spec.date) {
      return OutlinedButton.icon(
        icon: const Icon(Icons.calendar_today_outlined),
        label: Text('${spec.name} · ${dateLabel(values[spec.key])}'),
        onPressed: () async {
          final current = values[spec.key];
          final picked = await showDatePicker(
            context: context,
            initialDate: current is int
                ? DateTime.fromMillisecondsSinceEpoch(current)
                : DateTime.now(),
            firstDate: DateTime(2000),
            lastDate: DateTime(2100),
          );
          if (picked != null && mounted) {
            final time = spec.key == 'deadline'
                ? DateTime(
                    picked.year,
                    picked.month,
                    picked.day,
                    23,
                    59,
                    59,
                    999,
                  )
                : picked;
            setState(() => values[spec.key] = time.millisecondsSinceEpoch);
          }
        },
      );
    }
    return TextFormField(
      initialValue: label(spec.value),
      maxLines: spec.lines,
      decoration: InputDecoration(
        labelText: spec.name,
        alignLabelWithHint: spec.lines > 1,
      ),
      onChanged: (value) => values[spec.key] = value,
      validator: (value) => spec.required && (value ?? '').trim().isEmpty
          ? 'Vui lòng nhập'
          : null,
    );
  }

  Future<void> chooseAvatar() async {
    setState(() => uploading = true);
    try {
      final url = await pickAvatar();
      if (url != null && mounted) {
        setState(() {
          values['avatarUrl'] = url;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException
                  ? error.message
                  : 'Không tải được ảnh. Vui lòng thử lại.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final spec in widget.fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: field(spec),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: uploading
            ? null
            : () {
                if (!form.currentState!.validate()) return;
                Navigator.pop(
                  context,
                  values.map(
                    (key, value) => MapEntry(
                      key,
                      value is Set<String> ? value.toList() : value,
                    ),
                  ),
                );
              },
        child: const Text('Lưu'),
      ),
    ],
  );
}
