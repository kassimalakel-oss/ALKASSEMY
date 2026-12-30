import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/services/global_search_service.dart';

void main() {
  group('GlobalSearchText', () {
    test('normalizes Arabic hamza, ta marbuta, diacritics and tatweel', () {
      expect(GlobalSearchText.normalize('إِدارةُ الشّـركة'), 'اداره الشركه');
    });

    test('normalizes Arabic and Persian digits to ASCII', () {
      expect(GlobalSearchText.normalize('فاتورة ١٢٣٤۵۶'), 'فاتوره 123456');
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

    test('ignores empty query tokens and rejects an empty query', () {
      expect(GlobalSearchText.matches('  ', ['أي نص']), isFalse);
      expect(GlobalSearchText.matches('  عميل   ', ['اسم العميل']), isTrue);
    });
  });
}
