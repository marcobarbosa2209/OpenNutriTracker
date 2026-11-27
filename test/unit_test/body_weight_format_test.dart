import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/profile/presentation/utils/profile_display_format.dart';

void main() {
  const kgLabel = 'kg';

  group('formatBodyWeight', () {
    test('whole-number weight trims trailing .0 (72.0 -> "72 kg")', () {
      expect(formatBodyWeight(72.0, kgLabel: kgLabel), equals('72 kg'));
    });

    test('fractional weight keeps one decimal (72.5 -> "72.5 kg")', () {
      expect(formatBodyWeight(72.5, kgLabel: kgLabel), equals('72.5 kg'));
    });

    test('weight rounds to one decimal (72.46 -> "72.5 kg")', () {
      expect(formatBodyWeight(72.46, kgLabel: kgLabel), equals('72.5 kg'));
    });
  });

  group('formatHeight', () {
    test('rounds to whole centimetres', () {
      expect(formatHeight(180.4, cmLabel: 'cm'), equals('180 cm'));
    });
  });
}
