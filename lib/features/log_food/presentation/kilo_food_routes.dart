import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/meal_slot_entity.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/presentation/screens/bulk_add_screen.dart';
import 'package:opennutritracker/features/add_meal/presentation/widgets/quick_add_bottom_sheet.dart';
import 'package:opennutritracker/features/edit_meal/presentation/edit_meal_screen.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';
import 'package:opennutritracker/features/log_food/presentation/add_food_screen.dart';
import 'package:opennutritracker/features/log_food/presentation/food_detail_screen.dart';
import 'package:opennutritracker/features/recipes/presentation/screens/recipe_builder_screen.dart';
import 'package:opennutritracker/features/scanner/scanner_screen.dart';

/// Kilo: every way into the food-logging screens, in one place, so the
/// screens that are rebuilt later in Phase 3 change here only.
abstract final class KiloFoodRoutes {
  static Future<void> addFood(
    BuildContext context, {
    required MealSlotEntity slot,
    required DateTime day,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => AddFoodScreen(
        args: AddFoodArgs(slot: slot, day: day),
      ),
    ),
  );

  /// Opens a food to log it.
  static Future<void> openFood(
    BuildContext context, {
    required MealEntity meal,
    required MealSlotEntity slot,
    required DateTime day,
    FoodToLog? usual,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => FoodDetailScreen(
        args: FoodDetailArgs(meal: meal, slot: slot, day: day, usual: usual),
      ),
    ),
  );

  /// Opens a logged food to change its amount or remove it.
  static Future<void> editIntake(
    BuildContext context, {
    required IntakeEntity intake,
    required MealSlotEntity slot,
  }) => Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => FoodDetailScreen(
        args: FoodDetailArgs(
          meal: intake.meal,
          slot: slot,
          day: intake.dateTime,
          intake: intake,
        ),
      ),
    ),
  );

  /// Scans a barcode and opens the food it finds.
  static Future<void> scanBarcode(
    BuildContext context, {
    required MealSlotEntity slot,
    required DateTime day,
  }) async {
    final meal = await Navigator.of(context).pushNamed(
      NavigationOptions.scannerRoute,
      arguments: ScannerScreenArguments.pick(),
    );
    if (meal is MealEntity && context.mounted) {
      await openFood(context, meal: meal, slot: slot, day: day);
    }
  }

  /// Label scan arrives in Phase 7.
  static void scanLabel(BuildContext context) => showKToast(
    context,
    'Label scan needs an AI key. It arrives with Label scan settings.',
  );

  static Future<void> voice(
    BuildContext context, {
    required MealSlotEntity slot,
    required DateTime day,
  }) => Navigator.of(context).pushNamed(
    NavigationOptions.bulkAddRoute,
    arguments: BulkAddScreenArguments(slot.legacyType, day),
  );

  static Future<void> quickAdd(
    BuildContext context, {
    required MealSlotEntity slot,
    required DateTime day,
  }) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => QuickAddBottomSheet(intakeType: slot.legacyType, day: day),
  );

  static Future<void> createFood(
    BuildContext context, {
    required MealSlotEntity slot,
    required DateTime day,
  }) => Navigator.of(context).pushNamed(
    NavigationOptions.editMealRoute,
    arguments: EditMealScreenArguments(
      day,
      MealEntity.empty(),
      slot.legacyType,
    ),
  );

  static Future<void> newRecipe(BuildContext context) =>
      Navigator.of(context).pushNamed(
        NavigationOptions.recipeBuilderRoute,
        arguments: const RecipeBuilderArguments(),
      );
}
