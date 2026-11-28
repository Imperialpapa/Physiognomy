import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:screen_brightness/screen_brightness.dart';

import '../../core/face_geometry.dart';
import '../../core/frame_data.dart';
import '../../core/reading_store.dart';
import '../analysis/engine.dart';
import '../reading/reading_screen.dart';
import '../timeline/slot_clock.dart';
import 'mlkit_adapter.dart';
import 'quality_gate.dart';

enum _Phase { starting, aligning, capturing, analyzing, failed }

/// 촬영 화면: 전면 카메라 + 실시간 품질 게이트 + 자동 3장 촬영 (설계서 4.1절, 7.2 촬영 와이어프레임).
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key, required this.store, required this.clock});

  final ReadingStore store;
  final SlotClock clock;

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen>
    with WidgetsBindingObserver {
  static const _holdDuration = Duration(seconds: 1);
  static const _burstSize = 3;

  final FaceDetector _detector = FaceDetector(
    options: FaceDetectorOptions(
      enableContours: true,
      enableClassification: true,
      performanceMode: FaceDetectorMode.fast,
      minFaceSize: 0.25,
    ),
  );

  CameraController? _cam;
  CameraDescription? _camDesc;
  bool _busy = false;
  bool _starting = false;
  _Phase _phase = _Phase.starting;
  String? _error;
  String? _notice;
  String? _frameIssue;

  List<GateStatus> _gates = const [];
  LiveMeasure _live = LiveMeasure.noFace;
  FaceGeometry? _face;
  FaceGeometry? _prevFace;
  Size? _uprightSize;
  DateTime? _passSince;
  double _holdProgress = 0;
  final List<CapturedFrame> _burst = [];

  // 기기 테스트용 진단 로그 (logcat 태그 flutter, 접두어 [gisaek]). 숫자만 남긴다.
  bool _loggedFrameInfo = false;
  DateTime _lastGateLog = DateTime(2000);

  bool _ringLight = false;
  bool _glasses = false;
  bool _makeup = false;
  bool _bangs = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _releaseCamera();
    _detector.close();
    if (_ringLight) unawaited(_resetBrightness());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        {
          // 권한 대화상자 등으로 초기화 중일 때는 건드리지 않는다.
          final cam = _cam;
          if (cam != null &&
              cam.value.isInitialized &&
              _phase != _Phase.analyzing) {
            _releaseCamera();
            setState(() => _phase = _Phase.starting);
          }
        }
      case AppLifecycleState.resumed:
        if (_cam == null && !_starting && _phase != _Phase.analyzing) {
          _startCamera();
        }
      case AppLifecycleState.detached:
        break;
    }
  }

  // ── 카메라 ─────────────────────────────────────────────────────

  Future<void> _startCamera() async {
    if (_starting) return;
    _starting = true;
    _releaseCamera(); // 남아 있던 컨트롤러가 있으면 먼저 정리
    setState(() {
      _phase = _Phase.starting;
      _error = null;
    });
    CameraController? created;
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        throw CameraException('noCamera', '사용할 수 있는 카메라가 없어요');
      }
      final desc = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cams.first,
      );
      final cam = created = CameraController(
        desc,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );
      await cam.initialize();
      if (!mounted) {
        await cam.dispose();
        return;
      }
      // 여기서부터는 dispose·앱 비활성화 때 _releaseCamera가 정리할 수 있게 먼저 등록한다.
      _cam = cam;
      _camDesc = desc;
      try {
        await cam.lockCaptureOrientation(DeviceOrientation.portraitUp);
      } on Object {
        // 방향 고정을 지원하지 않는 기기: 앱이 세로 고정이라 계속 진행한다.
      }
      // 기다리는 사이 화면을 떠났거나 앱이 비활성화돼 카메라를 이미 놓았다.
      if (!mounted || !identical(_cam, cam)) return;
      _prevFace = null;
      _loggedFrameInfo = false;
      _resetAlignment();
      setState(() => _phase = _Phase.aligning);
      await cam.startImageStream(_onImage);
    } on Object catch (e) {
      debugPrint('[gisaek] 카메라 시작 실패: $e');
      // startImageStream에서 실패해도 컨트롤러가 남지 않게 한다.
      if (created != null) {
        if (identical(_cam, created)) _cam = null;
        unawaited(_disposeController(created));
      }
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _error = e is CameraException
            ? _cameraErrorText(e)
            : '카메라를 열지 못했어요\n($e)';
      });
    } finally {
      _starting = false;
      // 시작하는 사이 앱이 잠깐 비활성화돼 카메라를 놓았는데 이미 다시 활성화됐다면
      // resumed 알림을 놓쳤으므로 여기서 다시 연다.
      if (mounted &&
          _cam == null &&
          _phase == _Phase.starting &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_startCamera());
      }
    }
  }

  void _releaseCamera() {
    final cam = _cam;
    _cam = null;
    if (cam != null) unawaited(_disposeController(cam));
  }

  static Future<void> _disposeController(CameraController cam) async {
    try {
      if (cam.value.isStreamingImages) await cam.stopImageStream();
    } on Object {
      // 이미 멈춘 스트림
    }
    await cam.dispose();
  }

  String _cameraErrorText(CameraException e) => switch (e.code) {
        'CameraAccessDenied' ||
        'CameraAccessDeniedWithoutPrompt' ||
        'CameraAccessRestricted' =>
          '카메라 권한이 필요해요.\n설정 > 앱 > 기색에서 카메라 권한을 허용해 주세요.',
        _ => '카메라를 열지 못했어요\n(${e.code}${e.description == null ? '' : ': ${e.description}'})',
      };

  /// 세로 고정(portraitUp) 기준, 버퍼를 바로 세우는 회전 (ML Kit 공식 예제와 같은 계산).
  int _androidRotation(CameraDescription d) {
    const deviceDeg = 0;
    return d.lensDirection == CameraLensDirection.front
        ? (d.sensorOrientation + deviceDeg) % 360
        : (d.sensorOrientation - deviceDeg + 360) % 360;
  }

  InputImageRotation _mlkitRotation(CameraDescription d) {
    final raw = Platform.isIOS ? d.sensorOrientation : _androidRotation(d);
    return InputImageRotationValue.fromRawValue(raw) ??
        InputImageRotation.rotation0deg;
  }

  FrameData? _frameFrom(CameraImage image, CameraDescription desc) {
    final FrameData frame;
    if (Platform.isAndroid) {
      // CameraX + nv21 요청 시 Y와 VU가 한 평면에 담겨 온다.
      if (image.format.group != ImageFormatGroup.nv21 ||
          image.planes.length != 1) {
        _reportFrameIssue(image);
        return null;
      }
      final plane = image.planes.first;
      frame = FrameData(
        bytes: plane.bytes,
        width: image.width,
        height: image.height,
        bytesPerRow: plane.bytesPerRow,
        format: PixelFormat.nv21,
        rotation: _androidRotation(desc),
        mirrored: false,
        exposureTimeNs: image.sensorExposureTime,
        sensitivity: image.sensorSensitivity,
      );
    } else {
      // iOS: 버퍼가 이미 세로로 서 있고 전면 카메라는 좌우 반전 (기기 검증 전).
      if (image.planes.isEmpty) {
        _reportFrameIssue(image);
        return null;
      }
      final plane = image.planes.first;
      frame = FrameData(
        bytes: plane.bytes,
        width: image.width,
        height: image.height,
        bytesPerRow: plane.bytesPerRow,
        format: PixelFormat.bgra8888,
        rotation: 0,
        mirrored: desc.lensDirection == CameraLensDirection.front,
        exposureTimeNs: image.sensorExposureTime,
        sensitivity: image.sensorSensitivity,
      );
    }
    if (!frame.hasValidLength) {
      _reportFrameIssue(image);
      return null;
    }
    return frame;
  }

  /// 기기마다 다를 수 있는 영상 형식 문제를 화면에 그대로 보여 준다 (원인 파악용).
  void _reportFrameIssue(CameraImage image) {
    final planes = [
      for (final p in image.planes) '${p.bytes.length}B/${p.bytesPerRow}',
    ].join(', ');
    final issue = '카메라 영상 형식을 읽지 못했어요: '
        '${image.format.group.name}(${image.format.raw}) '
        '${image.width}×${image.height}, 평면 [$planes]';
    if (!mounted || issue == _frameIssue) return;
    setState(() => _frameIssue = issue);
  }

  // ── 프레임 처리 ─────────────────────────────────────────────────

  void _onImage(CameraImage image) {
    if (_busy || !mounted) return;
    if (_phase != _Phase.aligning && _phase != _Phase.capturing) return;
    _busy = true;
    unawaited(_process(image));
  }

  Future<void> _process(CameraImage image) async {
    try {
      final desc = _camDesc;
      if (desc == null) return;
      final frame = _frameFrom(image, desc);
      if (frame == null) return;
      if (!_loggedFrameInfo) {
        _loggedFrameInfo = true;
        debugPrint('[gisaek] 카메라 프레임 ${image.width}×${image.height} '
            '${image.format.group.name}(${image.format.raw}) '
            '평면 ${image.planes.length} bpr ${image.planes.first.bytesPerRow} '
            '바이트 ${frame.bytes.length} · ${desc.lensDirection.name} '
            '센서 ${desc.sensorOrientation}° → 회전 ${frame.rotation}° '
            '(바로 선 영상 ${frame.uprightWidth}×${frame.uprightHeight}) · '
            '미리보기 ${_sizeText(_cam?.value.previewSize)}');
      }
      final faces = await _detector.processImage(InputImage.fromBytes(
        bytes: frame.bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: _mlkitRotation(desc),
          format: Platform.isAndroid
              ? InputImageFormat.nv21
              : InputImageFormat.bgra8888,
          bytesPerRow: image.planes.first.bytesPerRow,
        ),
      ));
      if (!mounted) return;
      if (_phase != _Phase.aligning && _phase != _Phase.capturing) return;
      _handleDetection(frame, [for (final f in faces) faceGeometryFromMlKit(f)]);
    } on Object catch (e) {
      debugPrint('프레임 처리 오류: $e');
      final issue = '프레임 처리 오류: $e';
      if (mounted && issue != _frameIssue) setState(() => _frameIssue = issue);
    } finally {
      _busy = false;
    }
  }

  void _handleDetection(FrameData frame, List<FaceGeometry> faces) {
    final face = largestFace(faces);
    final live = measureLive(frame, faces, _prevFace);
    final gates = evaluateGates(live);
    _prevFace = face;
    final ready =
        face != null && face.hasCoreContours && gates.every((g) => g.ok);
    final now = DateTime.now();

    if (!ready && now.difference(_lastGateLog) >= const Duration(seconds: 2)) {
      _lastGateLog = now;
      final failing = [
        for (final g in gates)
          if (!g.ok) g.gate.label,
        if (face != null && !face.hasCoreContours) '윤곽',
      ].join(',');
      debugPrint('[gisaek] 게이트 미통과 [$failing] · '
          '${_describeLive(live).replaceAll('\n', ' · ')}');
    }

    if (_phase == _Phase.aligning) {
      if (ready) {
        final since = _passSince ??= now;
        final held = now.difference(since);
        _holdProgress =
            (held.inMilliseconds / _holdDuration.inMilliseconds).clamp(0.0, 1.0);
        if (held >= _holdDuration) {
          _phase = _Phase.capturing;
          _burst.clear();
        }
      } else {
        _passSince = null;
        _holdProgress = 0;
      }
    }

    if (_phase == _Phase.capturing) {
      if (ready) {
        _burst.add(CapturedFrame(
          frame: frame.copyBytes(),
          face: face,
          timeMs: now.millisecondsSinceEpoch,
        ));
        unawaited(HapticFeedback.selectionClick());
        if (_burst.length >= _burstSize) {
          _phase = _Phase.analyzing;
          unawaited(_analyze(List.of(_burst)));
        }
      } else {
        // 촬영 도중 조건이 깨지면 처음부터 다시
        _resetAlignment();
        _phase = _Phase.aligning;
      }
    }

    setState(() {
      _frameIssue = null;
      _gates = gates;
      _live = live;
      _face = face;
      _uprightSize =
          Size(frame.uprightWidth.toDouble(), frame.uprightHeight.toDouble());
    });
  }

  void _resetAlignment() {
    _passSince = null;
    _holdProgress = 0;
    _burst.clear();
  }

  Future<void> _analyze(List<CapturedFrame> frames) async {
    setState(() => _notice = null);
    final cam = _cam;
    try {
      if (cam != null && cam.value.isStreamingImages) {
        await cam.stopImageStream();
      }
    } on Object {
      // 이미 멈춘 스트림
    }
    final takenAt = DateTime.now();
    final tags = <String, Object?>{
      'ringLight': _ringLight,
      'glasses': _glasses,
      'makeup': _makeup,
      'bangs': _bangs,
    };
    final sw = Stopwatch()..start();
    try {
      final result = await analyzeBurstInBackground(frames);
      final short = [
        for (final e in result.zoneCounts.entries)
          if (e.value < kMinZonePixels) '${e.key}(${e.value})',
      ].join(',');
      debugPrint('[gisaek] 분석 ${sw.elapsedMilliseconds} ms · '
          '품질 ${result.quality.toStringAsFixed(2)} · 프레임 ${result.framesUsed}장 · '
          '화소 부족 [$short]'
          '${result.warnings.isEmpty ? '' : ' · 경고 ${result.warnings.join(' / ')}'}');
      final reading = await widget.store.add(
        result: result,
        takenAt: takenAt,
        clock: widget.clock,
        context: tags,
        platform: '${Platform.operatingSystem} ${Platform.operatingSystemVersion}',
      );
      if (!mounted) return;
      unawaited(HapticFeedback.mediumImpact());
      unawaited(Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => ReadingScreen(
          store: widget.store,
          reading: reading,
          clock: widget.clock,
          fresh: true,
        ),
      )));
    } on Object catch (e) {
      debugPrint('[gisaek] 분석 실패 (${sw.elapsedMilliseconds} ms): $e');
      if (!mounted) return;
      setState(() {
        _notice = '분석하지 못했어요: $e';
        _resetAlignment();
        _phase = _Phase.aligning;
      });
      final c = _cam;
      if (c != null && c.value.isInitialized && !c.value.isStreamingImages) {
        try {
          await c.startImageStream(_onImage);
        } on Object catch (e2) {
          debugPrint('스트림 재시작 실패: $e2');
        }
      }
    }
  }

  // ── 링라이트 ───────────────────────────────────────────────────

  Future<void> _toggleRingLight() async {
    final on = !_ringLight;
    setState(() => _ringLight = on);
    try {
      if (on) {
        await ScreenBrightness.instance.setApplicationScreenBrightness(1.0);
      } else {
        await ScreenBrightness.instance.resetApplicationScreenBrightness();
      }
    } on Object catch (e) {
      debugPrint('화면 밝기 변경 실패: $e');
    }
  }

  static Future<void> _resetBrightness() async {
    try {
      await ScreenBrightness.instance.resetApplicationScreenBrightness();
    } on Object {
      // 밝기 복원 실패는 무시 (앱을 나가면 시스템이 되돌림)
    }
  }

  // ── 화면 ──────────────────────────────────────────────────────

  // 카메라 프레임마다 다시 그리므로 테마는 한 번만 만든다.
  static final _ringTheme = ThemeData(colorSchemeSeed: const Color(0xFF8D6E63));
  static final _darkTheme = ThemeData(
    colorSchemeSeed: const Color(0xFF8D6E63),
    brightness: Brightness.dark,
  );

  @override
  Widget build(BuildContext context) {
    final ring = _ringLight;
    final base = ring ? _ringTheme : _darkTheme;
    final ready = _gates.isNotEmpty && _gates.every((g) => g.ok);
    final slot = widget.clock.slotOf(DateTime.now());

    return Theme(
      data: base,
      child: Builder(builder: (context) {
        final fg = Theme.of(context).colorScheme.onSurface;
        return Scaffold(
          backgroundColor: ring ? Colors.white : Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            title: Text('${slot.label} 측정'),
            actions: [
              IconButton(
                tooltip: ring ? '링라이트 끄기' : '링라이트 켜기',
                icon: Icon(ring ? Icons.light_mode : Icons.light_mode_outlined),
                onPressed: _toggleRingLight,
              ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.all(ring ? 28 : 8),
                    child: Center(child: _preview(ready)),
                  ),
                ),
                _statusPanel(fg),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _preview(bool ready) {
    if (_phase == _Phase.failed) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error ?? '카메라 오류', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: _startCamera, child: const Text('다시 시도')),
          ],
        ),
      );
    }
    final cam = _cam;
    if (cam == null || !cam.value.isInitialized) {
      return const CircularProgressIndicator();
    }
    final capturing =
        _phase == _Phase.capturing || _phase == _Phase.analyzing;
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: CameraPreview(
        cam,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _GuidePainter(
                ready: ready || capturing,
                progress: capturing ? 1 : _holdProgress,
                face: _face,
                uprightSize: _uprightSize,
                mirrorX: Platform.isAndroid,
              ),
            ),
            if (_phase == _Phase.analyzing)
              const ColoredBox(
                color: Color(0x88000000),
                child: Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }

  Widget _statusPanel(Color fg) {
    GateStatus? firstFail;
    for (final g in _gates) {
      if (!g.ok && g.message.isNotEmpty) {
        firstFail = g;
        break;
      }
    }
    final headline = switch (_phase) {
      _Phase.starting => '카메라 준비 중…',
      _Phase.failed => '카메라를 사용할 수 없어요',
      _Phase.analyzing => '분석 중…',
      _Phase.capturing => '촬영 중 ${_burst.length}/$_burstSize · 그대로 계세요',
      _Phase.aligning => firstFail?.message ??
          (_gates.isEmpty ? '얼굴을 타원 안에 맞춰 주세요' : '좋아요, 그대로 유지해 주세요'),
    };
    final byGate = {for (final g in _gates) g.gate: g.ok};

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final n in [?_notice, ?_frameIssue])
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(n,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.orange)),
            ),
          Text(
            headline,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: fg, fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final g in Gate.values) _GatePill(label: g.label, ok: byGate[g]),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilterChip(
                label: const Text('안경'),
                selected: _glasses,
                onSelected: (v) => setState(() => _glasses = v),
              ),
              FilterChip(
                label: const Text('화장'),
                selected: _makeup,
                onSelected: (v) => setState(() => _makeup = v),
              ),
              FilterChip(
                label: const Text('앞머리'),
                selected: _bangs,
                onSelected: (v) => setState(() => _bangs = v),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            _liveText(),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: fg.withValues(alpha: 0.65),
              fontSize: 11,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  String _liveText() => _describeLive(_live);

  // 릴리스·프로파일 빌드에서는 dart:ui 클래스의 toString이 빠지므로 직접 쓴다.
  static String _sizeText(Size? s) =>
      s == null ? '-' : '${s.width.round()}×${s.height.round()}';

  static String _describeLive(LiveMeasure m) {
    if (m.faceCount == 0) return '얼굴 미검출';
    String f(double? v, [int digits = 1]) =>
        v == null ? '-' : v.toStringAsFixed(digits);
    String pct(double? v, [int digits = 0]) =>
        v == null ? '-' : '${(v * 100).toStringAsFixed(digits)}%';
    return 'yaw ${f(m.yaw)}° · pitch ${f(m.pitch)}° · roll ${f(m.roll)}° · '
        '얼굴 폭 ${pct(m.faceWidthRatio)}\n'
        '밝기 ${m.meanLuma.toStringAsFixed(0)} · 클리핑 ${pct(m.clipFraction, 1)} · '
        '좌우 차 ${pct(m.sideLight)} · 이동 ${pct(m.motion, 1)} · '
        '미소 ${f(m.smile, 2)} · 눈 ${f(m.leftEyeOpen, 2)}/${f(m.rightEyeOpen, 2)}';
  }
}

