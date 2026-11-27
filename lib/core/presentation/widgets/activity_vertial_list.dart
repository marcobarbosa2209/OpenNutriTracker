import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/core/domain/entity/user_activity_entity.dart';
import 'package:opennutritracker/core/presentation/widgets/activity_card.dart';
import 'package:opennutritracker/core/presentation/widgets/placeholder_card.dart';
import 'package:opennutritracker/core/styles/dimens.dart';
import 'package:opennutritracker/core/utils/navigation_options.dart';
import 'package:opennutritracker/features/add_activity/presentation/add_activity_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';

enum _ActivityPopupMenuSelection { onCopy }

class ActivityVerticalList extends StatefulWidget {
  final DateTime day;
  final String title;
  final List<UserActivityEntity> userActivityList;
  final Function(BuildContext, UserActivityEntity) onItemLongPressedCallback;
  final Function(BuildContext, UserActivityEntity)? onItemTappedCallback;
  final Function(bool isDragging)? onItemDragCallback;
  final Function(UserActivityEntity)? onCopyActivityCallback;

  const ActivityVerticalList({
    super.key,
    required this.day,
    required this.title,
    required this.userActivityList,
    required this.onItemLongPressedCallback,
    this.onItemTappedCallback,
    this.onItemDragCallback,
    this.onCopyActivityCallback,
  });

  @override
  State<ActivityVerticalList> createState() => _ActivityVerticalListState();
}

class _ActivityVerticalListState extends State<ActivityVerticalList> {
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(
            Dimens.spacing16,
            Dimens.spacing16,
            Dimens.spacing16,
            Dimens.spacing8,
          ),
          alignment: Alignment.centerLeft,
          child: Row(
            children: [
              Icon(
                UserActivityEntity.getIconData(),
                size: 24,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              const SizedBox(width: Dimens.spacing8),
              Expanded(
                child: AutoSizeText(
                  widget.title,
                  maxLines: 1,
                  minFontSize: 14,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(width: Dimens.spacing8),
              if (widget.onCopyActivityCallback != null &&
                  widget.userActivityList.isNotEmpty)
                PopupMenuButton<_ActivityPopupMenuSelection>(
                  onSelected: (_ActivityPopupMenuSelection selection) async {
                    switch (selection) {
                      case _ActivityPopupMenuSelection.onCopy:
                        for (final activity in widget.userActivityList) {
                          widget.onCopyActivityCallback!(activity);
                        }
                    }
                  },
                  itemBuilder: (BuildContext context) =>
                      <PopupMenuEntry<_ActivityPopupMenuSelection>>[
                        PopupMenuItem<_ActivityPopupMenuSelection>(
                          value: _ActivityPopupMenuSelection.onCopy,
                          child: Text(S.of(context).dialogCopyLabel),
                        ),
                      ],
                ),
            ],
          ),
        ),
        Column(
          children: [
            for (final userActivity in widget.userActivityList)
              ActivityCard(
                activityEntity: userActivity,
                onItemLongPressed: widget.onItemLongPressedCallback,
                onItemTapped: widget.onItemTappedCallback,
                onItemDragCallback: widget.onItemDragCallback,
                firstListElement: false,
              ),
            PlaceholderCard(
              day: widget.day,
              onTap: () => _onPlaceholderCardTapped(context),
              firstListElement: true,
              semanticIdentifier: 'add-activity-placeholder',
              label: S.of(context).addToSectionLabel(widget.title),
            ),
          ],
        ),
      ],
    );
  }

  void _onPlaceholderCardTapped(BuildContext context) {
    Navigator.of(context).pushNamed(
      NavigationOptions.addActivityRoute,
      arguments: AddActivityScreenArguments(day: widget.day),
    );
  }
}
