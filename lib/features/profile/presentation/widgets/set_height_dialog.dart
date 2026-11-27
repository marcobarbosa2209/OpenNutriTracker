import 'package:flutter/material.dart';
import 'package:horizontal_picker/horizontal_picker.dart';
import 'package:opennutritracker/features/profile/presentation/utils/profile_picker_bounds.dart';
import 'package:opennutritracker/generated/l10n.dart';

class SetHeightDialog extends StatefulWidget {
  /// The user's current height in centimetres.
  final double userHeightCm;

  const SetHeightDialog({super.key, required this.userHeightCm});

  @override
  State<SetHeightDialog> createState() => _SetHeightDialogState();
}

class _SetHeightDialogState extends State<SetHeightDialog> {
  late double _pickerCm;

  @override
  void initState() {
    super.initState();
    _pickerCm = widget.userHeightCm;
  }

  void _submit() {
    final minHeight = minSelectableHeight(widget.userHeightCm);
    final hardMax = absoluteMaxHeight();
    Navigator.pop(context, _pickerCm.clamp(minHeight, hardMax));
  }

  @override
  Widget build(BuildContext context) {
    final minHeight = minSelectableHeight(widget.userHeightCm);
    final maxHeight = maxSelectableHeight(widget.userHeightCm);

    return AlertDialog(
      title: Text(S.of(context).selectHeightDialogLabel),
      content: Wrap(
        children: [
          Column(
            children: [
              HorizontalPicker(
                height: 100,
                backgroundColor: Colors.transparent,
                minValue: minHeight,
                maxValue: maxHeight,
                divisions: 400,
                suffix: S.of(context).cmLabel,
                onChanged: (value) {
                  setState(() {
                    _pickerCm = value;
                  });
                },
              ),
            ],
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () {
            Navigator.of(context).pop();
          },
          child: Text(S.of(context).dialogCancelLabel),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(S.of(context).dialogOKLabel),
        ),
      ],
    );
  }
}
