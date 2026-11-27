import 'package:get_it/get_it.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/calendar_day_bloc.dart';
import 'package:opennutritracker/features/diary/presentation/bloc/diary_bloc.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/log_food/domain/log_food_usecase.dart';
import 'package:opennutritracker/features/today/presentation/bloc/today_cubit.dart';

/// Kilo registrations, kept out of ONT's locator.dart. Called at the end of
/// `initLocator()`.
void initKiloLocator(GetIt locator) {
  locator.registerLazySingleton<LogFoodUsecase>(
    () => LogFoodUsecase(
      locator(),
      locator(),
      locator(),
      locator(),
      locator(),
      locator(),
      onChanged: () => refreshAfterFoodWrite(locator),
    ),
  );
}

/// Refreshes every screen that shows logged food. ONT's blocs stay until
/// their screens are gone; Today reloads directly so it never waits on them.
void refreshAfterFoodWrite(GetIt locator) {
  if (locator.isRegistered<TodayCubit>()) locator<TodayCubit>().load();
  locator<HomeBloc>().add(const LoadItemsEvent());
  locator<DiaryBloc>().add(const LoadDiaryYearEvent());
  locator<CalendarDayBloc>().add(const RefreshCalendarDayEvent());
}
