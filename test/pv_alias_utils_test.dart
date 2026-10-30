import 'package:flutter_test/flutter_test.dart';
import 'package:expertise_manager/features/pv/models/vehicle_model_spec.dart';
import 'package:expertise_manager/features/pv/utils/pv_alias_utils.dart';

void main() {
  group('PvAliasUtils tests', () {
    test('normalise strips accents, punctuation, generic vehicle words, and collapses spaces', () {
      expect(
        PvAliasUtils.normalise('Shacman F2000 Camion Benne'),
        equals('shacman f2000'),
      );
      expect(
        PvAliasUtils.normalise('  KIA - K5  2024  (CITO)  '),
        equals('kia k5 2024 cito'),
      );
      expect(
        PvAliasUtils.normalise('Semi-remorque Citerne CIMC'),
        equals('cimc'),
      );
    });

    test('findExactMatch matches on normalised name or alias', () {
      final now = DateTime.now();
      final fiches = [
        VehicleModelSpec(
          id: '1',
          companyId: 'c1',
          name: 'KIA K5 2024',
          aliases: ['K5 GT-LINE', 'KIA K5 G3412'],
          createdAt: now,
          updatedAt: now,
        ),
        VehicleModelSpec(
          id: '2',
          companyId: 'c1',
          name: 'SHACMAN F2000',
          aliases: ['SHACMAN F-2000'],
          createdAt: now,
          updatedAt: now,
        ),
      ];

      expect(PvAliasUtils.findExactMatch('kia k5 2024', fiches)?.id, equals('1'));
      expect(PvAliasUtils.findExactMatch('K5 gt line', fiches)?.id, equals('1'));
      expect(PvAliasUtils.findExactMatch('SHACMAN F2000 Camion Benne', fiches)?.id, equals('2'));
      expect(PvAliasUtils.findExactMatch('Toyota Corolla', fiches), isNull);
    });

    test('suggestFiches returns top overlapping fiches', () {
      final now = DateTime.now();
      final fiches = [
        VehicleModelSpec(
          id: '1',
          companyId: 'c1',
          name: 'KIA K5 2024',
          aliases: [],
          createdAt: now,
          updatedAt: now,
        ),
        VehicleModelSpec(
          id: '2',
          companyId: 'c1',
          name: 'KIA SELTOS 2024',
          aliases: [],
          createdAt: now,
          updatedAt: now,
        ),
        VehicleModelSpec(
          id: '3',
          companyId: 'c1',
          name: 'TOYOTA HILUX',
          aliases: [],
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final suggestions = PvAliasUtils.suggestFiches('KIA K5 G3412', fiches);
      expect(suggestions.isNotEmpty, isTrue);
      expect(suggestions.first.id, equals('1'));
    });
  });
}
