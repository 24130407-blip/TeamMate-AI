import 'dart:async';

import 'platform.dart';

import 'package:material_ui/material_ui.dart';

/// The shared gateway rechecks team and project access on every refresh.
class Live extends StatefulWidget {
  const Live({
    super.key,
    required this.paths,
    required this.refresh,
    required this.child,
  });
  final List<String> paths;
  final VoidCallback refresh;
  final Widget child;
  @override
  State<Live> createState() => _LiveState();
}

class _LiveState extends State<Live> with WidgetsBindingObserver {
  Timer? debounce;
  Timer? retry;
  void update() {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 220), () {
      if (mounted) widget.refresh();
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    listen();
  }

  @override
  void didUpdateWidget(Live oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.paths.join() != widget.paths.join()) listen();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      listen();
      update();
    }
  }

  void listen() {
    retry?.cancel();
    if (widget.paths.isEmpty) return;
    retry = Timer.periodic(
      Duration(
        seconds: widget.paths.any((e) => e.startsWith('teams/')) ? 4 : 8,
      ),
      (_) {
        if (pageVisible && ModalRoute.of(context)?.isCurrent == true) {
          update();
        }
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    debounce?.cancel();
    retry?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
