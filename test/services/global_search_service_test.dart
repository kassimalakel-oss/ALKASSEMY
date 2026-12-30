import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/services/global_search_service.dart';

void main() {
  group('GlobalSearchScope', () {
    test('rejects records from another company', () {
      expect(GlobalSearchScope.allows(companyId: 'company-a', recordCompanyId: 'company-b', selectedBranchId: null, recordBranchId: null), isFalse);
    });

    test('rejects records from another branch and unassigned records in a branch scope', () {
      expect(GlobalSearchScope.allows(companyId: 'company-a', recordCompanyId: 'company-a', selectedBranchId: 'branch-a', recordBranchId: 'branch-b'), isFalse);
      expect(GlobalSearchScope.allows(companyId: 'company-a', recordCompanyId: 'company-a', selectedBranchId: 'branch-a', recordBranchId: null), isFalse);
    });

    test('allows a record only inside the selected branch', () {
      expect(GlobalSearchScope.allows(companyId: 'company-a', recordCompanyId: 'company-a', selectedBranchId: 'branch-a', recordBranchId: 'branch-a'), isTrue);
      expect(GlobalSearchScope.allows(companyId: 'company-a', recordCompanyId: 'company-a', selectedBranchId: 'branch-a', recordBranchId: 'branch-b'), isFalse);
    });

    test('allows company-wide records only when no branch is selected', () {
      expect(GlobalSearchScope.allows(companyId: 'company-a', recordCompanyId: 'company-a', selectedBranchId: null, recordBranchId: null), isTrue);
    });
  });

  group('GlobalSearchText', () {
    test('normalizes Arabic hamza, ta marbuta, diacritics and tatweel', () {
      expect(GlobalSearchText.normalize('إِدارةُ الشّـركة'), 'اداره الشركه');
    });

    test('normalizes Arabic and Persian digits to ASCII', () {
      expect(GlobalSearchText.normalize('فاتورة ١٢٣٤۵۶'), 'فاتوره 123456');
    });

    test('normalizes French and Spanish accents for multilingual search', () {
      expect(GlobalSearchText.normalize('État de résultat, valoración, niño'), 'etat de resultat, valoracion, nino');
    });

    test('matches every query token across searchable fields', () {
      expect(
        GlobalSearchText.matches('فاتوره 123', ['رقم الفاتورة', '123']),
        isTrue,
      );
      expect(
        GlobalSearchText.matches('فاتوره مبيعات', ['فاتورة مشتريات', 'رقم 123']),
        isFalse,
      );
    });

    test('matches mixed Arabic and Latin search terms across record fields', () {
      expect(GlobalSearchText.matches('INV ١٢٣ العميل', ['فاتورة INV-123', 'اسم العميل']), isTrue);
    });

    test('ignores empty query tokens and rejects an empty query', () {
      expect(GlobalSearchText.matches('  ', ['أي نص']), isFalse);
      expect(GlobalSearchText.matches('  عميل   ', ['اسم العميل']), isTrue);
    });
  });
}
