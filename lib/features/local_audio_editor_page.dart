import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/media/local_media_editor_service.dart';

class LocalAudioEditorPage extends StatefulWidget {
  const LocalAudioEditorPage({super.key});

  @override
  State<LocalAudioEditorPage> createState() => _LocalAudioEditorPageState();
}

class _LocalAudioEditorPageState extends State<LocalAudioEditorPage> {
  final LocalMediaEditorService _editor = const LocalMediaEditorService();
  String? _voicePath;
  String? _musicPath;
  String? _outputPath;
  double? _duration;
  RangeValues _trimRange = const RangeValues(0, 1);
  double _voiceVolume = 1;
  double _musicVolume = 0.18;
  bool _busy = false;

  Future<String?> _pickAudio() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      allowMultiple: false,
    );
    return result?.files.single.path;
  }

  Future<void> _selectVoice() async {
    final path = await _pickAudio();
    if (path == null) return;
    setState(() => _busy = true);
    final duration = await _editor.mediaDurationSeconds(path);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _voicePath = path;
      _duration = duration;
      _trimRange = RangeValues(0, duration ?? 1);
      _outputPath = null;
    });
    if (duration == null) _showMessage('تعذر قراءة مدة الملف الصوتي.');
  }

  Future<void> _selectMusic() async {
    final path = await _pickAudio();
    if (path == null) return;
    setState(() {
      _musicPath = path;
      _outputPath = null;
    });
  }

  Future<void> _export() async {
    final voicePath = _voicePath;
    final duration = _duration;
    if (voicePath == null || duration == null) {
      _showMessage('اختر ملفاً صوتياً صالحاً أولاً.');
      return;
    }
    setState(() => _busy = true);
    final trimmed = await _editor.trimAndFadeAudio(
      inputPath: voicePath,
      startSeconds: _trimRange.start,
      endSeconds: _trimRange.end,
    );
    if (!mounted) return;
    if (!trimmed.isSuccess || trimmed.outputPath == null) {
      setState(() => _busy = false);
      _showMessage(trimmed.message);
      return;
    }

    var outputPath = trimmed.outputPath!;
    final musicPath = _musicPath;
    if (musicPath != null) {
      final mixed = await _editor.mixAudioTracks(
        voicePath: outputPath,
        musicPath: musicPath,
        voiceVolume: _voiceVolume,
        musicVolume: _musicVolume,
      );
      if (!mounted) return;
      if (!mixed.isSuccess || mixed.outputPath == null) {
        setState(() => _busy = false);
        _showMessage(mixed.message);
        return;
      }
      outputPath = mixed.outputPath!;
    }
    setState(() {
      _busy = false;
      _outputPath = outputPath;
    });
    _showMessage('تم تجهيز المقطع وحفظه مؤقتاً على الجهاز.');
  }

  Future<void> _shareOutput() async {
    final path = _outputPath;
    if (path == null || !await File(path).exists()) {
      _showMessage('أنشئ المقطع قبل مشاركته.');
      return;
    }
    await Share.shareXFiles(<XFile>[XFile(path, mimeType: 'audio/mp4')]);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final duration = _duration;
    return Scaffold(
      appBar: AppBar(title: const Text('محرر الصوت المحلي')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: <Widget>[
          const Text(
            'قص الصوت، أضف موسيقى خلفية اختيارية، ثم صدّر المقطع وشاركه. '
            'المعالجة تتم على الجهاز.',
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _busy ? null : _selectVoice,
            icon: const Icon(Icons.audio_file_outlined),
            label: Text(_voicePath == null ? 'اختيار ملف الصوت' : 'تغيير ملف الصوت'),
          ),
          if (_voicePath != null) ...<Widget>[
            const SizedBox(height: 8),
            Text('الملف: ${_voicePath!.split(Platform.pathSeparator).last}'),
          ],
          if (duration != null && duration > 0) ...<Widget>[
            const SizedBox(height: 20),
            Text(
              'نطاق المقطع: ${_trimRange.start.toStringAsFixed(1)} – '
              '${_trimRange.end.toStringAsFixed(1)} ثانية من '
              '${duration.toStringAsFixed(1)} ثانية',
            ),
            RangeSlider(
              values: _trimRange,
              min: 0,
              max: duration,
              divisions: duration >= 2 ? duration.floor() : null,
              labels: RangeLabels(
                '${_trimRange.start.toStringAsFixed(1)}ث',
                '${_trimRange.end.toStringAsFixed(1)}ث',
              ),
              onChanged: _busy
                  ? null
                  : (range) => setState(() {
                        _trimRange = range;
                        _outputPath = null;
                      }),
            ),
          ],
          const Divider(height: 32),
          OutlinedButton.icon(
            onPressed: _busy ? null : _selectMusic,
            icon: const Icon(Icons.library_music_outlined),
            label: Text(
              _musicPath == null
                  ? 'إضافة موسيقى خلفية اختيارية'
                  : 'تغيير الموسيقى الخلفية',
            ),
          ),
          if (_musicPath != null) ...<Widget>[
            const SizedBox(height: 8),
            Text('الموسيقى: ${_musicPath!.split(Platform.pathSeparator).last}'),
            _VolumeSlider(
              label: 'مستوى صوت السرد',
              value: _voiceVolume,
              onChanged: (value) => setState(() {
                _voiceVolume = value;
                _outputPath = null;
              }),
            ),
            _VolumeSlider(
              label: 'مستوى الموسيقى',
              value: _musicVolume,
              onChanged: (value) => setState(() {
                _musicVolume = value;
                _outputPath = null;
              }),
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _busy ? null : _export,
            icon: const Icon(Icons.auto_awesome_outlined),
            label: const Text('قص ومزج وتصدير'),
          ),
          if (_busy) ...<Widget>[
            const SizedBox(height: 12),
            const Center(child: CircularProgressIndicator()),
          ],
          if (_outputPath != null) ...<Widget>[
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: _shareOutput,
              icon: const Icon(Icons.share_outlined),
              label: const Text('مشاركة الملف الصوتي'),
            ),
          ],
        ],
      ),
    );
  }
}

class _VolumeSlider extends StatelessWidget {
  const _VolumeSlider({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('$label: ${(value * 100).round()}%'),
          Slider(
            value: value,
            min: 0,
            max: 1,
            divisions: 20,
            onChanged: onChanged,
          ),
        ],
      );
}
