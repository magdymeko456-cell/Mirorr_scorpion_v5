import 'package:flutter/foundation.dart';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:mirror_scorpion_v4/core/platform/android_overlay_service.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('bubble manual mode is independent of accessibility', () {
    final source = File('lib/core/platform/android_overlay_service.dart')
        .readAsStringSync();

    expect(source, contains('بوضع الإدخال اليدوي'));
    expect(source, contains('enableDirectCapture'));
    expect(source, contains('enableDrag: false'));
    expect(source, contains('inBottomDropZone'));
    expect(source, contains('inMiddleDropZone'));
  });

  test('does not attempt an overlay outside Android', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    final service = AndroidOverlayService();

    expect(service.isSupported, isFalse);
    final result = await service.showBubble();

    expect(result.state, AndroidOverlayState.unsupported);
    expect(service.isVisible, isFalse);
    service.dispose();
  });
}
