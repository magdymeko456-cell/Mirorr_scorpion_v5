import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirror_scorpion_v4/core/media/local_media_editor_service.dart';

void main() {
  test('story video duration stays within the free local contract', () {
    expect(LocalMediaEditorService.minStoryVideoSeconds, 600);
    expect(LocalMediaEditorService.maxStoryVideoSeconds, 900);
  });

  test('pubspec uses the maintained FFmpeg Flutter fork', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();

    expect(
      pubspec,
      contains('ffmpeg_kit_flutter_new_min: ^5.0.0'),
    );
  });

  test('audio and video editing source stays device-local', () {
    final source = File(
      'lib/core/media/local_media_editor_service.dart',
    ).readAsStringSync();

    expect(source, contains('FFmpegKit.executeWithArguments'));
    expect(source, contains('mirror_scorpion/media_editor'));
    expect(source, isNot(contains('api_key')));
  });
}
