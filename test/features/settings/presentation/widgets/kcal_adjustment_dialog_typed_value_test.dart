import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/profile/presentation/bloc/profile_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/bloc/settings_bloc.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/kcal_adjustment_dialog.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../../../../fixture/user_entity_fixtures.dart';
import '../../../../helpers/fake_reload_blocs.dart';
import '../../../../helpers/test_l10n.dart';

class _FakeSettingsBloc extends Fake implements SettingsBloc {
  final List<double> savedAdjustments = [];

  /// The adjustment the dialog opens with, in kcal.
  double storedAdjustment = 0;

  @override
  Future<double> getKcalAdjustment() async => storedAdjustment;

  @override
  Future<void> setKcalAdjustment(double kcalAdjustment) async {
    savedAdjustments.add(kcalAdjustment);
  }

  @override
  Future<DateTime> getCurrentLogicalDay() async => DateTime(2026, 10, 10);

  @override
  Future<void> updateTrackedDay(DateTime day) async {}

  @override
  void add(SettingsEvent event) {}
}

class _FakeProfileBloc extends Fake implements ProfileBloc {
  @override
  Future<UserEntity> getUser() async =>
      UserEntityFixtures.youngSedentaryMaleWantingToMaintainWeight;
}

class _FakeHomeBloc extends Fake implements HomeBloc {
  @override
  void add(HomeEvent event) {}
}

void main() {
  late _FakeSettingsBloc settingsBloc;

  setUp(() {
    settingsBloc = _FakeSettingsBloc();
    // Save reloads the Diary and Trends through the locator (#1359).
    ReloadRecorder().register();
  });

  tearDown(() async => locator.reset());

  Future<void> openDialog(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [S.delegate],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => KcalAdjustmentDialog(
                  settingsBloc: settingsBloc,
                  profileBloc: _FakeProfileBloc(),
                  homeBloc: _FakeHomeBloc(),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  // #1347: typing a value and tapping OK without the keyboard's Done key
  // used to save the slider's last value instead of the typed one.
  testWidgets(
    'saves the typed kcal adjustment when OK is tapped without Done',
    (tester) async {
      await openDialog(tester);

      await tester.enterText(find.byType(TextField), '250');
      await tester.tap(find.text(l10nEn.dialogOKLabel));
      await tester.pumpAndSettle();

      expect(settingsBloc.savedAdjustments, [250]);
      expect(find.byType(KcalAdjustmentDialog), findsNothing);
    },
  );

  // #1324: the iOS number pad has no return key. Once the keyboard is
  // dismissed, the slider has to show the typed value.
  testWidgets('applies a typed value when the field loses focus', (
    tester,
  ) async {
    await openDialog(tester);

    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '250');
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();

    expect(tester.widget<Slider>(find.byType(Slider)).value, 250);
  });

  testWidgets('an unedited field applies nothing when it loses focus', (
    tester,
  ) async {
    settingsBloc.storedAdjustment = 100;
    await openDialog(tester);

    await tester.tap(find.byType(TextField));
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.tap(find.text(l10nEn.dialogOKLabel));
    await tester.pumpAndSettle();

    expect(settingsBloc.savedAdjustments, [100]);
  });

  testWidgets('clamps a typed adjustment to the slider range on OK', (
    tester,
  ) async {
    await openDialog(tester);

    await tester.enterText(find.byType(TextField), '5000');
    await tester.tap(find.text(l10nEn.dialogOKLabel));
    await tester.pumpAndSettle();

    expect(settingsBloc.savedAdjustments, [1000]);
  });

  testWidgets('keeps the stored adjustment when the typed value is empty', (
    tester,
  ) async {
    settingsBloc.storedAdjustment = 100;
    await openDialog(tester);

    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text(l10nEn.dialogOKLabel));
    await tester.pumpAndSettle();

    expect(settingsBloc.savedAdjustments, [100]);
  });
}
