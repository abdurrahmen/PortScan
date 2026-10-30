import 'package:flutter_test/flutter_test.dart';
import 'package:expertise_manager/features/pv/models/pv_fields.dart';

void main() {
  group('PvFields registry tests', () {
    test('kPvSpecFields contains exactly 25 specification fields', () {
      expect(kPvSpecFields.length, equals(25));
    });

    test('All 25 specification field keys are unique', () {
      final keys = kPvSpecFields.map((f) => f.key).toList();
      final uniqueKeys = keys.toSet();
      expect(uniqueKeys.length, equals(25));
    });

    test('normBlank correctly cleans empty, whitespace, and literal slashes', () {
      expect(normBlank(null), equals(''));
      expect(normBlank(''), equals(''));
      expect(normBlank('   '), equals(''));
      expect(normBlank('//'), equals(''));
      expect(normBlank('/'), equals(''));
      expect(normBlank('-'), equals(''));
      expect(normBlank('  //  '), equals(''));
      expect(normBlank('KIA'), equals('KIA'));
      expect(normBlank(' 10CV '), equals('10CV'));
    });
  });
}
