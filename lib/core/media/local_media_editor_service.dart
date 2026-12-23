import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min/return_code.dart';
import 'package:path_provider/path_provider.dart';

class LocalMediaEditResult {
  const LocalMediaEditResult._({
    required this.isSuccess,
    required this.message,
    this.outputPath,
  });

  const LocalMediaEditResult.success({
    required String outputPath,
    required String message,
  }) : this._(
          isSuccess: true,
          message: message,
          outputPath: outputPath,
        );

  const LocalMediaEditResult.failure(String message)
      : this._(
          isSuccess: false,
          message: message,
          outputPath: null,
        );

  final bool isSuccess;
  final String message;
  final String? outputPath;
}

/// محرر صوت وفيديو محلي مفتوح المصدر عبر FFmpeg 9.1.
/// لا يرسل النص أو الملفات إلى مزود سحابي ولا ينشئ مفتاحاً للاستخدام الخارجي.
class LocalMediaEditorService {
  const LocalMediaEditorService();

  Future<double?> mediaDurationSeconds(String path) async {
    if (!await File(path).exists()) return null;
    try {
      final session = await FFprobeKit.getMediaInformation(path);
      final value = double.tryParse(
        session.getMediaInformation()?.getDuration() ?? '',
      );
      return value != null && value.isFinite && value > 0 ? value : null;
    } catch (_) {
      return null;
    }
  }

  Future<LocalMediaEditResult> trimAndFadeAudio({
    required String inputPath,
    required double startSeconds,
    required double endSeconds,
    double fadeInSeconds = 0.6,
    double fadeOutSeconds = 1.2,
  }) async {
    final input = File(inputPath);
    if (!await input.exists()) {
      return const LocalMediaEditResult.failure('ملف الصوت غير موجود.');
    }
    if (startSeconds < 0 ||
        endSeconds <= startSeconds ||
        endSeconds - startSeconds < 0.1) {
      return const LocalMediaEditResult.failure('نطاق القص غير صالح.');
    }
    final sourceDuration = await mediaDurationSeconds(input.path);
    if (sourceDuration == null) {
      return const LocalMediaEditResult.failure(
        'تعذر قراءة مدة الملف الصوتي أو لا يحتوي على مسار صوت.',
      );
    }
    if (endSeconds > sourceDuration) {
      return LocalMediaEditResult.failure(
        'نهاية القص تتجاوز مدة الملف (${sourceDuration.toStringAsFixed(1)} ثانية).',
      );
    }

    final duration = endSeconds - startSeconds;
    final output = await _temporaryOutput('mirror-audio-${DateTime.now().millisecondsSinceEpoch}.m4a');
    final safeFadeIn = fadeInSeconds.clamp(0, duration).toDouble();
    final safeFadeOut = fadeOutSeconds.clamp(0, duration).toDouble();
    final fadeOutStart = (duration - safeFadeOut).clamp(0, duration).toDouble();
    final session = await FFmpegKit.executeWithArguments(<String>[
      '-y',
      '-i',
      input.path,
      '-af',
      'atrim=start=${startSeconds.toStringAsFixed(3)}:end=${endSeconds.toStringAsFixed(3)},asetpts=PTS-STARTPTS,'
          'afade=t=in:ss=0:d=${safeFadeIn.toStringAsFixed(3)},'
          'afade=t=out:st=${fadeOutStart.toStringAsFixed(3)}:d=${safeFadeOut.toStringAsFixed(3)}',
      '-c:a',
      'aac',
      '-b:a',
      '192k',
      output.path,
    ]);
    final code = await session.getReturnCode();
    if (!ReturnCode.isSuccess(code)) {
      await _deleteIfExists(output);
      return const LocalMediaEditResult.failure('تعذر قص الصوت أو تطبيق التلاشي.');
    }
    return LocalMediaEditResult.success(
      outputPath: output.path,
      message: 'تم قص الصوت وحفظه محلياً.',
    );
  }

