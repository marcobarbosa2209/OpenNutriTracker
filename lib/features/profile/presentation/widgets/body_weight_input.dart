import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/utils/bounds/validator.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// A body-weight text input in kilograms. [onChangedKg] receives null
/// whenever the current input is empty or out of range, which callers use to
/// gate a save button.
class BodyWeightInput extends StatefulWidget {
  final double? initialKg;
  final ValueChanged<double?> onChangedKg;
  final ValueChanged<bool>? onInputPresenceChanged;

  /// Prefix for the `Semantics(identifier:)` handles so each call site stays
  /// distinct for UI drivers, e.g. 'weight-history' -> 'weight-history-weight-input'.
  final String identifierPrefix;
  final bool autofocus;

  /// Error to display. The widget has no validator of its own. It reports
  /// null upward and leaves the caller to decide when an invalid entry is
  /// worth complaining about, which is how the onboarding page stays quiet
  /// until the user leaves the field.
  final String? errorText;

  const BodyWeightInput({
    super.key,
    required this.initialKg,
    required this.onChangedKg,
    required this.identifierPrefix,
    this.onInputPresenceChanged,
    this.autofocus = false,
    this.errorText,
  });

  @override
  State<BodyWeightInput> createState() => _BodyWeightInputState();
}

class _BodyWeightInputState extends State<BodyWeightInput> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    final kg = widget.initialKg;
    if (kg != null) _controller.text = _trim(kg);
  }

  /// Drops a trailing ".0" so a whole number reads as the user would type it.
  String _trim(double value) {
    if (value == value.roundToDouble()) return value.toInt().toString();
    return value.toStringAsFixed(1);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _emit(String text) {
    widget.onInputPresenceChanged?.call(text.trim().isNotEmpty);
    final parsed = double.tryParse(text.replaceAll(',', '.'));
    widget.onChangedKg(ValueValidator.parseWeightInKg(parsed));
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      identifier: '${widget.identifierPrefix}-weight-input',
      child: TextField(
        controller: _controller,
        autofocus: widget.autofocus,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'^\d+([.,]\d{0,1})?$')),
        ],
        decoration: InputDecoration(
          labelText: S.of(context).kgLabel,
          errorText: widget.errorText,
        ),
        onChanged: _emit,
      ),
    );
  }
}
