import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../models/product_uom_model.dart';

enum ProductUomTransactionType { sale, purchase }

/// Full-screen picker for the product-specific units and packaging options.
/// The selected UoM is returned to the invoice editor; quantities are converted
/// there and the document keeps its own unit snapshot.
class ProductUomSelectionScreen extends StatelessWidget {
  const ProductUomSelectionScreen({
    super.key,
    required this.productName,
    required this.baseUnitName,
    required this.units,
    required this.transactionType,
    required this.currencySymbol,
    required this.convertPrice,
  });

  final String productName;
  final String baseUnitName;
  final List<ProductUomModel> units;
  final ProductUomTransactionType transactionType;
  final String currencySymbol;
  final double Function(double) convertPrice;

  String _priceLabel(ProductUomModel unit) {
    final price = transactionType == ProductUomTransactionType.sale
        ? unit.sellingPrice
        : unit.purchasePrice;
    if (price == null) return '';
    final label = transactionType == ProductUomTransactionType.sale
        ? 'selling_price'.tr()
        : 'purchase_price'.tr();
    return '$label: ${convertPrice(price).toStringAsFixed(2)} $currencySymbol';
  }

  @override
  Widget build(BuildContext context) {
    final orderedUnits = [...units]
      ..sort((a, b) => a.factorToBase.compareTo(b.factorToBase));
    final hasBase = orderedUnits.any((unit) => unit.isBase);

    return Scaffold(
      appBar: AppBar(
        title: Text('uom_selected_unit'.tr()),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(productName, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    'uom_base_unit'.tr(args: [baseUnitName]),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'uom_management_title'.tr(),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
            ),
            Expanded(
              child: orderedUnits.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.scale, size: 42),
                            const SizedBox(height: 12),
                            Text(
                              baseUnitName,
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Text('uom_empty'.tr()),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () => Navigator.of(context).pop(),
                              icon: const Icon(Icons.check),
                              label: Text('confirm'.tr()),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      itemCount: orderedUnits.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final unit = orderedUnits[index];
                        final kindLabel = unit.kind == 'packaging'
                            ? 'uom_kind_packaging'.tr()
                            : 'uom_kind_unit'.tr();
                        final details = <String>[
                          kindLabel,
                          if (unit.isBase)
                            'uom_base_label'.tr()
                          else
                            '×${unit.factorToBase} = ${unit.factorToBase} $baseUnitName',
                          if (unit.barcode?.isNotEmpty == true)
                            '${'uom_barcode'.tr()}: ${unit.barcode}',
                          if (_priceLabel(unit).isNotEmpty) _priceLabel(unit),
                        ];
                        return Card(
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            leading: CircleAvatar(
                              child: Icon(
                                unit.isBase ? Icons.inventory_2 : Icons.all_inbox,
                              ),
                            ),
                            title: Text(
                              unit.name,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(details.join(' · ')),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: unit.id == null
                                ? null
                                : () => Navigator.of(context).pop(unit),
                          ),
                        );
                      },
                    ),
            ),
            if (!hasBase && orderedUnits.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Text(
                  'uom_base_unit'.tr(args: [baseUnitName]),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
