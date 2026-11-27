String formatProfileWeight(double weight) {
  final roundedToOneDecimal = double.parse(weight.toStringAsFixed(1));
  if (roundedToOneDecimal == roundedToOneDecimal.roundToDouble()) {
    return roundedToOneDecimal.toStringAsFixed(0);
  }
  return roundedToOneDecimal.toStringAsFixed(1);
}

/// Formats a stored centimetre height for display. Label is passed in so
/// this stays a pure, testable function.
String formatHeight(double cm, {required String cmLabel}) {
  return '${cm.round()} $cmLabel';
}

/// Formats a stored kilogram weight with its unit suffix.
String formatBodyWeight(double weightKg, {required String kgLabel}) {
  return '${formatProfileWeight(weightKg)} $kgLabel';
}