class _GatePill extends StatelessWidget {
  const _GatePill({required this.label, required this.ok});

  final String label;
  final bool? ok;

  @override
  Widget build(BuildContext context) {
    final (Color color, IconData icon) = switch (ok) {
      true => (Colors.green, Icons.check_circle),
      false => (Colors.redAccent, Icons.cancel),
      null => (Colors.grey, Icons.radio_button_unchecked),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 12, color: color)),
        ],
      ),
    );
  }
}

/// 얼굴 가이드 타원, 유지 진행 표시, 검출된 얼굴 상자(디버그).
class _GuidePainter extends CustomPainter {
  _GuidePainter({
    required this.ready,
    required this.progress,
    required this.face,
    required this.uprightSize,
    required this.mirrorX,
  });

  final bool ready;
  final double progress;
  final FaceGeometry? face;
  final Size? uprightSize;

  /// 미리보기는 거울상인데 분석 영상은 아닐 때 (안드로이드) x를 뒤집어 그린다.
  final bool mirrorX;

  @override
  void paint(Canvas canvas, Size size) {
    // 게이트 기준(얼굴 폭 45~65%)의 가운데쯤인 55% 폭 타원
    final ovalW = size.width * 0.55;
    final oval = Rect.fromCenter(
      center: Offset(size.width / 2, size.height * 0.45),
      width: ovalW,
      height: ovalW * 1.38,
    );
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(oval);
    canvas.drawPath(dim, Paint()..color = const Color(0x55000000));
    canvas.drawOval(
      oval,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = ready ? Colors.greenAccent : Colors.white70,
    );
    if (progress > 0) {
      canvas.drawArc(
        oval.inflate(8),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..color = Colors.greenAccent,
      );
    }

    final f = face;
    final us = uprightSize;
    if (f != null && us != null && us.width > 0 && us.height > 0) {
      final sx = size.width / us.width;
      final sy = size.height / us.height;
      double mapX(double x) => mirrorX ? size.width - x * sx : x * sx;
      final x1 = mapX(f.left);
      final x2 = mapX(f.left + f.width);
      canvas.drawRect(
        Rect.fromLTRB(math.min(x1, x2), f.top * sy, math.max(x1, x2),
            (f.top + f.height) * sy),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Colors.white38,
      );
    }
  }

  @override
  bool shouldRepaint(_GuidePainter old) => true;
}
