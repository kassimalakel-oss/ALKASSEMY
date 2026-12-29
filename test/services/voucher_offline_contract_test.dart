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
    expect(cashBoxService, contains('final effectiveRows = rows.isNotEmpty'));
    expect(cashBoxService, contains('getByEntityId'));
    expect(branchService, contains('final effectiveRows = rows.isNotEmpty'));
    expect(periodService, contains('final effectiveRows = rows.isNotEmpty'));
    expect(periodService, contains("entityType: 'open_fiscal_periods'"));
    expect(costCenterService, contains('final effectiveRows = rows.isNotEmpty'));
    expect(costCenterService, contains('getByEntityId'));
    // Reference lists are used to reject stale filter selections before
    // accepting an offline voucher draft.
    expect(receiptForm, contains('!branches.any((branch) => branch.id == branchId)'));
    expect(receiptForm, contains('!cashBoxes.any((cashBox) => cashBox.id == cashBoxId)'));
    expect(receiptForm, contains('!costCenters.any((center) => center.id == costCenterId)'));
    expect(receiptForm, contains('!periods.any((period) => period.id == periodId)'));
    expect(costCenterService, contains("'active_cost_centers'"));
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

    // Branch details and active-branch selectors must share the authorized
    // SQLite snapshot rather than issuing a network-only lookup.
    expect(branchService, contains("entityType: 'authorized_company_branches'"));
    expect(branchService, contains('branches.where((branch) => branch.isActive)'));
    expect(branchService, contains('getByEntityId'));

    // Empty/transient cash-box responses must not erase the last good cache.
    expect(cashBoxService, contains('if (rows.isNotEmpty)'));
    expect(cashBoxService, contains("entityType: 'active_cash_boxes'"));

    // Detail and print flows must resolve locally before their background
    // server refresh is attempted.
    expect(voucherService, contains('final local = await _offlineVoucherDetails(voucherId, isReceipt: true)'));
    expect(voucherService, contains('final local = await _offlineVoucherDetails(voucherId, isReceipt: false)'));
    expect(voucherService, contains('_refreshVoucherDetailSnapshot'));
    final pdfBase = File('lib/services/pdf/base_pdf_generator.dart').readAsStringSync();
    expect(pdfBase, contains("entityType: 'companies'"));
    expect(pdfBase, contains("entityType: 'authorized_company_branches'"));
    expect(pdfBase, contains("entityType: 'user_profiles'"));
  });
}
