import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/services/period_service.dart';

Map<String, dynamic> _period({
  required String id,
  required String companyId,
  required String startDate,
  required String endDate,
  bool isClosed = false,
  bool isActive = true,
}) => {
  'id': id,
  'company_id': companyId,
  'period_number': 1,
  'period_name': id,
  'start_date': startDate,
  'end_date': endDate,
  'is_closed': isClosed,
  'is_active': isActive,
  'year': 2026,
};

void main() {
  group('cached fiscal period lookup', () {
    final date = DateTime(2026, 12, 24);

    test('returns an open cached period containing the requested date', () {
      final result = findCachedFiscalPeriodForDate(
        cachedRows: [
          _period(
            id: 'period-1',
            companyId: 'company-a',
            startDate: '2026-12-01',
            endDate: '2026-12-31',
          ),
        ],
        companyId: 'company-a',
        date: date,
      );

      expect(result?.id, 'period-1');
    });

    test('does not use another company period', () {
      final result = findCachedFiscalPeriodForDate(
        cachedRows: [
          _period(
            id: 'other-company',
            companyId: 'company-b',
            startDate: '2026-12-01',
            endDate: '2026-12-31',
          ),
        ],
        companyId: 'company-a',
        date: date,
      );

      expect(result, isNull);
    });

    test('rejects closed and inactive periods by default', () {
      final result = findCachedFiscalPeriodForDate(
        cachedRows: [
          _period(
            id: 'closed',
            companyId: 'company-a',
            startDate: '2026-12-01',
            endDate: '2026-12-31',
            isClosed: true,
          ),
          _period(
            id: 'inactive',
            companyId: 'company-a',
            startDate: '2026-12-01',
            endDate: '2026-12-31',
            isActive: false,
          ),
        ],
        companyId: 'company-a',
        date: date,
      );

      expect(result, isNull);
    });

    test('includes a closed period only when explicitly requested', () {
      final result = findCachedFiscalPeriodForDate(
        cachedRows: [
          _period(
            id: 'closed',
            companyId: 'company-a',
            startDate: '2026-12-01',
            endDate: '2026-12-31',
            isClosed: true,
          ),
        ],
        companyId: 'company-a',
        date: date,
        includeClosed: true,
      );

      expect(result?.id, 'closed');
    });

    test('prefers the most specific period when cached ranges overlap', () {
      final result = findCachedFiscalPeriodForDate(
        cachedRows: [
          _period(
            id: 'annual',
            companyId: 'company-a',
            startDate: '2026-01-01',
            endDate: '2026-12-31',
          ),
          _period(
            id: 'monthly',
            companyId: 'company-a',
            startDate: '2026-12-01',
            endDate: '2026-12-31',
          ),
        ],
        companyId: 'company-a',
        date: date,
      );

      expect(result?.id, 'monthly');
    });
  });
}
