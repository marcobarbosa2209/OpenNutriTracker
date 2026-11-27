import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/user_repository.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_breakdown_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_kcal_goal_usecase.dart';
import 'package:opennutritracker/core/utils/calc/calorie_goal_calc.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';

/// Logged activities never change the day's calorie goal: the goal use case
/// has no activity input at all, and the transparency breakdown reports no
/// activity contribution, whatever was logged (even between midnight and the
/// day boundary, which used to be a source of mismatches, #586).
class _FakeUserRepository extends Fake implements UserRepository {
  final UserEntity user;

  _FakeUserRepository(this.user);

  @override
  Future<UserEntity> getUserData() async => user;
}

class _FakeConfigRepository extends Fake implements ConfigRepository {
  final ConfigEntity config;

  _FakeConfigRepository(this.config);

  @override
  Future<ConfigEntity> getConfig() async => config;
}

void main() {
  final beforeBoundary = DateTime(2026, 7, 20, 2, 0);

  final user = UserEntity(
    birthday: DateTime(1984, 3, 2),
    heightCM: 172.0,
    weightKG: 74.5,
    gender: UserGenderEntity.female,
    goal: UserWeightGoalEntity.loseWeight,
    pal: UserPALEntity.lowActive,
    weeklyWeightGoalKg: -0.25,
    targetWeightKg: 70.0,
    caloriesTaperEnabled: false,
  );

  const config = ConfigEntity(
    false,
    false,
    false,
    AppThemeEntity.system,
    dayStartOffsetHours: 6,
  );

  late GetKcalGoalUsecase kcalGoalUsecase;
  late GetKcalGoalBreakdownUsecase breakdownUsecase;

  setUp(() {
    DayBoundaryCalc.clock = () => beforeBoundary;
    addTearDown(() => DayBoundaryCalc.clock = DateTime.now);

    final userRepo = _FakeUserRepository(user);
    final configRepo = _FakeConfigRepository(config);
    kcalGoalUsecase = GetKcalGoalUsecase(userRepo, configRepo);
    breakdownUsecase = GetKcalGoalBreakdownUsecase(userRepo, configRepo);
  });

  test('the kcal goal ignores activities: it is the base goal', () async {
    final goal = await kcalGoalUsecase.getKcalGoal();

    expect(
      goal,
      CalorieGoalCalc.getTotalKcalGoal(
        user,
        0,
        kcalUserAdjustment: config.userKcalAdjustment,
        caloriesTaperEnabled: user.caloriesTaperEnabled,
      ),
    );
  });

  test('the breakdown reports no activity contribution', () async {
    final breakdown = await breakdownUsecase.getBreakdown();

    expect(breakdown.activityKcal, 0);
  });

  test('goal and breakdown agree', () async {
    final breakdown = await breakdownUsecase.getBreakdown();
    final goal = await kcalGoalUsecase.getKcalGoal();

    expect(breakdown.totalKcalGoal, goal);
  });
}
