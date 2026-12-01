import 'package:flutter/material.dart';
import 'package:opennutritracker/core/presentation/widgets/media_source_sheet.dart';
import 'package:opennutritracker/features/clips/data/clip_service.dart';
import 'package:opennutritracker/features/clips/presentation/clip_player.dart';
import 'package:opennutritracker/features/clips/presentation/trim_clip_screen.dart';

/// Kilo: every way into the clip screens. Record and trim share the route
/// name [flow] so saving can pop back to the screen that started them.
abstract final class ClipRoutes {
  static const flow = 'clip-flow';

  static Route<void> _route(Widget child) => MaterialPageRoute<void>(
    settings: const RouteSettings(name: flow),
    fullscreenDialog: true,
    builder: (_) => child,
  );

  /// Asks where the video comes from, then opens the trim screen; saving
  /// returns here. Nothing happens when the sheet is dismissed.
  static Future<void> record(BuildContext context, ClipTarget target) async {
    final path = await MediaSourceSheet.pick(context, MediaKind.video);
    if (path == null || !context.mounted) return;
    await Navigator.of(
      context,
    ).push(_route(TrimClipScreen(target: target, path: path)));
  }

  /// "Record again": a new video replaces the current trim screen; dismissing
  /// keeps it.
  static Future<void> recordReplacing(
    BuildContext context,
    ClipTarget target,
  ) async {
    final path = await MediaSourceSheet.pick(context, MediaKind.video);
    if (path == null || !context.mounted) return;
    await Navigator.of(
      context,
    ).pushReplacement(_route(TrimClipScreen(target: target, path: path)));
  }

  static Future<void> trimReplacing(
    BuildContext context,
    ClipTarget target,
    String path,
  ) => Navigator.of(
    context,
  ).pushReplacement(_route(TrimClipScreen(target: target, path: path)));

  /// Pops every clip-flow screen.
  static void done(BuildContext context) =>
      Navigator.of(context).popUntil((r) => r.settings.name != flow);

  /// Plays a stored clip full screen. True when it was deleted.
  static Future<bool> play(
    BuildContext context,
    String clipId, {
    String? title,
  }) async {
    final r = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        fullscreenDialog: true,
        builder: (_) => ClipPlayerScreen(clipId: clipId, title: title),
      ),
    );
    return r ?? false;
  }
}
