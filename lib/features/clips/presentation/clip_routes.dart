import 'package:flutter/material.dart';
import 'package:opennutritracker/features/clips/data/clip_service.dart';
import 'package:opennutritracker/features/clips/presentation/clip_player.dart';
import 'package:opennutritracker/features/clips/presentation/record_set_screen.dart';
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

  /// Opens the camera for [target]; saving returns here.
  static Future<void> record(BuildContext context, ClipTarget target) =>
      Navigator.of(context).push(_route(RecordSetScreen(target: target)));

  static Future<void> recordReplacing(
    BuildContext context,
    ClipTarget target,
  ) => Navigator.of(
    context,
  ).pushReplacement(_route(RecordSetScreen(target: target)));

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
