import 'dart:async';
import 'dart:convert';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/meal_photo_interpreter.dart';
import 'package:opennutritracker/features/label_scan/data/label_scan_config.dart';
import 'package:opennutritracker/features/label_scan/domain/label_frame.dart';
import 'package:opennutritracker/features/label_scan/domain/label_photo_preparer.dart';
import 'package:opennutritracker/features/label_scan/domain/label_reader.dart';
import 'package:opennutritracker/features/label_scan/presentation/label_scan_settings_screen.dart';
import 'package:opennutritracker/features/log_food/presentation/create_food_screen.dart';

/// Arguments for [LabelScanScreen]: the meal and day the scanned food will be
/// logged into after it has been checked.
class LabelScanArgs {
  final MealSlotEntity slot;
  final DateTime day;

  const LabelScanArgs({required this.slot, required this.day});
}

enum _Phase { idle, preparing, reading, failed }

/// Kilo: Label scan. An always-dark camera with a frame. The photo is cropped
/// to the frame and compressed with ONT's encoder before it is sent; the
/// result opens Create food in label mode to be checked.
class LabelScanScreen extends StatefulWidget {
  final LabelScanArgs args;

  // Replaced in tests, which have no camera, Keychain or network.
  final bool useCamera;
  final LabelScanSettings? settings;
  final http.Client? httpClient;
  final LabelPhotoPreparer? preparer;
  final Future<String?> Function()? pickPhoto;

  const LabelScanScreen({
    super.key,
    required this.args,
    this.useCamera = true,
    this.settings,
    this.httpClient,
    this.preparer,
    this.pickPhoto,
  });

  @override
  State<LabelScanScreen> createState() => _LabelScanScreenState();
}

class _LabelScanScreenState extends State<LabelScanScreen> {
  static final _log = Logger('LabelScanScreen');

  late final LabelScanSettings _settings =
      widget.settings ?? locator<LabelScanSettings>();
  late final http.Client _http = widget.httpClient ?? locator<http.Client>();
  late final LabelPhotoPreparer _preparer =
      widget.preparer ?? LabelPhotoPreparer();

  CameraController? _camera;
  bool _cameraFailed = false;
  _Phase _phase = _Phase.idle;
  MealPhoto? _photo;
  String? _errorTitle;
  String? _errorText;
  bool _errorResend = false;
  bool _sheetOpen = false;

  @override
  void initState() {
    super.initState();
    if (widget.useCamera) {
      unawaited(_initCamera());
    } else {
      _cameraFailed = true;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureKey());
  }

