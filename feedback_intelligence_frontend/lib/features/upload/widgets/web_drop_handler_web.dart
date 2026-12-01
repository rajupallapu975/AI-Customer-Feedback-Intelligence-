import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

@JS('window')
external JSObject get _window;

extension type _JsEventTarget(JSObject _) implements JSObject {
  external void addEventListener(String type, JSFunction listener);
  external void removeEventListener(String type, JSFunction listener);
}

extension type _JsDragEvent(JSObject _) implements JSObject {
  external void preventDefault();
  external num get clientX;
  external num get clientY;
  external _JsDataTransfer? get dataTransfer;
}

extension type _JsDataTransfer(JSObject _) implements JSObject {
  external set dropEffect(String value);
  external _JsFileList? get files;
}

extension type _JsFileList(JSObject _) implements JSObject {
  external int get length;
  external _JsFile? item(int index);
}

extension type _JsFile(JSObject _) implements JSObject {
  external String get name;
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

class PlatformWebDropTarget extends StatefulWidget {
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
  State<PlatformWebDropTarget> createState() => _PlatformWebDropTargetState();
}

class _PlatformWebDropTargetState extends State<PlatformWebDropTarget> {
  late final JSFunction _onDragOverJs;
  late final JSFunction _onDragLeaveJs;
  late final JSFunction _onDropJs;
  bool _isHovered = false;

  @override
  void initState() {
    super.initState();
    _onDragOverJs = _handleDragOver.toJS;
    _onDragLeaveJs = _handleDragLeave.toJS;
    _onDropJs = _handleDrop.toJS;

    final target = _JsEventTarget(_window);
    target.addEventListener('dragover', _onDragOverJs);
    target.addEventListener('dragleave', _onDragLeaveJs);
    target.addEventListener('drop', _onDropJs);
  }

  @override
  void dispose() {
    final target = _JsEventTarget(_window);
    target.removeEventListener('dragover', _onDragOverJs);
    target.removeEventListener('dragleave', _onDragLeaveJs);
    target.removeEventListener('drop', _onDropJs);
    super.dispose();
  }

  bool _isPointInsideTarget(double x, double y) {
    final ctx = widget.targetKey.currentContext;
    if (ctx == null) return false;
    final renderObj = ctx.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return false;
    final origin = renderObj.localToGlobal(Offset.zero);
    final rect = origin & renderObj.size;
    return rect.contains(Offset(x, y));
  }

  void _setHovered(bool next) {
    if (_isHovered == next) return;
    _isHovered = next;
    widget.onDragStateChanged(next);
  }

  void _handleDragOver(JSObject rawEvent) {
    final event = _JsDragEvent(rawEvent);
    event.preventDefault();
    if (!widget.enabled) {
      _setHovered(false);
      return;
    }
    final inside = _isPointInsideTarget(
      event.clientX.toDouble(),
      event.clientY.toDouble(),
    );
    event.dataTransfer?.dropEffect = inside ? 'copy' : 'none';
    _setHovered(inside);
  }

  void _handleDragLeave(JSObject rawEvent) {
    final event = _JsDragEvent(rawEvent);
    final x = event.clientX.toDouble();
    final y = event.clientY.toDouble();
    if (x <= 0 || y <= 0 || !_isPointInsideTarget(x, y)) {
      _setHovered(false);
    }
  }

  void _handleDrop(JSObject rawEvent) {
    final event = _JsDragEvent(rawEvent);
    event.preventDefault();
    final inside = widget.enabled &&
        _isPointInsideTarget(
          event.clientX.toDouble(),
          event.clientY.toDouble(),
        );
    _setHovered(false);
    if (!inside) return;

    final files = event.dataTransfer?.files;
    if (files == null || files.length <= 0) return;
    final file = files.item(0);
    if (file == null) return;
    _readAndEmit(file);
  }

  Future<void> _readAndEmit(_JsFile file) async {
    final jsBuf = await file.arrayBuffer().toDart;
    final bytes = jsBuf.toDart.asUint8List();
    if (!mounted) return;
    widget.onFileDropped(file.name, bytes);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
