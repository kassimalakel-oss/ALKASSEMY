import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/party_model.dart';

PartyModel _party(List<String> roles) => PartyModel(
      companyId: 'company-1',
      partyType: 'all',
      roles: roles,
      code: 'P-1',
      firstName: 'Test',
      fullName: 'Test Party',
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );

void main() {
  group('PartyModel multi-role capabilities', () {
    test('a customer who is also a supplier can be used in both flows', () {
      final party = _party(['customer', 'supplier']);

      expect(party.isCustomer, isTrue);
      expect(party.isSupplier, isTrue);
      expect(party.canSellTo, isTrue);
      expect(party.canBuyFrom, isTrue);
    });

    test('customer-only party is not eligible for purchases', () {
      final party = _party(['customer']);

      expect(party.canSellTo, isTrue);
      expect(party.canBuyFrom, isFalse);
    });

    test('supplier-only party is eligible for purchases, not sales', () {
      final party = _party(['supplier']);

      expect(party.canBuyFrom, isTrue);
      expect(party.canSellTo, isFalse);
    });

    test('role matching is exact and ignores surrounding whitespace/case', () {
      final party = _party([' SUPPLIER ']);

      expect(party.canBuyFrom, isTrue);
      expect(party.isCustomer, isFalse);
    });
  });
}