  @override
  void dispose() {
    unawaited(_camera?.dispose());
    super.dispose();
  }

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      final back = cameras.where(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      if (cameras.isEmpty) throw CameraException('none', 'No camera');
      final controller = CameraController(
        back.isNotEmpty ? back.first : cameras.first,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _camera = controller);
    } catch (e) {
      _log.info('Camera not available: ${e.runtimeType}');
      if (mounted) setState(() => _cameraFailed = true);
    }
  }

  /// Without a key there is nothing to send to: say so, and offer settings.
  Future<bool> _ensureKey() async {
    if (await _settings.isReady()) return true;
    if (!mounted || _sheetOpen) return false;
    _sheetOpen = true;
    final open = await showKSheet<bool>(
      context: context,
      title: 'Label scan needs a key',
      primary: Builder(
        builder: (ctx) => KButton(
          'Open label scan settings',
          block: true,
          semanticsId: 'label-scan-open-settings',
          onPressed: () => Navigator.of(ctx).pop(true),
        ),
      ),
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Label scan sends a small photo of the label to an AI provider '
            'you choose, using your own API key.',
            style: KType.body.copyWith(color: ctx.k.ink2),
          ),
          const SizedBox(height: KSpace.s4),
          KButton.neutral(
            'Not now',
            block: true,
            semanticsId: 'label-scan-not-now',
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          const SizedBox(height: KSpace.s3),
        ],
      ),
    );
    _sheetOpen = false;
    if (!mounted) return false;
    if (open == true) {
      await Navigator.of(context).push(
        MaterialPageRoute<bool>(
          builder: (_) => const LabelScanSettingsScreen(),
        ),
      );
      if (!mounted) return false;
      return _ensureKey();
    }
    unawaited(Navigator.of(context).maybePop());
    return false;
  }

  Future<void> _shutter() async {
    if (_phase != _Phase.idle) return;
    final camera = _camera;
    if (camera == null || !camera.value.isInitialized) return;
    if (!await _ensureKey()) return;
    try {
      final file = await camera.takePicture();
      final size = camera.value.previewSize;
      // Preview sizes are reported landscape; the screen is portrait.
      final imageAspect = size == null ? 3 / 4 : size.height / size.width;
      await _process(
        file.path,
        coverCrop(frameAspect: labelFrameAspect, imageAspect: imageAspect),
      );
    } catch (e) {
      _fail(
        'Could not take the photo',
        'Try again, or choose a photo from your library.',
      );
    }
  }

  Future<void> _gallery() async {
    if (_phase != _Phase.idle) return;
    if (!await _ensureKey()) return;
    try {
      final path = widget.pickPhoto != null
          ? await widget.pickPhoto!()
          : (await ImagePicker().pickImage(source: ImageSource.gallery))?.path;
      if (path == null) return;
      // A library photo is already framed by the person who took it: it is
      // compressed whole, not cut down to the live frame.
      await _process(path, const CropRect(0, 0, 1, 1));
    } catch (e) {
      _fail('Could not open the photo', 'Choose another photo.');
    }
  }

  Future<void> _process(String path, CropRect crop) async {
    setState(() => _phase = _Phase.preparing);
    final config = await _settings.current();
    if (config == null) {
      if (mounted) setState(() => _phase = _Phase.idle);
      await _ensureKey();
      return;
    }
    try {
      _photo = await _preparer.prepare(path, crop, provider: config.provider);
    } on LabelPhotoTooLarge {
      _fail(
        'The photo is too large to send',
        'It could not be made small enough. Take it again closer to the label.',
      );
      return;
    } catch (_) {
      _fail('Could not read that photo', 'Take another photo of the label.');
      return;
    }
    await _send(config);
  }

  Future<void> _send([LabelScanConfig? known]) async {
    final photo = _photo;
    if (photo == null) return _reset();
    final config = known ?? await _settings.current();
    if (config == null) return _reset();
    setState(() => _phase = _Phase.reading);
    try {
      final result = await LabelReader(
        config.client(_http),
      ).read(mediaType: photo.mediaType, base64Data: _base64(photo));
      if (!mounted) return;
      _open(result);
    } on MealInterpreterException catch (e) {
      _fail('Could not read the label', describeLabelFailure(e), resend: true);
    } on LabelParseException {
      _fail(
        'The label was not readable',
        'No values could be read. Fit the whole nutrition table in the frame '
            'and take it again.',
      );
    } catch (_) {
      _fail('Could not read the label', 'Try again.', resend: true);
    }
  }

  void _open(LabelResult r) {
    final navigator = Navigator.of(context);
    final host = Navigator.of(context, rootNavigator: true).context;
    final args = widget.args;
    navigator.pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => CreateFoodScreen(
          args: CreateFoodArgs(
            slot: args.slot,
            day: args.day,
            fromLabel: true,
            servingG: r.servingG,
            perServing: r.perServing,
            kcal: r.kcal,
            fat: r.fatG,
            saturatedFat: r.saturatedFatG,
            carbs: r.carbsG,
            sugars: r.sugarsG,
            fibre: r.fibreG,
            protein: r.proteinG,
            saltG: r.saltG,
          ),
        ),
      ),
    );
    if (r.energyFromKj) {
      showKToast(host, 'Energy was printed in kJ and converted to kcal.');
    }
  }

  void _fail(String title, String text, {bool resend = false}) {
    if (!mounted) return;
    setState(() {
      _phase = _Phase.failed;
      _errorTitle = title;
      _errorText = text;
      _errorResend = resend && _photo != null;
    });
  }

  void _reset() {
    if (!mounted) return;
    setState(() {
      _phase = _Phase.idle;
      _photo = null;
    });
  }

  static String _base64(MealPhoto photo) => base64Encode(photo.bytes);

  @override
  Widget build(BuildContext context) {
    // Always dark, whatever the app theme: the tokens resolve to dark here.
    return Theme(
      data: buildKiloTheme(Brightness.dark),
      child: Builder(builder: _body),
    );
  }

  Widget _body(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final k = context.k;
    final busy = _phase == _Phase.preparing || _phase == _Phase.reading;
    return Scaffold(
      backgroundColor: KiloPrimitives.grey1000,
      body: Padding(
        padding: EdgeInsets.fromLTRB(
          KLayout.margin,
          top < KLayout.statusBar ? KLayout.statusBar : top,
          KLayout.margin,
          (bottom > 0 ? bottom : KSpace.s3) + KSpace.s3,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Transform.translate(
                offset: const Offset(-10, 0),
                child: KIconButton(
                  icon: KIcons.x,
                  label: 'Close',
                  color: KiloPrimitives.grey0,
                  semanticsId: 'label-scan-close',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: LayoutBuilder(
                  builder: (context, c) {
                    var w = c.maxWidth - 2 * KSpace.s12;
                    var h = w / labelFrameAspect;
                    final room = c.maxHeight - KSpace.s16 * 1.5;
                    if (h > room) {
                      h = room;
                      w = h * labelFrameAspect;
                    }
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_phase != _Phase.failed) ...[
                          _Frame(
                            width: w,
                            height: h,
                            camera: _camera,
                            cameraFailed: _cameraFailed,
                            busy: busy,
                          ),
                          const SizedBox(height: KSpace.s4),
                        ],
                        _Caption(
                          phase: _phase,
                          bytes: _photo?.bytes.length,
                          title: _errorTitle,
                          text: _errorText,
                          onRetry: _errorResend ? _send : _reset,
                          retryLabel: _errorResend
                              ? 'Try again'
                              : 'Take another photo',
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            Center(
              child: Semantics(
                button: true,
                enabled: !busy,
                identifier: 'label-scan-shutter',
                label: 'Take photo of the label',
                excludeSemantics: true,
                child: KPressable(
                  onTap: busy ? null : _shutter,
                  child: Container(
                    width: KSpace.s16 + KSpace.s2,
                    height: KSpace.s16 + KSpace.s2,
                    padding: const EdgeInsets.all(KSpace.s1),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: KiloPrimitives.grey0,
                        width: KSize.hairline * 4,
                      ),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: busy ? k.track : KiloPrimitives.grey50,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: KSpace.s2),
            Center(
              child: KButton.ghost(
                'Choose a photo instead',
                icon: KIcons.images,
                semanticsId: 'label-scan-gallery',
                onPressed: busy ? null : _gallery,
              ),
            ),
            const SizedBox(height: KSpace.s2),
            Text(
              'Works when there is no barcode. The photo is cropped to the '
              'frame and made smaller, then read by your AI provider.',
              textAlign: TextAlign.center,
              style: KType.label.copyWith(color: k.ink2),
            ),
          ],
        ),
      ),
    );
  }
}

class _Frame extends StatelessWidget {
  final double width;
  final double height;
  final CameraController? camera;
  final bool cameraFailed;
  final bool busy;

  const _Frame({
    required this.width,
    required this.height,
    required this.camera,
    required this.cameraFailed,
    required this.busy,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final controller = camera;
    Widget inner;
    if (busy) {
      inner = Padding(
        padding: const EdgeInsets.all(KSpace.s6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: const [
            KSkeleton.line(width: 140, height: 16),
            SizedBox(height: KSpace.s4),
            KSkeleton.line(height: 12),
            SizedBox(height: KSpace.s3),
            KSkeleton.line(height: 12),
            SizedBox(height: KSpace.s3),
            KSkeleton.line(width: 180, height: 12),
            SizedBox(height: KSpace.s3),
            KSkeleton.line(height: 12),
          ],
        ),
      );
    } else if (controller != null && controller.value.isInitialized) {
      final size = controller.value.previewSize ?? const Size(4, 3);
      inner = FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: size.height,
          height: size.width,
          child: CameraPreview(controller),
        ),
      );
    } else {
      inner = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(KIcons.scan, size: 40, color: KiloPrimitives.grey0),
          const SizedBox(height: KSpace.s2),
          Text(
            cameraFailed ? 'Camera not available' : 'Camera',
            style: KType.callout.copyWith(color: k.ink),
          ),
        ],
      );
    }
    return Semantics(
      identifier: 'label-scan-frame',
      label: 'Frame for the nutrition label',
      child: Container(
        width: width,
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(KRadius.xl),
          border: Border.all(
            color: KiloPrimitives.grey0,
            width: KSize.hairline * 2,
          ),
        ),
        child: inner,
      ),
    );
  }
}

