import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'web_drop_handler_stub.dart'
    if (dart.library.js_interop) 'web_drop_handler_web.dart';

typedef DroppedFileCallback = void Function(String filename, Uint8List bytes);

/// Attaches browser drag-and-drop listeners scoped to [targetKey]'s bounds on web,
/// and acts as a zero-overhead pass-through on non-web platforms.
class WebDropTarget extends StatelessWidget {
  const WebDropTarget({
    super.key,
    required this.targetKey,
    required this.enabled,
    required this.onDragStateChanged,
    required this.onFileDropped,
    required this.child,
  });

  final GlobalKey targetKey;
  final bool enabled;
  final ValueChanged<bool> onDragStateChanged;
  final DroppedFileCallback onFileDropped;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PlatformWebDropTarget(
      targetKey: targetKey,
      enabled: enabled,
      onDragStateChanged: onDragStateChanged,
      onFileDropped: onFileDropped,
      child: child,
    );
  }
}
