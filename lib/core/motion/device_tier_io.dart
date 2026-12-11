import 'dart:io' show Platform;

bool isLowEndHardware() {
  try {
    return Platform.numberOfProcessors > 0 && Platform.numberOfProcessors <= 2;
  } catch (_) {
    return false;
  }
}
