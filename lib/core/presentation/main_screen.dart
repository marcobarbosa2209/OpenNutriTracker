import 'package:flutter/material.dart';
import 'package:opennutritracker/core/design/kilo.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/presentation/widgets/add_item_bottom_sheet.dart';
import 'package:opennutritracker/core/presentation/widgets/demo_mode_banner.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/meal_type_suggester.dart';
import 'package:opennutritracker/features/today/presentation/today_page.dart';
import 'package:opennutritracker/features/profile/profile_page.dart';
import 'package:opennutritracker/features/trends/presentation/trends_page.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedPageIndex = 0;
  bool _isDemoData = false;

  @override
  void initState() {
    super.initState();
    _loadConfigDrivenUi();
  }

  // Checked once per screen instance rather than kept live — leaving demo mode
  // always replaces this whole screen with the onboarding route (see
  // DemoModeBanner), so there is no in-place transition to react to.
  //
  // The policy-change notice #887 specified is deliberately **not** shown for
  // revision 1. #887's reasoning stands on the record and was not refuted —
  // the corrections name recipients that were always receiving data, so users
  // were under-informed for the whole time rather than recently — but the call
  // was made not to spend a first-launch dialog on it. The mechanism itself is
  // kept, not deleted: `URLConst.policyRevision`, the seeding in
  // `OnboardingBloc.saveOnboardingData` and `PolicyChangeDialog` are all still
  // live and tested, so a future revision that does warrant telling people can
  // restore this by calling the dialog again. What is gone is one call, not
  // the ability to notify.
  Future<void> _loadConfigDrivenUi() async {
    final config = await locator<GetConfigUsecase>().getConfig();
    if (!mounted) return;
    setState(() => _isDemoData = config.isDemoData);
  }

  static const _tabs = [
    KTabItem(
      label: 'Today',
      icon: KIcons.calendarDot,
      selectedIcon: KIconsFill.calendarDot,
      semanticsId: 'nav-today',
    ),
    KTabItem(
      label: 'Train',
      icon: KIcons.barbell,
      selectedIcon: KIconsFill.barbell,
      semanticsId: 'nav-train',
    ),
    KTabItem(
      label: 'Progress',
      icon: KIcons.chartLineUp,
      selectedIcon: KIconsFill.chartLineUp,
      semanticsId: 'nav-progress',
    ),
    KTabItem(
      label: 'You',
      icon: KIcons.user,
      selectedIcon: KIconsFill.user,
      semanticsId: 'nav-you',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.k.bg,
      body: Column(
        children: [
          if (_isDemoData)
            const SafeArea(bottom: false, child: DemoModeBanner()),
          Expanded(
            child: IndexedStack(
              index: _selectedPageIndex,
              children: [
                TodayPage(onOpenProgress: _openProgress),
                const TrainPlaceholderPage(),
                const TrendsPage(),
                const ProfilePage(),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: KTabBar(
        items: _tabs,
        current: _selectedPageIndex,
        onSelect: _setPage,
        onAdd: () => _onFabPressed(context),
      ),
    );
  }

  void _openProgress() => _setPage(2);

  void _setPage(int selectedIndex) {
    setState(() {
      _selectedPageIndex = selectedIndex;
    });
  }

  Future<void> _onFabPressed(BuildContext context) async {
    final config = await locator<GetConfigUsecase>().getConfig();
    if (!context.mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      // A tall sheet (large font) stops below the status bar.
      useSafeArea: true,
      builder: (BuildContext context) {
        return AddItemBottomSheet(
          day: DateTime.now(),
          showActivityTracking: config.showActivityTracking,
          suggestedType: MealTypeSuggester.suggestFromTime(
            DateTime.now(),
            mealSharesPct: config.mealKcalSharesPct,
          ),
        );
      },
    );
  }
}

/// The Train tab until the training module lands (Phase 5).
class TrainPlaceholderPage extends StatelessWidget {
  const TrainPlaceholderPage({super.key});

  @override
  Widget build(BuildContext context) {
    final k = context.k;
    return KPage(
      children: [
        Text('Train', style: KType.titleLg.copyWith(color: k.ink)),
        const KEmptyState(
          title: 'No routines yet',
          text: 'Routines and workouts arrive with the training module.',
        ),
      ],
    );
  }
}
