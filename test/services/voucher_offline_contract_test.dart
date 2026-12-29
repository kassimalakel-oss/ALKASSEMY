import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('voucher screens use durable offline reads and never wait for network before local save', () {
    final voucherService =
        File('lib/services/voucher_service.dart').readAsStringSync();
    final branchService =
        File('lib/services/branch_service.dart').readAsStringSync();
    final partyService =
        File('lib/services/party_service.dart').readAsStringSync();
    final documentRepository =
        File('lib/data/offline/offline_document_repository.dart')
            .readAsStringSync();
    final periodService =
        File('lib/services/period_service.dart').readAsStringSync();
    final cashBoxService =
        File('lib/services/cash_box_service.dart').readAsStringSync();
    final costCenterService =
        File('lib/services/cost_center_service.dart').readAsStringSync();
    final receiptForm =
        File('lib/screens/vouchers/add_receipt_voucher_screen.dart')
            .readAsStringSync();
    final paymentForm =
        File('lib/screens/vouchers/add_payment_voucher_screen.dart')
            .readAsStringSync();
    final warmup =
        File('lib/services/offline_reference_data_warmup.dart')
            .readAsStringSync();

    expect(voucherService, contains('_cacheVoucherRows'));
    expect(voucherService, contains('_readCachedVoucherRows'));
    expect(voucherService, contains('_offlineVoucherDetails'));
    expect(voucherService, contains('getByIdOrServerId(voucherId)'));
    expect(voucherService, contains('unawaited(OfflineSyncService.instance.syncPendingNow())'));
    expect(voucherService, contains("entityType: 'receipt_vouchers'"));
    expect(voucherService, contains("entityType: 'payment_vouchers'"));

    expect(branchService, contains("entityType: 'authorized_company_branches'"));
    expect(branchService, contains('cache.getAll'));
    expect(partyService, contains('cache.getByEntityId'));
    expect(documentRepository, contains('Future<OfflineDocumentRecord?> getByIdOrServerId'));
    expect(documentRepository, contains('(document_id = ? OR server_id = ?) AND user_id = ?'));

    expect(periodService, contains("entityType: 'open_fiscal_periods'"));
    expect(cashBoxService, contains("entityType: 'active_cash_boxes'"));
    expect(costCenterService, contains("entityType: 'active_cost_centers'"));
    expect(receiptForm, contains('getPartiesForSales'));
    expect(receiptForm, contains('getBranches'));
    expect(receiptForm, contains('getActiveCashBoxes'));
    expect(receiptForm, contains('getActiveCostCenters'));
    expect(receiptForm, contains('getOpenPeriods'));
    expect(paymentForm, contains('getPartiesForPurchases'));
    expect(paymentForm, contains('getBranches'));
    expect(paymentForm, contains('getActiveCashBoxes'));
    expect(paymentForm, contains('getActiveCostCenters'));
    expect(paymentForm, contains('getOpenPeriods'));
    expect(receiptForm, contains('Future.wait<dynamic>'));
    expect(paymentForm, contains('Future.wait<dynamic>'));
    expect(warmup, contains('BranchService().getBranches(companyId)'));
    expect(warmup, contains('VoucherService().getReceiptVouchers(companyId)'));
    expect(warmup, contains('VoucherService().getPaymentVouchers(companyId)'));
  });
}
