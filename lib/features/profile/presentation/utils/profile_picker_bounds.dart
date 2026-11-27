import 'dart:math';

const _heightRangeCm = 100.0;
const _weightRangeKg = 50.0;
const _minHeight = 1.0;
const _minWeight = 1.0;
const _maxHeightCm = 457.0; // ~15 ft, well above any recorded human height

double absoluteMaxHeight() => _maxHeightCm;

double minSelectableHeight(double userHeight) {
  return max(_minHeight, userHeight - _heightRangeCm);
}

double maxSelectableHeight(double userHeight) {
  final clampedMin = minSelectableHeight(userHeight);
  final rawMax = userHeight + _heightRangeCm;
  return max(clampedMin + _heightRangeCm, rawMax);
}

double clampHeightSelection(double selectedHeight, double minHeight) {
  return max(minHeight, selectedHeight);
}

double minSelectableWeight(double userWeight) {
  return max(_minWeight, userWeight - _weightRangeKg);
}

double maxSelectableWeight(double userWeight) {
  final minWeight = minSelectableWeight(userWeight);
  final candidateMaxWeight = userWeight + _weightRangeKg;
  return max(minWeight + _weightRangeKg, candidateMaxWeight);
}

double clampWeightSelection(double selectedWeight, double minWeight) {
  return max(minWeight, selectedWeight);
}
