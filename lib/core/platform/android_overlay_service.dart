import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';

import '../mlkit/on_device_translation_service.dart';
import '../translation/translation_engine.dart';

enum AndroidOverlayState {
  started,
  stopped,
  unsupported,
  permissionDenied,
  failed,
}

class AndroidOverlayResult {
  const AndroidOverlayResult(this.state, this.message);

  final AndroidOverlayState state;
  final String message;

  bool get isStarted => state == AndroidOverlayState.started;
}

/// طبقة Android فقط لفقاعة ظاهرة يطلبها المستخدم صراحة. القراءة المباشرة
/// للنصوص لا تعمل إلا عبر Accessibility opt-in وقائمة تطبيقات مسموحة؛ لا
/// نستخدم Notification Listener ولا نقرأ التطبيقات خارج القائمة.
class AndroidOverlayService extends ChangeNotifier {
  static const _directTranslationChannel = MethodChannel(
    'mirror_scorpion/direct_translation',
  );
  bool _isVisible = false;
  StreamSubscription<dynamic>? _overlayEvents;

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get isVisible => _isVisible;

  Future<void> initialize() async {
    if (!isSupported) return;
    _overlayEvents ??= FlutterOverlayWindow.overlayListener.listen((event) {
      if (event is Map && event['event'] == 'closed') {
        _setVisible(false);
        unawaited(_directTranslationChannel.invokeMethod<void>('disableDirectCapture'));
      }
    });
    await refreshStatus();
  }

  Future<void> refreshStatus() async {
    if (!isSupported) {
      _setVisible(false);
      return;
    }
    try {
      _setVisible(await FlutterOverlayWindow.isActive());
    } catch (_) {
      _setVisible(false);
    }
  }

  Future<AndroidOverlayResult> showBubble() async {
    if (!isSupported) {
      return const AndroidOverlayResult(
        AndroidOverlayState.unsupported,
        'الفقاعة فوق التطبيقات متاحة على Android فقط.',
      );
    }
    try {
      final accessibilityEnabled =
          await _directTranslationChannel.invokeMethod<bool>('isAccessibilityEnabled') ?? false;
      final allowed = await _directTranslationChannel.invokeMethod<List<dynamic>>(
        'getAllowedPackages',
      );
      var permitted = await FlutterOverlayWindow.isPermissionGranted();
      if (!permitted) {
        permitted = await FlutterOverlayWindow.requestPermission() ?? false;
      }
      if (!permitted) {
        return const AndroidOverlayResult(
          AndroidOverlayState.permissionDenied,
          'لم يُمنح إذن الظهور فوق التطبيقات؛ لم تبدأ الفقاعة.',
        );
      }
      if (!await FlutterOverlayWindow.isActive()) {
        await FlutterOverlayWindow.showOverlay(
          height: 76,
          width: 76,
          alignment: OverlayAlignment.centerRight,
          enableDrag: false,
          flag: OverlayFlag.focusPointer,
          positionGravity: PositionGravity.auto,
          startPosition: OverlayPosition(0, 156),
          overlayTitle: 'Mirror Scorpion',
          overlayContent: 'فقاعة ترجمة محلية يفعّلها المستخدم',
        );
      }
      await refreshStatus();
      if (!_isVisible) {
        return const AndroidOverlayResult(
          AndroidOverlayState.failed,
          'لم تبدأ الفقاعة رغم منح الإذن. أعد فتح التطبيق وحاول مرة أخرى.',
        );
      }
      if (accessibilityEnabled &&
          allowed != null &&
          allowed.whereType<String>().isNotEmpty) {
        try {
          await _directTranslationChannel.invokeMethod<void>(
            'setTargetLanguage',
            PlatformDispatcher.instance.locale.languageCode,
          );
          await _directTranslationChannel.invokeMethod<void>('enableDirectCapture');
          return const AndroidOverlayResult(
            AndroidOverlayState.started,
            'ظهرت الفقاعة مع الترجمة المباشرة للتطبيقات المسموحة.',
          );
        } catch (_) {
          await _directTranslationChannel.invokeMethod<void>('disableDirectCapture');
        }
      }
      return const AndroidOverlayResult(
        AndroidOverlayState.started,
        'ظهرت الفقاعة بوضع الإدخال اليدوي. فعّل إمكانية الوصول واختر التطبيقات فقط إذا أردت الترجمة المباشرة.',
      );
    } catch (_) {
      return const AndroidOverlayResult(
        AndroidOverlayState.failed,
        'تعذر بدء الفقاعة. تحقق من إذن الظهور فوق التطبيقات ثم أعد المحاولة.',
      );
    }
  }

