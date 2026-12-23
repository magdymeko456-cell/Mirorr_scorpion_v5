import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mirror_scorpion_v4/core/media/local_media_editor_service.dart';

void main() {
  test('pubspec uses the maintained FFmpeg Flutter fork', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();

    expect(
      pubspec,
      contains('ffmpeg_kit_flutter_new_min: ^3.7.2'),
    );
  });

  test('audio and video editing source stays device-local', () {
    final source = File(
      'lib/core/media/local_media_editor_service.dart',
    ).readAsStringSync();
    final videoSource = source.substring(
      source.indexOf('Future<LocalMediaEditResult> createStoryVideo'),
    );

    expect(source, contains('FFmpegKit.executeWithArguments'));
    expect(source, contains('FFprobeKit.getMediaInformation'));
    expect(videoSource, contains('zoompan'));
    expect(videoSource, contains("'-shortest'"));
    expect(videoSource, isNot(contains("'-stream_loop'")));
    expect(source, contains('mirror_scorpion/media_editor'));
    expect(source, isNot(contains('api_key')));
  });
}
