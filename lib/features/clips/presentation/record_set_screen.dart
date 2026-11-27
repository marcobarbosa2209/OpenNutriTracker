import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/features/clips/data/clip_service.dart';
import 'package:opennutritracker/features/clips/domain/clip_math.dart';
import 'package:opennutritracker/features/clips/presentation/clip_routes.dart';

/// Kilo: RecordSet. A dark camera screen (dark in both themes) that records
/// video only, no sound. Stop opens TrimClip. Without a camera (or
/// permission) it offers to choose a video instead.
class RecordSetScreen extends StatefulWidget {
  final ClipTarget target;

  const RecordSetScreen({super.key, required this.target});

  @override
  State<RecordSetScreen> createState() => _RecordSetScreenState();
}

class _RecordSetScreenState extends State<RecordSetScreen> {
  CameraController? _camera;
  bool _loading = true;
  String? _problem;
  bool _recording = false;
  bool _busy = false;
  final _watch = Stopwatch();
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        return _fail('This device has no camera.');
      }
      final back = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cams.first,
      );
      final c = CameraController(
        back,
        ResolutionPreset.high,
        enableAudio: false,
      );
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() {
        _camera = c;
        _loading = false;
      });
    } on CameraException catch (e) {
      _fail(
        e.code.contains('AccessDenied')
            ? 'Camera access is off. Turn it on in Settings, or choose a '
                  'video you already have.'
            : 'The camera did not start.',
      );
    } catch (_) {
      _fail('The camera did not start.');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _problem = message;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _camera?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    final c = _camera;
    if (c == null || _busy) return;
    _busy = true;
    try {
      if (!_recording) {
        await c.startVideoRecording();
        _watch
          ..reset()
          ..start();
        _tick = Timer.periodic(
          const Duration(milliseconds: 250),
          (_) => setState(() {}),
        );
        setState(() => _recording = true);
      } else {
        final file = await c.stopVideoRecording();
        _watch.stop();
        _tick?.cancel();
        setState(() => _recording = false);
        if (!mounted) return;
        await ClipRoutes.trimReplacing(context, widget.target, file.path);
      }
    } catch (_) {
      _tick?.cancel();
      _watch.stop();
      if (mounted) {
        setState(() => _recording = false);
        showKToast(context, 'Recording failed. Try again.');
      }
    } finally {
      _busy = false;
    }
  }

  Future<void> _choose() async {
    final x = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (x == null || !mounted) return;
    await ClipRoutes.trimReplacing(context, widget.target, x.path);
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: buildKiloTheme(Brightness.dark),
      child: Builder(builder: _build),
    );
  }

  Widget _build(BuildContext context) {
    final k = context.k;
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: k.bg,
      body: Padding(
        padding: EdgeInsets.fromLTRB(
          KLayout.margin,
          top < KLayout.statusBar ? KLayout.statusBar : top,
          KLayout.margin,
          bottom + KSpace.s6,
        ),
        child: Column(
          children: [
            SizedBox(
              height: KSize.tapMin,
              child: Row(
                children: [
                  KIconButton(
                    icon: KIcons.x,
                    label: 'Close camera',
                    semanticsId: 'record-close',
                    color: k.ink,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Expanded(
                    child: Text(
                      widget.target.title,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KType.headline.copyWith(color: k.ink),
                    ),
                  ),
                  const SizedBox(width: KSize.tapMin),
                ],
              ),
            ),
            const SizedBox(height: KSpace.s4),
            Expanded(child: _frame(k)),
            const SizedBox(height: KSpace.s5),
            if (_problem == null) ..._controls(k),
          ],
        ),
      ),
    );
  }

  Widget _frame(KiloColors k) {
    final c = _camera;
    Widget inner;
    if (_loading) {
      inner = Center(
        child: Text(
          'Starting camera',
          style: KType.body.copyWith(color: k.ink2),
        ),
      );
    } else if (_problem != null) {
      inner = Padding(
        padding: const EdgeInsets.all(KSpace.s5),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(KIcons.cameraSlash, size: 32, color: k.ink2),
            const SizedBox(height: KSpace.s3),
            Text('No camera', style: KType.headline.copyWith(color: k.ink)),
            const SizedBox(height: KSpace.s1),
            Text(_problem!, style: KType.body.copyWith(color: k.ink2)),
            const SizedBox(height: KSpace.s5),
            KButton.neutral(
              'Choose a video instead',
              semanticsId: 'record-choose-video',
              onPressed: _choose,
            ),
          ],
        ),
      );
    } else {
      inner = ClipRRect(
        borderRadius: BorderRadius.circular(KRadius.xl),
        child: FittedBox(
          fit: BoxFit.cover,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: c!.value.previewSize?.height ?? 1,
            height: c.value.previewSize?.width ?? 1,
            child: CameraPreview(c),
          ),
        ),
      );
    }
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: k.bgSunken,
        borderRadius: BorderRadius.circular(KRadius.xl),
      ),
      child: inner,
    );
  }

  List<Widget> _controls(KiloColors k) {
    final ms = _watch.elapsedMilliseconds;
    return [
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_recording) ...[
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(color: k.over, shape: BoxShape.circle),
            ),
            const SizedBox(width: KSpace.s3),
          ],
          Text(
            ClipMath.clock(_recording ? ms : 0),
            style: KType.numLg.copyWith(color: k.ink),
          ),
        ],
      ),
      const SizedBox(height: KSpace.s2),
      Text(
        _recording ? 'Recording. Tap to stop.' : 'Tap to start. No sound.',
        style: KType.body.copyWith(color: k.ink2),
      ),
      const SizedBox(height: KSpace.s4),
      Semantics(
        identifier: 'record-toggle',
        button: true,
        label: _recording ? 'Stop recording' : 'Start recording',
        child: GestureDetector(
          onTap: _camera == null ? null : _toggle,
          child: Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: k.ink, width: 4),
            ),
            child: AnimatedContainer(
              duration: KMotion.tint,
              width: _recording ? 28 : 54,
              height: _recording ? 28 : 54,
              decoration: BoxDecoration(
                // The one red of the product besides "over" (design system).
                color: KiloPrimitives.red600,
                borderRadius: BorderRadius.circular(_recording ? 6 : 27),
              ),
            ),
          ),
        ),
      ),
    ];
  }
}
