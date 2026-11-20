import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../services/image_quality.dart';
import '../services/settings.dart';
import 'slide_form_screen.dart';

/// Smart capture: live focus + lighting meter, tap-to-focus, exposure/zoom,
/// vibration detection, and auto-capture once the image is sharp and steady.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen>
    with WidgetsBindingObserver {
  static const _shakeLimit = 0.15; // m/s^2, smoothed user-acceleration magnitude
  static const _panel = Color(0xFF15131F);

  CameraController? _controller;
  StreamSubscription<UserAccelerometerEvent>? _accSub;

  final List<double> _history = [];
  double _sharp = 0, _peak = 0, _brightness = 0, _shake = 0;
  double _hold = 0; // 0..1 progress towards auto-capture
  DateTime _lastFrame = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime? _stableSince;

  bool _auto = true, _busy = false, _focusLocked = false;
  double _minExp = 0, _maxExp = 0, _exp = 0;
  double _minZoom = 1, _maxZoom = 1, _zoom = 1;
  String? _error;
  int _saved = 0;
  Offset? _tap;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _accSub?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    // Don't dispose on inactive because opening the gallery picker or system dialogs causes inactive.
    // Only dispose if paused or detached, and only when not busy with an image picker or child screen.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      if (c != null && !_busy) {
        _controller = null;
        c.dispose();
        if (mounted) setState(() {});
      }
    } else if (state == AppLifecycleState.resumed) {
      if (_controller == null && !_busy) {
        _init();
      } else if (_controller != null &&
          !_controller!.value.isStreamingImages &&
          !_busy) {
        _startStream();
      }
    }
  }

  Future<void> _init() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) throw 'لم يتم العثور على كاميرا في هذا الجهاز.';
      final cam = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final c = CameraController(
        cam,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.yuv420
            : ImageFormatGroup.bgra8888,
      );
      await c.initialize();
      await c.setFocusMode(FocusMode.auto);
      await c.setExposureMode(ExposureMode.auto);
      _minExp = await c.getMinExposureOffset();
      _maxExp = await c.getMaxExposureOffset();
      _minZoom = await c.getMinZoomLevel();
      _maxZoom = await c.getMaxZoomLevel();
      _exp = 0;
      _zoom = _minZoom;
      _focusLocked = false;
      if (!mounted) {
        await c.dispose();
        return;
      }
      _controller = c;
      _accSub?.cancel();
      _accSub = userAccelerometerEventStream(
              samplingPeriod: SensorInterval.normalInterval)
          .listen((e) {
        final mag = math.sqrt(e.x * e.x + e.y * e.y + e.z * e.z);
        _shake = _shake * 0.8 + mag * 0.2;
      });
      await _startStream();
      if (mounted) setState(() => _error = null);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _startStream() async {
    final c = _controller;
    if (c == null || c.value.isStreamingImages) return;
    _history.clear();
    _peak = 0;
    _hold = 0;
    _stableSince = null;
    await c.startImageStream(_onFrame);
  }

  void _onFrame(CameraImage img) {
    final now = DateTime.now();
    if (_busy || now.difference(_lastFrame).inMilliseconds < 300) return;
    _lastFrame = now;

    final s = ImageQuality.analyze(img);
    _sharp = s.sharpness;
    _brightness = s.brightness;
    _history.add(_sharp);
    if (_history.length > 12) _history.removeAt(0);
    _peak = math.max(_peak * 0.995, _sharp); // slow decay so a new field can re-peak

    _evaluateAuto(now);
    if (mounted) setState(() {});
  }

  void _evaluateAuto(DateTime now) {
    if (!_auto || _history.length < 5) {
      _stableSince = null;
      _hold = 0;
      return;
    }
    final settings = context.read<AppSettings>();
    final recent = _history.sublist(_history.length - 5);
    final mean = recent.reduce((a, b) => a + b) / recent.length;
    final maxDev = recent.map((v) => (v - mean).abs()).reduce(math.max);

    final steady = mean > 0 && maxDev / mean < 0.06;
    final nearPeak = mean >= _peak * 0.92;
    final sharpEnough = mean >= settings.minSharpness;
    final still = _shake < _shakeLimit;

    if (steady && nearPeak && sharpEnough && still) {
      _stableSince ??= now;
      final heldMs = now.difference(_stableSince!).inMilliseconds;
      _hold = (heldMs / (settings.holdSeconds * 1000)).clamp(0.0, 1.0);
      if (_hold >= 1) {
        _stableSince = null;
        _hold = 0;
        _capture();
      }
    } else {
      _stableSince = null;
      _hold = 0;
    }
  }

  Future<void> _capture() async {
    final c = _controller;
    if (c == null || _busy) return;
    setState(() => _busy = true);
    try {
      if (c.value.isStreamingImages) await c.stopImageStream();
      final lighting = (_brightness / 255 * 100).round().clamp(0, 100);
      final file = await c.takePicture();
      if (!mounted) return;
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              SlideFormScreen(imagePath: file.path, lightingLevel: lighting),
        ),
      );
      if (saved == true) {
        _saved++;
        if (mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('تم حفظ الشريحة')));
        }
      }
      if (mounted) {
        if (_controller == null) {
          await _init();
        } else {
          await _startStream();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('فشل الالتقاط: $e')));
      }
      try {
        if (_controller == null) {
          await _init();
        } else {
          await _startStream();
        }
      } catch (_) {}
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickFromGallery() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final c = _controller;
      if (c != null && c.value.isStreamingImages) {
        await c.stopImageStream();
      }
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2400,
        maxHeight: 2400,
        imageQuality: 95,
      );
      if (picked == null) {
        if (mounted) {
          if (_controller == null) {
            await _init();
          } else {
            await _startStream();
          }
        }
        return;
      }

      if (!mounted) return;
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => SlideFormScreen(
            imagePath: picked.path,
            lightingLevel: 50,
          ),
        ),
      );
      if (saved == true) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم حفظ الشريحة')),
          );
          // Return to the library/home immediately so user sees their saved slide
          Navigator.pop(context);
          return;
        }
      }
      if (mounted) {
        if (_controller == null) {
          await _init();
        } else {
          await _startStream();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر اختيار الصورة: $e')),
        );
      }
      try {
        if (_controller == null) {
          await _init();
        } else {
          await _startStream();
        }
      } catch (_) {}
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _focusAt(Offset pos, Size size) async {
    final c = _controller;
    if (c == null) return;
    setState(() => _tap = pos);
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted && _tap == pos) setState(() => _tap = null);
    });
    final p = Offset((pos.dx / size.width).clamp(0.0, 1.0),
        (pos.dy / size.height).clamp(0.0, 1.0));
    try {
      await c.setFocusPoint(p);
      await c.setExposurePoint(p);
    } catch (_) {}
  }

  Future<void> _toggleFocusLock() async {
    final c = _controller;
    if (c == null) return;
    try {
      await c.setFocusMode(_focusLocked ? FocusMode.auto : FocusMode.locked);
      setState(() => _focusLocked = !_focusLocked);
    } catch (_) {}
  }

  void _showTune() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Consumer<AppSettings>(
        builder: (ctx, s, _) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ضبط الالتقاط التلقائي',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 16),
              Text('الحد الأدنى للوضوح: ${s.minSharpness.round()}   '
                  '(القيمة الحالية: ${_sharp.round()})'),
              Slider(
                value: s.minSharpness.clamp(5, 300),
                min: 5,
                max: 300,
                onChanged: s.setMinSharpness,
              ),
              Text('مدة الثبات المطلوبة: ${s.holdSeconds.toStringAsFixed(1)} ث'),
              Slider(
                value: s.holdSeconds.clamp(0.5, 3.0),
                min: 0.5,
                max: 3.0,
                onChanged: s.setHoldSeconds,
              ),
              Text(
                'نصيحة: اضبط التركيز على أفضل وضوح، ثم اقرأ «القيمة الحالية» '
                'واجعل الحد الأدنى أقل منها بقليل.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _lightingHint {
    final pct = _brightness / 255 * 100;
    if (pct < 30) return 'مظلمة جدًا';
    if (pct > 85) return 'ساطعة جدًا';
    return 'إضاءة جيدة';
  }

  Color get _lightingColor {
    final pct = _brightness / 255 * 100;
    return (pct < 30 || pct > 85) ? Colors.orangeAccent : Colors.greenAccent;
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final ready = c != null && c.value.isInitialized;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(_saved > 0
            ? 'التصوير الذكي · تم حفظ $_saved'
            : 'التصوير الذكي'),
        titleTextStyle: const TextStyle(
            color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
        actions: [
          IconButton(
            icon: const Icon(Icons.photo_library_outlined),
            tooltip: 'اختيار من المعرض',
            onPressed: _busy ? null : _pickFromGallery,
          ),
          IconButton(
              icon: const Icon(Icons.tune),
              tooltip: 'ضبط الالتقاط التلقائي',
              onPressed: _showTune),
        ],
      ),
      body: _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.videocam_off_outlined,
                        size: 64, color: Colors.white54),
                    const SizedBox(height: 16),
                    Text('خطأ في الكاميرا:\n$_error',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white)),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _busy ? null : _pickFromGallery,
                      icon: const Icon(Icons.photo_library),
                      label: const Text('اختيار شريحة من المعرض'),
                    ),
                  ],
                ),
              ),
            )
          : !ready
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    Expanded(child: _preview(c)),
                    _controls(c),
                  ],
                ),
    );
  }

  Widget _preview(CameraController c) {
    final stable = _hold > 0;
    final shaking = _shake >= _shakeLimit;
    final label = !_auto
        ? 'التصوير اليدوي'
        : stable
            ? 'ثبّت الهاتف… جارٍ الالتقاط'
            : shaking
                ? 'تم رصد اهتزاز'
                : 'اضبط التركيز';
    final pillColor = !_auto
        ? Colors.black54
        : stable
            ? Colors.green.shade600
            : shaking
                ? Colors.red.shade700
                : Colors.black54;

    return Center(
      child: AspectRatio(
        aspectRatio: 1 / c.value.aspectRatio,
        child: LayoutBuilder(
          builder: (ctx, box) => GestureDetector(
            onTapDown: (d) => _focusAt(d.localPosition, box.biggest),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CameraPreview(c),
                // Circular guide: the microscope's field of view.
                IgnorePointer(
                  child: Center(
                    child: FractionallySizedBox(
                      widthFactor: 0.88,
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: stable
                                  ? Colors.greenAccent
                                  : Colors.white38,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_tap != null)
                  Positioned(
                    left: _tap!.dx - 30,
                    top: _tap!.dy - 30,
                    child: IgnorePointer(
                      child: Container(
                        width: 60,
                        height: 60,
                        decoration: BoxDecoration(
                          border:
                              Border.all(color: Colors.amberAccent, width: 2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                PositionedDirectional(
                  top: 10,
                  start: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: pillColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(label,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                  ),
                ),
                if (_busy) const Center(child: CircularProgressIndicator()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _gauge({
    required IconData icon,
    required String label,
    required String value,
    required String sub,
    required double progress,
    required Color color,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(icon, size: 16, color: Colors.white70),
              const SizedBox(width: 6),
              Text(label,
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
            const SizedBox(height: 4),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(value,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: color, fontSize: 11)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                minHeight: 6,
                color: color,
                backgroundColor: Colors.white12,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _slider(IconData icon, double value, double min, double max,
      ValueChanged<double> onChanged) {
    return Row(children: [
      Icon(icon, color: Colors.white70, size: 20),
      Expanded(
        child: Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ),
    ]);
  }

  Widget _controls(CameraController c) {
    final rel = _peak > 0 ? (_sharp / _peak).clamp(0.0, 1.0) : 0.0;
    final minSharp = context.watch<AppSettings>().minSharpness;
    final sharpOk = rel >= 0.92 && _sharp >= minSharp;
    final lightPct = _brightness / 255 * 100;

    return Container(
      decoration: const BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              _gauge(
                icon: Icons.center_focus_strong,
                label: 'الوضوح',
                value: '${(rel * 100).round()}%',
                sub: sharpOk ? 'واضحة' : 'اضبط التركيز',
                progress: rel,
                color: sharpOk ? Colors.greenAccent : Colors.orangeAccent,
              ),
              const SizedBox(width: 10),
              _gauge(
                icon: Icons.light_mode,
                label: 'الإضاءة',
                value: '${lightPct.round()}%',
                sub: _lightingHint,
                progress: lightPct / 100,
                color: _lightingColor,
              ),
            ]),
            const SizedBox(height: 4),
            if (_maxExp > _minExp)
              _slider(Icons.exposure, _exp, _minExp, _maxExp, (v) {
                setState(() => _exp = v);
                c.setExposureOffset(v);
              }),
            if (_maxZoom > _minZoom)
              _slider(Icons.zoom_in, _zoom, _minZoom, _maxZoom, (v) {
                setState(() => _zoom = v);
                c.setZoomLevel(v);
              }),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _toggle(
                  icon: Icons.photo_library_outlined,
                  label: 'المعرض',
                  active: false,
                  onTap: _busy ? () {} : _pickFromGallery,
                ),
                _toggle(
                  icon: Icons.auto_mode,
                  label: 'تلقائي',
                  active: _auto,
                  onTap: () => setState(() {
                    _auto = !_auto;
                    _stableSince = null;
                    _hold = 0;
                  }),
                ),
                GestureDetector(
                  onTap: _busy ? null : _capture,
                  child: SizedBox(
                    width: 84,
                    height: 84,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 84,
                          height: 84,
                          child: CircularProgressIndicator(
                            value: _hold > 0 ? _hold : 1,
                            strokeWidth: 5,
                            color: _hold > 0
                                ? Colors.greenAccent
                                : Colors.white24,
                            backgroundColor: Colors.white12,
                          ),
                        ),
                        Container(
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(
                              color: Colors.white, shape: BoxShape.circle),
                          child: const Icon(Icons.camera_alt,
                              color: Colors.black87, size: 28),
                        ),
                      ],
                    ),
                  ),
                ),
                _toggle(
                  icon: _focusLocked ? Icons.lock : Icons.lock_open,
                  label: 'قفل التركيز',
                  active: _focusLocked,
                  onTap: _toggleFocusLock,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _toggle({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: active ? Colors.white : Colors.white12,
                shape: BoxShape.circle,
              ),
              child: Icon(icon,
                  color: active ? Colors.black87 : Colors.white, size: 22),
            ),
            const SizedBox(height: 4),
            Text(label,
                style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ],
        ),
      ),
    );
  }
}