  Future<AndroidOverlayResult> closeBubble() async {
    if (!isSupported) {
      return const AndroidOverlayResult(
        AndroidOverlayState.unsupported,
        'الفقاعة فوق التطبيقات متاحة على Android فقط.',
      );
    }
    try {
      await _directTranslationChannel.invokeMethod<void>('disableDirectCapture');
      await FlutterOverlayWindow.closeOverlay();
      _setVisible(false);
      return const AndroidOverlayResult(
        AndroidOverlayState.stopped,
        'تم إيقاف الفقاعة وإزالة إشعار foreground.',
      );
    } catch (_) {
      return const AndroidOverlayResult(
        AndroidOverlayState.failed,
        'تعذر إيقاف الفقاعة من هذه الجلسة. أوقفها من الإشعار أو أعد فتح التطبيق.',
      );
    }
  }

  void _setVisible(bool visible) {
    if (_isVisible == visible) return;
    _isVisible = visible;
    notifyListeners();
  }

  @override
  void dispose() {
    _overlayEvents?.cancel();
    super.dispose();
  }
}

class MirrorScorpionOverlayApp extends StatelessWidget {
  const MirrorScorpionOverlayApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark(useMaterial3: true),
      home: const _MirrorScorpionOverlayScreen(),
    );
  }
}

class _MirrorScorpionOverlayScreen extends StatefulWidget {
  const _MirrorScorpionOverlayScreen();

  @override
  State<_MirrorScorpionOverlayScreen> createState() =>
      _MirrorScorpionOverlayScreenState();
}

