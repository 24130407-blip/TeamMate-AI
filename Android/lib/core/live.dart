import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

/// Streams contain no chat text. After each change Functions rechecks the user's current rights.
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
  final subscriptions = <StreamSubscription<dynamic>>[];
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
    for (final sub in subscriptions) {
      sub.cancel();
    }
    subscriptions.clear();
    retry?.cancel();
    retry = null;
    if (widget.paths.isEmpty || Firebase.apps.isEmpty) return;
    for (final path in widget.paths.toSet()) {
      var seen = false;
      subscriptions.add(
        FirebaseFirestore.instance
            .doc('$path/live/changes')
            .snapshots(includeMetadataChanges: true)
            .listen(
              (snap) {
                if (snap.metadata.isFromCache) return;
                if (seen || snap.exists) update();
                seen = true;
              },
              onError: (Object e) {
                update();
                retry ??= Timer.periodic(
                  const Duration(seconds: 12),
                  (_) => update(),
                );
              },
            ),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final sub in subscriptions) {
      sub.cancel();
    }
    debounce?.cancel();
    retry?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
