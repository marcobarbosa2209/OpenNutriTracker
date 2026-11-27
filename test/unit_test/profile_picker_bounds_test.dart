import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/profile/presentation/utils/profile_picker_bounds.dart';

void main() {
  group('profile picker bounds', () {
    test('metric height minimum is clamped to 1', () {
      expect(minSelectableHeight(80), 1);
    });

    test('metric height maximum keeps expected range', () {
      expect(maxSelectableHeight(170), 270);
    });

    test('weight minimum is clamped to 1', () {
      expect(minSelectableWeight(40), 1);
    });

    test('weight maximum keeps expected range', () {
      expect(maxSelectableWeight(75), 125);
    });

    test(
      'extreme negative persisted values still produce a valid metric range',
      () {
        expect(maxSelectableHeight(-200) >= minSelectableHeight(-200), isTrue);
        expect(maxSelectableWeight(-200) >= minSelectableWeight(-200), isTrue);
      },
    );

    test('selected values are clamped to computed minimum', () {
      expect(clampHeightSelection(0.5, 1), 1);
      expect(clampWeightSelection(0.5, 1), 1);
      expect(clampHeightSelection(180, 1), 180);
      expect(clampWeightSelection(80, 1), 80);
    });
  });
}