class _MirrorScorpionOverlayScreenState
    extends State<_MirrorScorpionOverlayScreen> {
  static const _overlayLanguages = <String, String>{
    'ar': 'العربية',
    'en': 'English',
    'hi': 'हिन्दी',
    'fr': 'Français',
    'es': 'Español',
    'de': 'Deutsch',
    'tr': 'Türkçe',
    'ur': 'اردو',
    'ru': 'Русский',
    'zh': '中文',
  };
  String? _selectedFrom;
  String? _selectedTo;

  static const _clipboardBridge = MethodChannel(
    'mirror_scorpion/overlay_clipboard',
  );
  final _input = TextEditingController();
  final _translationService = const MlKitTranslationEngine();
  bool _expanded = false;
  bool _isTranslating = false;
  String? _translatedText;
  String? _notice;
  Timer? _directPoller;
  int _lastDirectGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_initializeBubblePosition());
    _directPoller = Timer.periodic(const Duration(milliseconds: 350), (_) {
      unawaited(_readDirectText());
    });
  }

  Future<void> _initializeBubblePosition() async {
    final metrics = _physicalScreenMetrics();
    if (metrics == null) return;
    final (screenW, screenH, dpr) = metrics;
    final bubbleSize = _kBubbleSize * dpr;
    _bubbleLeft = (screenW - bubbleSize - (16 * dpr)).clamp(
      0,
      screenW,
    ).toDouble();
    _bubbleTop = (screenH * 0.12).round().toDouble();
  }

  @override
  void dispose() {
    _directPoller?.cancel();
    _input.dispose();
    super.dispose();
  }

  Future<void> _expand() async {
    try {
      await FlutterOverlayWindow.updateFlag(OverlayFlag.focusPointer);
    } catch (_) {}
    try {
      await FlutterOverlayWindow.resizeOverlay(344, 350, false);
    } catch (_) {
      // Keep the Flutter panel usable even if a vendor ROM rejects one
      // window-layout update. The translation action remains available.
    }
    if (mounted) setState(() => _expanded = true);
    unawaited(_centerExpandedPanel());
  }

  Future<void> _collapse() async {
    try {
      await FlutterOverlayWindow.updateFlag(OverlayFlag.focusPointer);
    } catch (_) {}
    try {
      await FlutterOverlayWindow.resizeOverlay(84, 84, true);
    } catch (_) {
      // State is still collapsed locally; a later resize can recover it.
    }
    if (mounted) {
      setState(() {
        _expanded = false;
        _notice = null;
        _translatedText = null;
        _input.clear();
      });
    }

    unawaited(_restoreBubbleCorner());
  }

  Future<void> _close() async {
    try {
      await _clipboardBridge.invokeMethod<void>('disableDirectCapture');
    } catch (_) {}
    await FlutterOverlayWindow.shareData(<String, String>{'event': 'closed'});
    await FlutterOverlayWindow.closeOverlay();
    if (mounted) {
      setState(() {
        _translatedText = null;
        _input.clear();
        _notice = null;
      });
    }
  }

  Future<void> _readDirectText() async {
    if (_isTranslating) return;
    try {
      final data = await _clipboardBridge.invokeMethod<Map<dynamic, dynamic>>('readDirectCapture');
      final generation = (data?['generation'] as num?)?.toInt() ?? 0;
      final text = (data?['text'] as String?)?.trim() ?? '';
      if (generation <= _lastDirectGeneration || text.length < 3) return;
      _lastDirectGeneration = generation;
      _input.text = text.length > 1800 ? text.substring(0, 1800) : text;
      await _translate(isDirectCapture: true);
    } catch (_) {}
  }

  Future<void> _pasteText() async {
    String text = '';
    try {
      text =
          (await _clipboardBridge.invokeMethod<String>(
            'readUserRequestedText',
          ))?.trim() ??
          '';
    } catch (_) {
      // محرك Overlay مستقل عن Activity؛ لا نعيد الوصول إلى الحافظة تلقائياً.
    }
    if (!mounted) return;
    setState(() {
      if (text.isEmpty) {
        _notice =
            'تعذر الوصول إلى نص الحافظة. انسخ نصاً عادياً ثم اضغط «الصق النص»؛ '
            'إن قيّد Android الحافظة، ضع المؤشر في الحقل واختر «لصق» من لوحة المفاتيح.';
      } else {
        final boundedText = text.length > 1800 ? text.substring(0, 1800) : text;
        _input.value = TextEditingValue(
          text: boundedText,
          selection: TextSelection.collapsed(offset: boundedText.length),
        );
        _notice = 'لُصق النص بطلبك. لن يُحتفظ به بعد إغلاق الفقاعة.';
      }
    });
  }

  Future<void> _translate({bool isDirectCapture = false}) async {
    if (!mounted) return;
    final text = _input.text.trim();
    if (text.length < 3) {
      setState(() => _notice = 'اكتب أو الصق نصاً أطول قليلاً للترجمة.');
      return;
    }
    setState(() {
      _isTranslating = true;
      _notice = 'جارٍ تحديد اللغة وترجمتها محلياً…';
      _translatedText = null;
    });
    final targetLanguage =
        _selectedTo ?? PlatformDispatcher.instance.locale.languageCode;
    final result = await _translationService.translate(
      text: text,
      sourceLanguageCode: _selectedFrom,
      targetLanguageCode: targetLanguage,
      onProgress: (progress) {
        if (!mounted) return;
        setState(() {
          _notice = switch (progress) {
            OnDeviceTranslationProgress.identifyingLanguage =>
              'جارٍ تحديد لغة النص محلياً…',
            OnDeviceTranslationProgress.checkingModels =>
              'جارٍ فحص نماذج الترجمة…',
            OnDeviceTranslationProgress.downloadingModels =>
              'يُنزّل نموذج اللغة محلياً للمرة الأولى…',
            OnDeviceTranslationProgress.translating =>
              'جارٍ إجراء الترجمة داخل الجهاز…',
          };
        });
      },
    );
    if (!mounted) return;
    setState(() {
      _isTranslating = false;
      _translatedText = result.isSuccess ? result.text : null;
      _notice = result.message ?? 'انتهت محاولة الترجمة.';
    });
    if (isDirectCapture && result.isSuccess) {
      try {
        await _clipboardBridge.invokeMethod<void>('writeDirectTranslation', <String, Object>{
          'text': result.text ?? '',
          'generation': _lastDirectGeneration,
        });
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Material(
        color: Colors.transparent,
        child: Center(child: _expanded ? _expandedBubble() : _compactBubble()),
      ),
    );
  }

  // ---- overlay fix: center panel, draggable bubble ----

  static const double _kPanelWidth = 320;
  static const double _kPanelHeight = 326;
  static const double _kBubbleSize = 76;

  (double, double, double)? _physicalScreenMetrics() {
    try {
      final views = PlatformDispatcher.instance.views;
      if (views.isEmpty) return null;
      final view = views.first;
      final size = view.display.size;
      if (size.width <= 0 || size.height <= 0) return null;
      final dpr = view.devicePixelRatio > 0 ? view.devicePixelRatio : 2.0;
      return (size.width, size.height, dpr);
    } catch (_) {
      return null;
    }

    double _bubbleLeft = 0;
    double _bubbleTop = 156;
    double _bubbleDragStartLeft = 0;
    double _bubbleDragStartTop = 156;

    void _startBubbleDrag() {
      _bubbleDragStartLeft = _bubbleLeft;
      _bubbleDragStartTop = _bubbleTop;
    }

    Future<void> _updateBubbleDrag(DragUpdateDetails details) async {
      final metrics = _physicalScreenMetrics();
      if (metrics == null) return;
      final (screenW, screenH, dpr) = metrics;
      final bubbleSize = _kBubbleSize * dpr;
      setState(() {
        _bubbleLeft = (_bubbleLeft + details.delta.dx * dpr).clamp(
          0,
          (screenW - bubbleSize).clamp(0, screenW),
        ).toDouble();
        _bubbleTop = (_bubbleTop + details.delta.dy * dpr).clamp(
          0,
          (screenH - bubbleSize).clamp(0, screenH),
        ).toDouble();
      });
      await FlutterOverlayWindow.moveOverlay(
        OverlayPosition(_bubbleLeft, _bubbleTop),
      );
    }

    Future<void> _finishBubbleDrag() async {
      final metrics = _physicalScreenMetrics();
      if (metrics == null) return;
      final (screenW, screenH, dpr) = metrics;
      final bubbleSize = _kBubbleSize * dpr;
      final bubbleCenterX = _bubbleLeft + bubbleSize / 2;
      final inBottomDropZone =
          _bubbleTop + bubbleSize >= screenH * 0.72;
      final inMiddleDropZone =
          bubbleCenterX >= screenW * 0.25 && bubbleCenterX <= screenW * 0.75;
      if (inBottomDropZone && inMiddleDropZone) {
        await _close();
        return;
      }
      final left = (screenW - bubbleSize - (16 * dpr)).clamp(
        0,
        screenW,
      ).toDouble();
      _bubbleLeft = left;
      _bubbleTop = _bubbleTop.clamp(0, screenH - bubbleSize).toDouble();
      await FlutterOverlayWindow.moveOverlay(
        OverlayPosition(_bubbleLeft, _bubbleTop),
      );
    }
  }

  Future<void> _centerExpandedPanel() async {
    try {
      final metrics = _physicalScreenMetrics();
      if (metrics == null) return;
      final (screenW, screenH, dpr) = metrics;
      final panelW = (_kPanelWidth * dpr).round();
      final panelH = (_kPanelHeight * dpr).round();
      final left = ((screenW - panelW) / 2).floor().clamp(0, screenW.round()).toDouble();
      final top = ((screenH - panelH) / 2).floor().clamp(0, screenH.round()).toDouble();
      await FlutterOverlayWindow.resizeOverlay(panelW, panelH, false);
      await FlutterOverlayWindow.moveOverlay(OverlayPosition(left, top));
    } catch (_) {}
  }

  Future<void> _restoreBubbleCorner() async {
    try {
      final metrics = _physicalScreenMetrics();
      if (metrics == null) return;
      final (screenW, screenH, dpr) = metrics;
      final bubblePx = (_kBubbleSize * dpr).round();
      final left = (screenW.round() - bubblePx - (16 * dpr).round()).clamp(
        0,
        screenW.round(),
      ).toDouble();
      final top = (screenH * 0.12).round().toDouble();
      await FlutterOverlayWindow.resizeOverlay(bubblePx, bubblePx, false);
      await FlutterOverlayWindow.moveOverlay(OverlayPosition(left, top));
    } catch (_) {}
  }

  Widget _compactBubble() => Container(
    width: 76,
    height: 76,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: const Color(0xFF102840),
      border: Border.all(color: Colors.cyanAccent, width: 2),
      boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 12)],
    ),
    child: GestureDetector(
      onTap: _expand,
      onPanStart: (_) => _startBubbleDrag(),
      onPanUpdate: _updateBubbleDrag,
      onPanEnd: (_) => unawaited(_finishBubbleDrag()),
      child: const Center(
        child: Icon(
          Icons.translate,
          color: Colors.cyanAccent,
          size: 34,
        ),
      ),
    ),
  );

  Widget _expandedBubble() => Container(
    width: 320,
    height: 326,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFF102840),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.cyanAccent, width: 1.5),
      boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 16)],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.translate, color: Colors.cyanAccent),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'ترجمة محلية',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              tooltip: 'تصغير الفقاعة',
              onPressed: _collapse,
              icon: const Icon(Icons.minimize),
            ),
            IconButton(
              tooltip: 'إيقاف الفقاعة',
              onPressed: _close,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        TextField(
          controller: _input,
          minLines: 2,
          maxLines: 3,
          maxLength: 1800,
          textInputAction: TextInputAction.newline,
          decoration: const InputDecoration(
            hintText: 'اكتب النص الذي تريد ترجمته…',
            counterText: '',
            isDense: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _selectedFrom,
                isDense: true,
                decoration: const InputDecoration(
                  labelText: 'من لغة',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: <DropdownMenuItem<String>>[
                  const DropdownMenuItem<String>(child: Text('اكتشاف تلقائي')),
                  ..._overlayLanguages.entries.map(
                    (e) => DropdownMenuItem<String>(
                      value: e.key,
                      child: Text(e.value),
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => _selectedFrom = v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _selectedTo,
                isDense: true,
                decoration: const InputDecoration(
                  labelText: 'إلى لغة',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                items: _overlayLanguages.entries
                    .map(
                      (e) => DropdownMenuItem<String>(
                        value: e.key,
                        child: Text(e.value),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _selectedTo = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isTranslating ? null : _pasteText,
                icon: const Icon(Icons.content_paste_go_outlined),
                label: const Text('الصق النص'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: _isTranslating ? null : _translate,
                icon: _isTranslating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.translate),
                label: const Text('ترجم'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black26,
              borderRadius: BorderRadius.circular(10),
            ),
            child: SingleChildScrollView(
              child: Text(
                _translatedText ??
                    _notice ??
                    'تعمل الفقاعة للنص الذي تكتبه أو تلصقه بنفسك فقط.',
                style: TextStyle(
                  color: _translatedText == null
                      ? Colors.white70
                      : Colors.cyanAccent,
                  height: 1.35,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
