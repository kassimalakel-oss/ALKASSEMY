import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/data/offline/offline_document_repository.dart';
import 'package:alqasemysoft/services/offline_sync_service.dart';

void main() {
  group('Offline outbox document binding', () {
    const common = {
      'expectedOperationId': 'operation-1',
      'actualOperationId': 'operation-1',
      'expectedCompanyId': 'company-1',
      'actualCompanyId': 'company-1',
      'expectedBranchId': 'branch-1',
      'actualBranchId': 'branch-1',
      'expectedUserId': 'user-1',
      'actualUserId': 'user-1',
      'expectedDocumentType': 'purchase_invoice_update',
      'actualDocumentType': 'purchase_invoice_update',
      'actualStatus': OfflineDocumentStatus.syncing,
    };

    test('accepts only the exact claimed local document', () {
      expect(
        isOfflineSyncDocumentBindingValid(
          expectedOperationId: common['expectedOperationId'] as String,
          actualOperationId: common['actualOperationId'] as String,
          expectedCompanyId: common['expectedCompanyId'] as String,
          actualCompanyId: common['actualCompanyId'] as String,
          expectedBranchId: common['expectedBranchId'] as String?,
          actualBranchId: common['actualBranchId'] as String?,
          expectedUserId: common['expectedUserId'] as String,
          actualUserId: common['actualUserId'] as String,
          expectedDocumentType: common['expectedDocumentType'] as String,
          actualDocumentType: common['actualDocumentType'] as String,
          actualStatus: common['actualStatus'] as OfflineDocumentStatus,
        ),
        isTrue,
      );
    });

    test('rejects a document referenced by a different operation ID', () {
      expect(
        isOfflineSyncDocumentBindingValid(
          expectedOperationId: 'operation-1',
          actualOperationId: 'operation-2',
          expectedCompanyId: 'company-1',
          actualCompanyId: 'company-1',
          expectedBranchId: 'branch-1',
          actualBranchId: 'branch-1',
          expectedUserId: 'user-1',
          actualUserId: 'user-1',
          expectedDocumentType: 'purchase_invoice_update',
          actualDocumentType: 'purchase_invoice_update',
          actualStatus: OfflineDocumentStatus.syncing,
        ),
        isFalse,
      );
    });

    test('rejects documents owned by another company, branch, or user', () {
      for (final mismatch in [
        {'actualCompanyId': 'company-2'},
        {'actualBranchId': 'branch-2'},
        {'actualUserId': 'user-2'},
      ]) {
        expect(
          isOfflineSyncDocumentBindingValid(
            expectedOperationId: 'operation-1',
            actualOperationId: 'operation-1',
            expectedCompanyId: 'company-1',
            actualCompanyId: mismatch['actualCompanyId'] ?? 'company-1',
            expectedBranchId: 'branch-1',
            actualBranchId: mismatch['actualBranchId'] ?? 'branch-1',
            expectedUserId: 'user-1',
            actualUserId: mismatch['actualUserId'] ?? 'user-1',
            expectedDocumentType: 'purchase_invoice_update',
            actualDocumentType: 'purchase_invoice_update',
            actualStatus: OfflineDocumentStatus.syncing,
          ),
          isFalse,
        );
      }
    });

    test('rejects wrong document types and documents not claimed for sync', () {
      expect(
        isOfflineSyncDocumentBindingValid(
          expectedOperationId: 'operation-1',
          actualOperationId: 'operation-1',
          expectedCompanyId: 'company-1',
          actualCompanyId: 'company-1',
          expectedBranchId: 'branch-1',
          actualBranchId: 'branch-1',
          expectedUserId: 'user-1',
          actualUserId: 'user-1',
          expectedDocumentType: 'purchase_invoice_update',
          actualDocumentType: 'purchase_invoice',
          actualStatus: OfflineDocumentStatus.syncing,
        ),
        isFalse,
      );
      expect(
        isOfflineSyncDocumentBindingValid(
          expectedOperationId: 'operation-1',
          actualOperationId: 'operation-1',
          expectedCompanyId: 'company-1',
          actualCompanyId: 'company-1',
          expectedBranchId: 'branch-1',
          actualBranchId: 'branch-1',
          expectedUserId: 'user-1',
          actualUserId: 'user-1',
          expectedDocumentType: 'purchase_invoice_update',
          actualDocumentType: 'purchase_invoice_update',
          actualStatus: OfflineDocumentStatus.pending,
        ),
        isFalse,
      );
    });
  });

  group('Offline purchase revision synchronization failures', () {
    test('treats stale document versions as permanent conflicts', () {
      expect(
        isPermanentOfflineSyncFailure(
          '40001',
          'STALE_DOCUMENT_VERSION: current version is newer',
        ),
        isTrue,
      );
    });

    test('keeps ordinary serialization failures retryable', () {
      expect(
        isPermanentOfflineSyncFailure('40001', 'could not serialize access'),
        isFalse,
      );
    });

    test('treats payload identity conflicts as permanent', () {
      expect(
        isPermanentOfflineSyncFailure(
          '40001',
          'CONFLICT: operation id reused with another payload',
        ),
        isTrue,
      );
    });
  });
}
