import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/clips/presentation/clip_routes.dart';
import 'package:opennutritracker/features/train/data/train_repository.dart';
import 'package:opennutritracker/features/train/domain/train_entities.dart';
import 'package:opennutritracker/features/train/domain/workout_math.dart';
import 'package:opennutritracker/features/train/presentation/train_routes.dart';
import 'package:opennutritracker/features/train/presentation/workout_format.dart';
import 'package:opennutritracker/features/train/presentation/workout_still.dart';

/// What a finished workout lifted, compared with last time. Warm-up sets
/// are never counted. With [saved] (just finished) it ends in "Save
/// workout"; opened from history it shows the workout's name and offers
/// "Delete workout".
class WorkoutSummaryScreen extends StatelessWidget {
  final String workoutId;
  final bool saved;

  const WorkoutSummaryScreen({
    super.key,
    required this.workoutId,
    this.saved = false,
  });

  /// "240 kg more than Monday", or null with nothing to compare.
  static String? comparison(Workout w, List<Workout> history) {
    final prev = previousOf(w, history);
    if (prev == null) return null;
    final diff = WorkoutMath.workoutVolume(w) - WorkoutMath.workoutVolume(prev);
    final day = WorkoutFormat.weekday(prev.startedAt);
    if (diff.round() == 0) return 'Same as $day';
    return '${KFormat.kg(diff.abs().round())} '
        '${diff > 0 ? 'more' : 'less'} than $day';
  }

  /// The workout before [w] of the same routine (else the same name).
  static Workout? previousOf(Workout w, List<Workout> history) {
    final before =
        history
            .where(
              (x) =>
                  x.finishedAt != null &&
                  x.id != w.id &&
                  x.startedAt.isBefore(w.startedAt) &&
                  (w.routineId != null
                      ? x.routineId == w.routineId
                      : x.routineId == null && x.name == w.name),
            )
            .toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return before.firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final repo = locator<TrainRepository>();
    return StreamBuilder<void>(
      stream: repo.changes,
      builder: (context, _) => _body(context, repo),
    );
  }

  Widget _body(BuildContext context, TrainRepository repo) {
    final w = repo.workoutById(workoutId);
    if (w == null) {
      return KPage(
        topBar: const KTopBar(),
        children: [
          KErrorState(
            title: 'This workout is gone.',
            text: 'It was deleted. Go back to Train.',
            onRetry: () => Navigator.of(context).maybePop(),
            retryLabel: 'Go back',
          ),
        ],
      );
    }
    final history = repo.finishedWorkouts();
    return _Summary(workout: w, history: history, saved: saved, repo: repo);
  }
}

class _Summary extends StatelessWidget {
  final Workout workout;
  final List<Workout> history;
  final bool saved;
  final TrainRepository repo;

  const _Summary({
    required this.workout,
    required this.history,
    required this.saved,
    required this.repo,
  });

