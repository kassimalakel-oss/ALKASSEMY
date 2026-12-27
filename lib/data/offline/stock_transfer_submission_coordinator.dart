import 'stock_transfer_intent_repository.dart';

/// Sends an online transfer using a durable idempotency envelope.
///
/// A transport error leaves the intent intact. Only a confirmed successful
/// response permits deleting it, so the next submission reuses the same key
/// and exact payload after an uncertain network outcome.
class StockTransferSubmissionCoordinator {
  const StockTransferSubmissionCoordinator({required this.repository});

  final StockTransferIntentRepository repository;

  Future<void> submit({
    required String companyId,
    required String userId,
    required String fingerprint,
    required Map<String, dynamic> payload,
    required Future<void> Function(StockTransferIntent intent) send,
  }) async {
    final intent = await repository.getOrCreate(
      companyId: companyId,
      userId: userId,
      fingerprint: fingerprint,
      payload: payload,
    );

    // Do not catch transport/server errors here: retaining the intent is
    // essential because the server may have committed before the response
    // was lost. Retrying the same fingerprint replays the same operation ID.
    await send(intent);

    await repository.complete(
      operationId: intent.operationId,
      companyId: companyId,
      userId: userId,
    );
  }
}
