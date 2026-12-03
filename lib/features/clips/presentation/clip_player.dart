import 'dart:io';

import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/clips/data/clip_service.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:video_player/video_player.dart';

/// Kilo: full-screen clip player. Muted, loops, Close, and Delete clip
/// (asks first). Pops true when the clip was deleted.
class ClipPlayerScreen extends StatefulWidget {
  final String clipId;
  final String? title;

  const ClipPlayerScreen({super.key, required this.clipId, this.title});

  @override
  State<ClipPlayerScreen> createState() => _ClipPlayerScreenState();
}

class _ClipPlayerScreenState extends State<ClipPlayerScreen> {
  final ClipService _service = ClipService.fromLocator();
  VideoPlayerController? _video;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final clip = locator<TrainRepository>().clip(widget.clipId);
    if (clip == null) return setState(() => _failed = true);
    final f = await _service.file(clip);
    if (!await f.exists()) return _fail();
    final v = VideoPlayerController.file(
      File(f.path),
      // Silent clips: never stop his music (mix with other audio).
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    try {
      await v.initialize();
      await v.setVolume(0);
      await v.setLooping(true);
      await v.play();
    } catch (_) {
      await v.dispose();
      return _fail();
    }
    if (!mounted) return v.dispose();
    setState(() => _video = v);
  }

  void _fail() {
    if (mounted) setState(() => _failed = true);
  }

  @override
  void dispose() {
    _video?.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final nav = Navigator.of(context);
    final overlay = Navigator.of(context, rootNavigator: true).context;
    final ok = await showKSheet<bool>(
      context: context,
      title: 'Delete clip?',
      builder: (ctx) => Text(
        'The video is removed from this iPhone. The set stays.',
        style: KType.body.copyWith(color: ctx.k.ink2),
      ),
      primary: Builder(
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KButton.danger(
              'Delete clip',
              block: true,
              semanticsId: 'clip-delete-confirm',
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
            const SizedBox(height: KSpace.s2),
            KButton.neutral(
              'Keep clip',
              block: true,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _video?.pause();
    await _service.delete(widget.clipId);
    nav.pop(true);
    if (overlay.mounted) showKToast(overlay, 'Clip deleted');
  }

  @override
  Widget build(BuildContext context) {
    final dark = KiloColors.dark;
    return Theme(
      data: buildKiloTheme(Brightness.dark),
      child: Builder(
        builder: (context) {
          final top = MediaQuery.paddingOf(context).top;
          final bottom = MediaQuery.paddingOf(context).bottom;
          final v = _video;
          return Scaffold(
            backgroundColor: dark.bg,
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
                          label: 'Close clip',
                          semanticsId: 'clip-close',
                          color: dark.ink,
                          onPressed: () => Navigator.of(context).pop(false),
                        ),
                        Expanded(
                          child: Text(
                            widget.title ?? '',
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: KType.headline.copyWith(color: dark.ink),
                          ),
                        ),
                        const SizedBox(width: KSize.tapMin),
                      ],
                    ),
                  ),
                  const SizedBox(height: KSpace.s4),
                  Expanded(
                    child: Center(
                      child: _failed
                          ? Text(
                              'This clip could not be opened.',
                              style: KType.body.copyWith(color: dark.ink2),
                            )
                          : v == null
                          ? const SizedBox.shrink()
                          : AspectRatio(
                              aspectRatio: v.value.aspectRatio,
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(KRadius.lg),
                                child: VideoPlayer(v),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: KSpace.s4),
                  KButton.neutral(
                    'Delete clip',
                    block: true,
                    icon: KIcons.trash,
                    semanticsId: 'clip-delete',
                    onPressed: _delete,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
