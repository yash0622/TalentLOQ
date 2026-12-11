import 'dart:js_interop';
import 'dart:js_interop_unsafe';

@JS('navigator')
external JSObject? get _navigator;

bool isLowEndHardware() {
  try {
    final nav = _navigator;
    if (nav == null) return false;
    final cores = (nav['hardwareConcurrency'] as JSNumber?)?.toDartDouble;
    if (cores != null && cores > 0 && cores <= 4) return true;
    final mem = (nav['deviceMemory'] as JSNumber?)?.toDartDouble;
    if (mem != null && mem > 0 && mem <= 4) return true;
    final conn = nav['connection'] as JSObject?;
    final saveData = (conn?['saveData'] as JSBoolean?)?.toDart;
    if (saveData == true) return true;
  } catch (_) {}
  return false;
}
