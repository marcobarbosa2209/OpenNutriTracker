import 'dart:io';

import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/clips/data/clip_exporter.dart';
import 'package:opennutritracker/features/clips/domain/clip_math.dart';
import 'package:opennutritracker/features/train/data/train_dbo.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/presentation/bloc/active_workout_cubit.dart';
import 'package:path_provider/path_provider.dart';

/// Where a clip belongs: the set it is recorded for.
class ClipTarget {
  final String workoutId;
  final String workoutExerciseId;
  final String setId;
  final String exerciseId;

  /// "Barbell bent over row, set 2".
  final String title;

  /// "Set 2, 60 x 7" (shown on the trim screen; null when not known).
  final String? detail;

  const ClipTarget({
    required this.workoutId,
    required this.workoutExerciseId,
    required this.setId,
    required this.exerciseId,
    required this.title,
    this.detail,
  });
}

/// Stores, deletes and cleans up clips: the file under Documents
/// `clips/<workoutId>/<setId>.mp4` plus its [ClipDBO].
class ClipService {
  final TrainRepository _repo;
  final ClipExporter exporter;
  final Future<String> Function() _docs;
  final DateTime Function() _now;

  ClipService({
    required TrainRepository repo,
    required this.exporter,
    Future<String> Function()? documentsPath,
    DateTime Function()? now,
  }) : _repo = repo,
       _docs =
           documentsPath ??
           (() async => (await getApplicationDocumentsDirectory()).path),
       _now = now ?? DateTime.now;

  factory ClipService.fromLocator() => ClipService(
    repo: locator<TrainRepository>(),
    exporter: ChannelClipExporter(),
  );

  static String relativePath(String workoutId, String setId) =>
      'clips/$workoutId/$setId.mp4';

  Future<File> file(ClipDBO c) async => File('${await _docs()}/${c.localPath}');

  /// Trims, compresses and stores [input] for [target]; the original is
  /// deleted by the exporter. Returns the saved record.
  Future<ClipDBO> save({
    required ClipTarget target,
    required String input,
    required TrimRange range,
    required String quality,
  }) async {
    final rel = relativePath(target.workoutId, target.setId);
    final out = '${await _docs()}/$rel';
    final height = ClipMath.height(quality);
    final r = await exporter.export(
      input: input,
      output: out,
      startMs: range.startMs,
      endMs: range.endMs,
      height: height,
    );
    final clip = ClipDBO(
      id: target.setId,
      setId: target.setId,
      workoutId: target.workoutId,
      exerciseId: target.exerciseId,
      localPath: rel,
      durationMs: r.durationMs,
      bytes: r.bytes,
      height: height,
      recordedAt: _now(),
    );
    await _repo.saveClip(clip);
    return clip;
  }

  /// Deletes the file, the record and the set's link to it. Never the set.
  Future<void> delete(String clipId) async {
    final c = _repo.clip(clipId);
    if (c == null) return;
    try {
      final f = await file(c);
      if (await f.exists()) await f.delete();
    } catch (_) {}
    await _repo.deleteClip(clipId);
    await _unlink(c);
  }

  Future<void> _unlink(ClipDBO c) async {
    final active = locator.isRegistered<ActiveWorkoutCubit>()
        ? locator<ActiveWorkoutCubit>()
        : null;
    final w = active?.state.workout;
    if (active != null && w != null && w.id == c.workoutId) {
      for (final e in w.exercises) {
        for (final s in e.sets) {
          if (s.id == c.setId) await active.attachClip(e.id, s.id, null);
        }
      }
      return;
    }
    final stored = _repo.workoutById(c.workoutId);
    if (stored == null) return;
    final cleared = stored.copyWith(
      exercises: [
        for (final e in stored.exercises)
          e.copyWith(
            sets: [
              for (final s in e.sets)
                s.id == c.setId ? s.copyWith(clearClip: true) : s,
            ],
          ),
      ],
    );
    await _repo.saveWorkout(cleared);
  }

  /// Deletes clips older than [days] days (null = never). Returns how many.
  Future<int> cleanup(int? days) async {
    final ids = ClipMath.expired(_repo.clips(), _now(), days);
    for (final id in ids) {
      await delete(id);
    }
    return ids.length;
  }

  /// Count and bytes of the stored clips.
  ({int count, int bytes}) stats() {
    final all = _repo.clips();
    return (count: all.length, bytes: all.fold(0, (a, c) => a + c.bytes));
  }
}
