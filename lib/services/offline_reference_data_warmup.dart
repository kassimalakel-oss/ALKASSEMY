import 'package:flutter/foundation.dart';

import 'cash_box_service.dart';
import 'party_service.dart';
import 'product_service.dart';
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
        ProductService()
            .getProducts(companyId, branchId: branchId)
            .then((_) {}),
        PartyService().getPartiesForSales(companyId).then((_) {}),
        PartyService().getPartiesForPurchases(companyId).then((_) {}),
        WarehouseService().getWarehouses(companyId).then((_) {}),
        CashBoxService()
            .getActiveCashBoxes(companyId, branchId: branchId)
            .then((_) {}),
      ]);
      debugPrint('Offline reference snapshots refreshed for company $companyId');
    } catch (error) {
      // Warm-up is opportunistic and must never block login/dashboard startup.
      debugPrint('Offline reference warm-up deferred: $error');
    }
  }
}
