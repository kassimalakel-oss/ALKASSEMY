import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/party_model.dart';

PartyModel _party(List<String> roles) => PartyModel(
      companyId: 'company-1',
      partyType: 'all',
      roles: roles,
      customerAccountId: 'customer-account-1',
      supplierAccountId: 'supplier-account-1',
      employeeAccountId: 'employee-account-1',
      code: 'P-1',
      firstName: 'Test',
      fullName: 'Test Party',
      createdAt: DateTime.utc(2026, 1, 1),
      updatedAt: DateTime.utc(2026, 1, 1),
    );

void main() {
  group('PartyModel multi-role capabilities', () {
    test('removing employee role preserves customer and supplier roles', () {
      final party = _party(['customer', 'supplier', 'employee']);
      final updated = party.withoutRole('employee');

      expect(updated.isCustomer, isTrue);
      expect(updated.isSupplier, isTrue);
      expect(updated.isEmployee, isFalse);
      expect(updated.isActive, isTrue);
      expect(updated.partyType, 'all');
    });

    test('removing the only role deactivates but retains party identity', () {
      final party = _party(['employee']);
      final updated = party.withoutRole('employee');

      expect(updated.id, party.id);
      expect(updated.isActive, isFalse);
      expect(updated.isEmployee, isTrue);
    });

    test('all party type does not invent a customer role when roles are absent', () {
      final party = PartyModel.fromJson({
        'id': 'party-all',
        'company_id': 'company-1',
        'party_type': 'all',
        'roles': null,
        'code': 'P-ALL',
        'first_name': 'Test',
        'full_name': 'Test Party',
        'created_at': '2026-01-01T00:00:00Z',
        'updated_at': '2026-01-01T00:00:00Z',
      });

      expect(party.roles, isEmpty);
      expect(party.isCustomer, isFalse);
      expect(party.isSupplier, isFalse);
      expect(party.isEmployee, isFalse);
    });

    test('adding employee role preserves customer and supplier roles', () {
      final party = _party(['customer', 'supplier']);
      final updated = party.withRole('employee');

      expect(updated.id, party.id);
      expect(updated.isCustomer, isTrue);
      expect(updated.isSupplier, isTrue);
      expect(updated.isEmployee, isTrue);
      expect(updated.partyType, 'all');
      expect(updated.customerAccountId, 'customer-account-1');
      expect(updated.supplierAccountId, 'supplier-account-1');
      expect(updated.employeeAccountId, 'employee-account-1');
      expect(updated.roles.toSet(), {'customer', 'supplier', 'employee'});
    });

    test('adding an existing role is idempotent', () {
      final party = _party(['supplier']);
      final updated = party.withRole('supplier');

      expect(updated.roles, ['supplier']);
      expect(updated.isMultiRole, isFalse);
    });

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

    test('company hierarchy and commercial profile survive JSON round-trip', () {
      final party = PartyModel.fromJson({
        'id': 'party-child',
        'company_id': 'company-1',
        'party_type': 'all',
        'roles': ['customer', 'supplier'],
        'code': 'P-CHILD',
        'first_name': 'Branch contact',
        'full_name': 'Branch contact',
        'entity_kind': 'person',
        'parent_party_id': 'party-parent',
        'contact_type': 'delivery',
        'website': 'https://example.test',
        'company_name': 'Example Trading',
        'tax_number': 'TAX-1',
        'vat_number': 'VAT-1',
        'commercial_register': 'CR-1',
        'credit_days': 45,
        'preferred_currency_code': 'USD',
        'created_at': '2026-01-01T00:00:00Z',
        'updated_at': '2026-01-01T00:00:00Z',
      });

      final json = party.toJson();
      expect(party.entityKind, 'person');
      expect(party.parentPartyId, 'party-parent');
      expect(party.contactType, 'delivery');
      expect(party.website, 'https://example.test');
      expect(party.companyName, 'Example Trading');
      expect(party.vatNumber, 'VAT-1');
      expect(party.commercialRegister, 'CR-1');
      expect(party.creditDays, 45);
      expect(party.preferredCurrencyCode, 'USD');
      expect(json['parent_party_id'], 'party-parent');
      expect(json['contact_type'], 'delivery');
      expect(json['entity_kind'], 'person');
      expect(json['website'], 'https://example.test');
    });

    test('company contacts can be represented without a customer or supplier split', () {
      final company = _party(['customer', 'supplier']).copyWith(
        entityKind: 'company',
        website: 'https://company.example',
      );

      expect(company.entityKind, 'company');
      expect(company.isCustomer, isTrue);
      expect(company.isSupplier, isTrue);
      expect(company.canSellTo, isTrue);
      expect(company.canBuyFrom, isTrue);
    });
  });
}
