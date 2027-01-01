// lib/screens/stock_movements/stock_movement_details_screen.dart
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import '../../models/stock_movement_model.dart';

import 'package:easy_localization/easy_localization.dart';
class StockMovementDetailsScreen extends StatelessWidget {
  final StockMovementModel movement;
  const StockMovementDetailsScreen({super.key, required this.movement});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('stock_movement_details_title'.tr(args: [_getMovementNumber()])),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
      ),
      body: ResponsivePageContent(child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildInfoCard(context),
            const SizedBox(height: 16),
            _buildQuantityCard(),
            if (movement.notes != null && movement.notes!.isNotEmpty)
              const SizedBox(height: 16),
            if (movement.notes != null && movement.notes!.isNotEmpty)
              _buildNotesCard(),
          ],
        ),
      )),
    );
  }

  String _getMovementNumber() {
    if (movement.movementNumber.isNotEmpty) {
      return movement.movementNumber;
    } else if (movement.id != null && movement.id!.isNotEmpty) {
      return movement.id!.substring(0, 8);
    } else {
      return 'not_specified'.tr();
    }
  }

  String _getProductName() {
    if (movement.product != null) {
      return movement.product!.displayName;
    }
    return 'not_specified'.tr();
  }

  String _getWarehouseName() {
    if (movement.warehouse != null) {
      return movement.warehouse!.name;
    }
    return 'not_specified'.tr();
  }

  Widget _buildInfoCard(BuildContext context) {
    return Card(
      elevation: 0,
      color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    color: movement.getMovementTypeColor().withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    movement.getMovementTypeIcon(),
                    color: movement.getMovementTypeColor(),
                    size: 32,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        movement.getMovementTypeName(),
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: movement.getMovementTypeColor(),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'stock_movement_number'.tr(args: [_getMovementNumber()]),
                        style: const TextStyle(fontSize: 14, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 32),
            _buildInfoRow('_pdf_dynamic_label_0060'.tr(), _formatDateTime(movement.createdAt)),
            _buildInfoRow('_pdf_dynamic_label_0147'.tr(), _getProductName()),
            _buildInfoRow('_pdf_dynamic_label_0133'.tr(), _getWarehouseName()),
            if (movement.referenceType != null && movement.referenceType!.isNotEmpty)
              _buildInfoRow('_pdf_dynamic_label_0139'.tr(), _getReferenceText()),
            if (movement.createdBy != null && movement.createdBy!.isNotEmpty)
              _buildInfoRow('tr_local_9fb2e2'.tr(), movement.createdBy!),
          ],
        ),
      ),
    );
  }

  String _getReferenceText() {
    String type = '';
    switch (movement.referenceType) {
      case 'purchase':
        type = '_pdf_dynamic_label_0253'.tr();
        break;
      case 'sale':
        type = '_pdf_dynamic_label_0158'.tr();
        break;
      case 'sales_return':
        type = 'tr_local_7bc1fa'.tr();
        break;
      case 'purchase_return':
        type = 'tr_local_538c45'.tr();
        break;
      case 'transfer':
        type = '_pdf_fragment_0084'.tr();
        break;
      case 'adjustment':
        type = 'tr_local_38ec6a'.tr();
        break;
      case 'initial_balance':
        type = '_pdf_dynamic_label_0232'.tr();
        break;
      case 'opening_stock':
        type = '_pdf_dynamic_label_0232'.tr();
        break;
      default:
        type = movement.referenceType!;
    }
    
    String refId = movement.referenceId != null && movement.referenceId!.isNotEmpty
        ? movement.referenceId!
        : '';
    
    if (refId.isNotEmpty) {
      return '$type - ${refId.substring(0, refId.length > 8 ? 8 : refId.length)}';
    }
    return type;
  }

  Widget _buildQuantityCard() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'tr_local_b8ce55'.tr(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                movement.formattedQuantity,
                style: TextStyle(
                  fontSize: 48,
                  fontWeight: FontWeight.bold,
                  color: movement.quantityColor,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildQuantityDetail(
                    'tr_local_b159f9'.tr(),
                    movement.beforeQuantity != null
                        ? movement.beforeQuantity!.toStringAsFixed(2)
                        : 'not_specified'.tr(),
                  ),
                ),
                const Icon(Icons.arrow_forward, size: 20, color: Colors.grey),
                Expanded(
                  child: _buildQuantityDetail(
                    'tr_local_5084dd'.tr(),
                    movement.afterQuantity != null
                        ? movement.afterQuantity!.toStringAsFixed(2)
                        : 'not_specified'.tr(),
                  ),
                ),
              ],
            ),
            if (movement.unitCost != null && movement.unitCost! > 0)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: _buildInfoRow(
                  '_pdf_dynamic_label_0245'.tr(),
                  '${movement.unitCost!.toStringAsFixed(2)} ${'lbl_ريال'.tr()}',
                ),
              ),
            if (movement.unitCost == null || movement.unitCost == 0)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: _buildInfoRow(
                  '_pdf_dynamic_label_0245'.tr(),
                  'not_specified'.tr(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildNotesCard() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '_pdf_dynamic_label_0344'.tr(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              movement.notes!,
              style: const TextStyle(fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuantityDetail(String label, String value) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
  }
}