class _Caption extends StatelessWidget {
  final _Phase phase;
  final int? bytes;
  final String? title;
  final String? text;
  final VoidCallback onRetry;
  final String retryLabel;

  const _Caption({
    required this.phase,
    required this.bytes,
    required this.title,
    required this.text,
    required this.onRetry,
    required this.retryLabel,
  });

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    switch (phase) {
      case _Phase.failed:
        return KErrorState(
          title: title ?? 'Something went wrong',
          text: text ?? '',
          onRetry: onRetry,
          retryLabel: retryLabel,
        );
      case _Phase.preparing:
        return Semantics(
          liveRegion: true,
          child: Text(
            'Cropping and shrinking the photo',
            style: KType.body.copyWith(color: k.ink),
          ),
        );
      case _Phase.reading:
        return Semantics(
          liveRegion: true,
          child: Column(
            children: [
              Text(
                'Reading the label',
                style: KType.body.copyWith(color: k.ink),
              ),
              if (bytes != null)
                Text(
                  'Sending a ${(bytes! / 1024).round()} KB photo',
                  style: KType.label.copyWith(color: k.ink2),
                ),
            ],
          ),
        );
      case _Phase.idle:
        return Text(
          'Fit the nutrition table inside the frame',
          style: KType.body.copyWith(color: k.ink),
        );
    }
  }
}
