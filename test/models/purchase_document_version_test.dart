import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/purchase_model.dart';

void main() {
  group('purchase document revision', () {
    final createdAt = DateTime.utc(2026, 12, 25);

    Map<String, dynamic> purchaseJson({Object? documentVersion}) => {
          'id': 'purchase-id',
          'purchase_number': 'PUR-001',
          'date': '2026-12-25',
          'created_at': createdAt.toIso8601String(),
          'updated_at': createdAt.toIso8601String(),
          if (documentVersion != null) 'document_version': documentVersion,
        };

    test('defaults legacy records to revision one', () {
      final purchase = PurchaseModel.fromJson(purchaseJson());

      expect(purchase.documentVersion, 1);
    });

    test('reads the database-managed revision', () {
      final purchase = PurchaseModel.fromJson(
        purchaseJson(documentVersion: 7),
      );

      expect(purchase.documentVersion, 7);
    });

    test('preserves the revision when copied', () {
      final purchase = PurchaseModel.fromJson(
        purchaseJson(documentVersion: 4),
      );

      expect(purchase.copyWith(notes: 'updated locally').documentVersion, 4);
      expect(
        purchase.copyWith(documentVersion: 5).documentVersion,
        5,
      );
    });

    test('does not include the revision in ordinary update JSON', () {
      final purchase = PurchaseModel.fromJson(
        purchaseJson(documentVersion: 9),
      );

      expect(purchase.toUpdateJson().containsKey('document_version'), isFalse);
    });
  });
}