  Future<LocalMediaEditResult> mixAudioTracks({
    required String voicePath,
    required String musicPath,
    double voiceVolume = 1.0,
    double musicVolume = 0.18,
  }) async {
    final voice = File(voicePath);
    final music = File(musicPath);
    if (!await voice.exists()) {
      return const LocalMediaEditResult.failure('ملف صوت السرد غير موجود.');
    }
    if (!await music.exists()) {
      return const LocalMediaEditResult.failure('ملف الموسيقى غير موجود.');
    }
    if (voiceVolume < 0 || voiceVolume > 4 || musicVolume < 0 || musicVolume > 4) {
      return const LocalMediaEditResult.failure('قيمة مستوى الصوت خارج النطاق المسموح.');
    }

    final output = await _temporaryOutput('mirror-mix-${DateTime.now().millisecondsSinceEpoch}.m4a');
    final session = await FFmpegKit.executeWithArguments(<String>[
      '-y',
      '-i',
      voice.path,
      '-stream_loop',
      '-1',
      '-i',
      music.path,
      '-filter_complex',
      '[0:a]volume=${voiceVolume.toStringAsFixed(2)}[voice];'
          '[1:a]volume=${musicVolume.toStringAsFixed(2)}[music];'
          '[voice][music]amix=inputs=2:duration=first:dropout_transition=2,'
          'afade=t=in:ss=0:d=0.8',
      '-c:a',
      'aac',
      '-b:a',
      '192k',
      '-shortest',
      output.path,
    ]);
    final code = await session.getReturnCode();
    if (!ReturnCode.isSuccess(code)) {
      await _deleteIfExists(output);
      return const LocalMediaEditResult.failure('تعذر مزج الصوت والموسيقى.');
    }
    return LocalMediaEditResult.success(
      outputPath: output.path,
      message: 'تم مزج الصوت والموسيقى محلياً.',
    );
  }

  Future<LocalMediaEditResult> createStoryVideo({
    required String imagePath,
    required String audioPath,
  }) async {
    final image = File(imagePath);
    final audio = File(audioPath);
    if (!await image.exists()) {
      return const LocalMediaEditResult.failure('صورة خلفية القصة غير موجودة.');
    }
    if (!await audio.exists()) {
      return const LocalMediaEditResult.failure('ملف السرد الصوتي غير موجود.');
    }
    final audioDuration = await mediaDurationSeconds(audio.path);
    if (audioDuration == null) {
      return const LocalMediaEditResult.failure(
        'تعذر قراءة مدة السرد الصوتي أو لا يحتوي على مسار صوت.',
      );
    }

    final output = await _temporaryOutput('mirror-story-${DateTime.now().millisecondsSinceEpoch}.mp4');
    final session = await FFmpegKit.executeWithArguments(<String>[
      '-y',
      '-loop',
      '1',
      '-i',
      image.path,
      '-i',
      audio.path,
      '-vf',
      'scale=1920:1080:force_original_aspect_ratio=increase,'
          'crop=1920:1080,'
          "zoompan=z='min(zoom+0.00035,1.12)':"
          "x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':"
          'd=1:s=1280x720:fps=25,'
          'format=yuv420p,'
          'fade=t=in:st=0:d=0.8,'
          'fade=t=out:st=${(audioDuration - 1).clamp(0, audioDuration).toStringAsFixed(3)}:d=1',
      '-c:v',
      'mpeg4',
      '-q:v',
      '4',
      '-c:a',
      'aac',
      '-b:a',
      '192k',
      '-movflags',
      '+faststart',
      '-shortest',
      output.path,
    ]);
    final code = await session.getReturnCode();
    if (!ReturnCode.isSuccess(code)) {
      await _deleteIfExists(output);
      return const LocalMediaEditResult.failure('تعذر إنشاء فيديو القصة محلياً.');
    }
    return LocalMediaEditResult.success(
      outputPath: output.path,
      message: 'تم إنشاء فيديو القصة محلياً من الصورة والصوت.',
    );
  }

  Future<File> _temporaryOutput(String name) async {
    final directory = await getTemporaryDirectory();
    final mediaDirectory = Directory('${directory.path}/mirror_scorpion/media_editor');
    if (!await mediaDirectory.exists()) {
      await mediaDirectory.create(recursive: true);
    }
    return File('${mediaDirectory.path}/$name');
  }

  Future<void> _deleteIfExists(File file) async {
    if (await file.exists()) {
      await file.delete();
    }
  }
}
