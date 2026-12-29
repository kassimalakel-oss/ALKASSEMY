import 'package:flutter/foundation.dart';

import 'accounting_service.dart';
import 'cash_box_service.dart';
import 'branch_service.dart';
import 'employee_service.dart';
import 'cost_center_service.dart';
import 'party_service.dart';
import 'period_service.dart';
import 'payment_service.dart';
import 'product_service.dart';
import 'purchase_service.dart';
import 'pos_transaction_service.dart';
import 'sales_service.dart';
import 'stock_movement_service.dart';
import 'voucher_service.dart';
import 'warehouse_service.dart';

/// Non-blocking warm-up of company reference data needed for common workflows.
/// Each repository persists an encrypted SQLite snapshot and keeps its own
/// last-known-good data if the network request fails.
class OfflineReferenceDataWarmup {
  OfflineReferenceDataWarmup._();

  static final OfflineReferenceDataWarmup instance =
      OfflineReferenceDataWarmup._();

  Future<void> refresh({
    required String companyId,
    String? branchId,
  }) async {
    if (companyId.isEmpty) return;
    try {
      await Future.wait<void>([
        AccountingService().getAccounts(companyId).then((_) {}),
        EmployeeService()
            .getEmployees(companyId)
            .then((_) {}),
        PosTransactionService()
            .getRecentTransactions(companyId, limit: 20)
            .then((_) {}),
        StockMovementService()
            .getRecentMovements(companyId: companyId, limit: 20)
            .then((_) {}),
        StockMovementService()
            .warmWarehouseStockBalances(
              companyId: companyId,
              branchId: branchId,
            )
            .then((_) {}),
        ProductService()
            .getProducts(companyId, branchId: branchId)
            .then((_) {}),
        PartyService().getPartiesForSales(companyId).then((_) {}),
        PartyService().getPartiesForPurchases(companyId).then((_) {}),
        // Voucher forms need authorized branches and complete registers even
        // when the user opens them later without a network connection.
        BranchService().getBranches(companyId).then((_) {}),
        VoucherService().getReceiptVouchers(companyId).then((_) {}),
        VoucherService().getPaymentVouchers(companyId).then((_) {}),
        WarehouseService().getWarehouses(companyId).then((_) {}),
        CashBoxService()
            .getActiveCashBoxes(companyId)
            .then((_) {}),
        CostCenterService()
            .getActiveCostCenters(companyId)
            .then((_) {}),
        PeriodService().getOpenPeriods(companyId).then((_) {}),
        // Cache the company-wide invoice register, not only the active
        // branch, so the offline list retains its full authorized history.
        SalesService().getSalesInvoices(companyId).then((_) {}),
        PurchaseService()
            .getPurchases(companyId, branchId: branchId)
            .then((_) {}),
        if (branchId != null && branchId.isNotEmpty)
          PaymentService()
              .getPaymentsByBranch(companyId: companyId, branchId: branchId)
              .then((_) {})
        else
          PaymentService().getPayments(companyId).then((_) {}),
      ]);
      debugPrint('Offline reference snapshots refreshed for company $companyId');
    } catch (error) {
      // Warm-up is opportunistic and must never block login/dashboard startup.
      debugPrint('Offline reference warm-up deferred: $error');
    }
  }
}
