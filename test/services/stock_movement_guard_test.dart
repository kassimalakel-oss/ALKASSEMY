import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/models/stock_movement_model.dart';
import 'package:alqasemysoft/services/stock_movement_service.dart';

void main() {
  group('StockMovementService document movement guard', () {
    StockMovementModel movement({
      required String type,
      String? referenceType,
    }) {
      return StockMovementModel(
        movementNumber: 'TEST',
        movementType: type,
        quantity: 1,
        referenceType: referenceType,
        createdAt: DateTime.utc(2026, 12, 25),
      );
    }

    test('blocks invoice and return movement types even without reference type', () {
      for (final type in [
        StockMovementModel.typePurchaseIn,
        StockMovementModel.typeSaleOut,
        StockMovementModel.typeReturnIn,
        StockMovementModel.typeReturnOut,
      ]) {
        expect(
          StockMovementService.isDocumentManagedMovement(movement(type: type)),
          isTrue,
          reason: 'movement type $type must be emitted by the atomic document RPC',
        );
      }
    });

    test('blocks invoice and return reference aliases', () {
      for (final referenceType in [
        'purchase',
        'purchases',
        'sale',
        'sales',
        'purchase_invoice',
        'sales_invoice',
        'purchase_return',
        'sales_return',
        'return',
      ]) {
        expect(
          StockMovementService.isDocumentManagedMovement(
            movement(type: StockMovementModel.typeAdjustmentIn, referenceType: referenceType),
          ),
          isTrue,
          reason: 'reference type $referenceType must not bypass the atomic document RPC',
        );
      }
    });

    test('allows standalone adjustments, transfers and opening stock', () {
      for (final entry in [
        (StockMovementModel.typeAdjustmentIn, 'adjustment'),
        (StockMovementModel.typeAdjustmentOut, 'adjustment'),
        (StockMovementModel.typeTransferIn, 'transfer'),
        (StockMovementModel.typeTransferOut, 'transfer'),
        (StockMovementModel.typeInitialBalance, 'initial_balance'),
      ]) {
        expect(
          StockMovementService.isDocumentManagedMovement(
            movement(type: entry.$1, referenceType: entry.$2),
          ),
          isFalse,
        );
      }
    });
  });

  group('Stock movement direction contract', () {
    StockMovementModel movementOf(String type) => StockMovementModel(
          movementNumber: 'DIRECTION-TEST',
          movementType: type,
          quantity: 1,
          createdAt: DateTime.utc(2026, 12, 25),
        );

    test('classifies all database inbound aliases as incoming', () {
      for (final type in [
        'purchase_in', 'in', 'opening_stock', 'return_in',
        'transfer_in', 'adjustment_in', 'initial_balance', 'reversal_in',
      ]) {
        final movement = movementOf(type);
        expect(StockMovementModel.isIncomingMovementType(type), isTrue);
        expect(movement.isIncoming, isTrue);
        expect(movement.isOutgoing, isFalse);
      }
    });

    test('classifies all database outbound aliases as outgoing', () {
      for (final type in [
        'out', 'sale_out', 'return_out', 'transfer_out',
        'adjustment_out', 'reversal_out',
      ]) {
        final movement = movementOf(type);
        expect(StockMovementModel.isIncomingMovementType(type), isFalse);
        expect(movement.isIncoming, isFalse);
        expect(movement.isOutgoing, isTrue);
      }
    });

    test('normalizes legacy movement aliases', () {
      expect(StockMovementModel.isIncomingMovementType(' IN '), isTrue);
      expect(StockMovementModel.isIncomingMovementType('Opening_Stock'), isTrue);
    });
  });
}