  Future<void> _delete(BuildContext context) async {
    final ok = await showKSheet<bool>(
      context: context,
      title: 'Delete workout?',
      builder: (ctx) => Text(
        'This removes ${workout.name} and its sets from your history.',
        style: KType.body.copyWith(color: ctx.k.ink2),
      ),
      primary: Builder(
        builder: (ctx) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KButton.danger(
              'Delete workout',
              block: true,
              semanticsId: 'workout-delete-confirm',
              onPressed: () => Navigator.of(ctx).pop(true),
            ),
            const SizedBox(height: KSpace.s2),
            KButton.neutral(
              'Keep workout',
              block: true,
              onPressed: () => Navigator.of(ctx).pop(false),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final overlay = Navigator.of(context, rootNavigator: true).context;
    await repo.deleteWorkout(workout.id);
    if (!context.mounted) return;
    Navigator.of(context).maybePop();
    showKToast(
      overlay,
      'Workout deleted',
      actionLabel: 'Undo',
      onAction: () => repo.restoreWorkout(workout.id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    final w = workout;
    final volume = WorkoutMath.workoutVolume(w);
    final sets = WorkoutMath.workoutSetCount(w);
    final minutes = w.duration.inMinutes;
    final compare = WorkoutSummaryScreen.comparison(w, history);
    final earlier = history.where((x) => x.startedAt.isBefore(w.startedAt));

    final clips = <(WorkoutExercise, int, int, String)>[];
    for (final e in w.exercises) {
      var n = 0;
      for (final s in [...e.warmups, ...e.workingSlots]) {
        if (!s.isWarmup) n++;
        final c = s.clipId == null ? null : repo.clip(s.clipId!);
        if (c != null) {
          clips.add((
            e,
            s.isWarmup ? 0 : n,
            (c.durationMs / 1000).round(),
            c.id,
          ));
        }
      }
    }

    final note = KType.label.copyWith(color: k.ink2);
    return KPage(
      topBar: const KTopBar(),
      actionBar: saved
          ? KActionBar(
              children: [
                KButton(
                  'Save workout',
                  block: true,
                  semanticsId: 'workout-save',
                  onPressed: () =>
                      Navigator.of(context).popUntil((r) => r.isFirst),
                ),
              ],
            )
          : null,
      children: [
        KScreenTitle(
          saved ? '${w.name} finished' : w.name,
          label: '${WorkoutFormat.date(w.startedAt)}. $minutes min',
        ),
        KCascade(
          gap: KLayout.section,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                KStat(
                  label: 'Lifted',
                  value: KFormat.integer(volume),
                  unit: 'kg',
                  sub: compare,
                ),
                const SizedBox(height: KSpace.s5),
                Row(
                  children: [
                    KStat(label: 'Sets', value: '$sets', style: KType.numMd),
                    const SizedBox(width: KSpace.s10),
                    KStat(
                      label: 'Exercises',
                      value: '${w.exercises.length}',
                      style: KType.numMd,
                    ),
                    const SizedBox(width: KSpace.s10),
                    KStat(
                      label: 'Time',
                      value: '$minutes',
                      unit: 'min',
                      style: KType.numMd,
                    ),
                  ],
                ),
              ],
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const KSectionHead('Exercises'),
                KList(
                  children: [
                    for (final e in w.exercises)
                      _ExerciseLine(
                        exercise: e,
                        previous: WorkoutMath.sessionsOf(
                          e.exerciseId,
                          earlier,
                        ).firstOrNull?.topSet,
                      ),
                  ],
                ),
              ],
            ),
            if (clips.isNotEmpty)
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const KSectionHead('Clips'),
                  const SizedBox(height: KSpace.s3),
                  Wrap(
                    spacing: KSpace.s3,
                    runSpacing: KSpace.s4,
                    children: [
                      for (final (e, n, c, clipId) in clips)
                        SizedBox(
                          width: 104,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              KClip(
                                seconds: c,
                                large: true,
                                label: 'Play clip, ${KClip.format(c)}',
                                semanticsId: 'summary-clip-$clipId',
                                onTap: () => ClipRoutes.play(
                                  context,
                                  clipId,
                                  title: n == 0
                                      ? '${e.exerciseName}, warm-up'
                                      : '${e.exerciseName}, set $n',
                                ),
                              ),
                              const SizedBox(height: KSpace.s2),
                              Text(
                                n == 0
                                    ? '${e.exerciseName}, warm-up'
                                    : '${e.exerciseName}, set $n',
                                style: KType.caption.copyWith(color: k.ink2),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: KSpace.s3),
                  Text(
                    'Each clip stays with its set. Find them in the exercise '
                    'history.',
                    style: note,
                  ),
                ],
              ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Warm-up sets are not counted in weight lifted, sets or '
                  'best sets.',
                  style: note,
                ),
                const SizedBox(height: KSpace.s1),
                Text('Workouts do not change your calorie goal.', style: note),
                if (!saved) ...[
                  const SizedBox(height: KSpace.s4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: KButton.ghost(
                      'Delete workout',
                      semanticsId: 'workout-delete',
                      onPressed: () => _delete(context),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _ExerciseLine extends StatelessWidget {
  final WorkoutExercise exercise;
  final SetFigure? previous;

  const _ExerciseLine({required this.exercise, required this.previous});

  @override
  Widget build(BuildContext context) {
    final e = exercise;
    final top = WorkoutMath.topSet(e);
    final count = WorkoutMath.setCount(e);
    final parts = <String>[
      if (top != null) 'Best set ${KFormat.set(top.weightKg, top.reps)}',
      if (previous != null)
        'Last time ${KFormat.set(previous!.weightKg, previous!.reps)}',
    ];
    return KRow(
      lead: WorkoutStill(e.exerciseId),
      title: e.exerciseName,
      sub: parts.isEmpty ? 'Warm-up only' : parts.join('. '),
      trailing: KRowValue('$count', unit: count == 1 ? 'set' : 'sets'),
      semanticsId: 'summary-exercise-${e.exerciseId}',
      onTap: () => TrainRoutes.exercise(context, e.exerciseId),
    );
  }
}
