import 'dart:typed_data';

import 'package:flutter/widgets.dart';

class PlatformWebDropTarget extends StatelessWidget {
  const PlatformWebDropTarget({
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
  final void Function(String filename, Uint8List bytes) onFileDropped;
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
