import 'package:flutter_test/flutter_test.dart';

import 'package:alqasemysoft/services/period_service.dart';

void main() {
  final openPeriod = <String, dynamic>{
    'id': 'period-2026-12',
    'company_id': 'company-1',
    'period_number': 12,
    'period_name': 'December 2026',
    'start_date': '2026-12-01',
    'end_date': '2026-12-31',
    'is_closed': false,
    'is_active': true,
    'year': 2026,
    'created_at': '2026-01-01T00:00:00Z',
    'updated_at': '2026-12-01T00:00:00Z',
  };

  test('selects the open fiscal period saved by reference-data warm-up', () {
    final period = findCachedFiscalPeriodForDate(
      cachedRows: [openPeriod],
      companyId: 'company-1',
      date: DateTime(2026, 12, 28),
    );

    expect(period?.id, 'period-2026-12');
    expect(period?.isClosed, isFalse);
  });

  test('does not reuse another company period or a closed period offline', () {
    final wrongCompany = findCachedFiscalPeriodForDate(
      cachedRows: [openPeriod],
      companyId: 'company-2',
      date: DateTime(2026, 12, 28),
    );
    final closedPeriod = findCachedFiscalPeriodForDate(
      cachedRows: [
        {...openPeriod, 'is_closed': true},
      ],
      companyId: 'company-1',
      date: DateTime(2026, 12, 28),
    );

    expect(wrongCompany, isNull);
    expect(closedPeriod, isNull);
  });
}
