import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../models/product_uom_model.dart';
import '../../services/product_service.dart';

/// Product-specific units and retail pack definitions.
/// All quantities are converted to the product's base stock unit by factor_to_base.
class ProductUomManagementCard extends StatefulWidget {
  const ProductUomManagementCard({
    super.key,
    required this.companyId,
    required this.productId,
    required this.baseUnitName,
  });

  final String companyId;
  final String productId;
  final String baseUnitName;

  @override
  State<ProductUomManagementCard> createState() =>
      _ProductUomManagementCardState();
}

class _ProductUomManagementCardState extends State<ProductUomManagementCard> {
  final ProductService _service = ProductService();
  late String _baseUnitName;
  final List<ProductUomModel> _units = [];
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _baseUnitName = _baseUnitName;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _service.getProductUnits(
        widget.productId,
        companyId: widget.companyId,
        activeOnly: false,
      );
      if (!mounted) return;
      setState(() {
        _units
          ..clear()
          ..addAll(rows);
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _editBaseUnit() async {
    final controller = TextEditingController(text: _baseUnitName);
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('unit'.tr()),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'unit'.tr(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text('cancel'.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text('save'.tr()),
          ),
        ],
      ),
    );
    final nextName = controller.text.trim();
    controller.dispose();
    if (accepted != true || nextName.isEmpty || nextName == _baseUnitName) {
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _service.updateProductBaseUnit(
        productId: widget.productId,
        unitName: nextName,
      );
      if (!mounted) return;
      setState(() => _baseUnitName = nextName);
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editOrAddUnit({ProductUomModel? existing}) async {
    final formKey = GlobalKey<FormState>();
    final name = TextEditingController(text: existing?.name ?? '');
    final factor = TextEditingController(text: (existing?.factorToBase ?? 1).toString());
    final barcode = TextEditingController(text: existing?.barcode ?? '');
    final purchasePrice = TextEditingController(text: existing?.purchasePrice?.toString() ?? '');
    final sellingPrice = TextEditingController(text: existing?.sellingPrice?.toString() ?? '');
    var kind = existing?.kind ?? 'packaging';

    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'uom_add_title'.tr() : 'edit'.tr()),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: name,
                    autofocus: true,
                    decoration: InputDecoration(labelText: 'uom_name'.tr()),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'uom_name_required'.tr()
                        : null,
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: kind,
                    decoration: InputDecoration(labelText: 'uom_kind'.tr()),
                    items: [
                      DropdownMenuItem(
                        value: 'unit',
                        child: Text('uom_kind_unit'.tr()),
                      ),
                      DropdownMenuItem(
                        value: 'packaging',
                        child: Text('uom_kind_packaging'.tr()),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => kind = value);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: factor,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'uom_factor'.tr(),
                      helperText: 'uom_factor_help'.tr(args: [widget.baseUnitName]),
                    ),
                    validator: (value) {
                      final parsed = double.tryParse(value ?? '');
                      return parsed == null || !parsed.isFinite || parsed <= 0
                          ? 'uom_factor_invalid'.tr()
                          : null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: barcode,
                    decoration: InputDecoration(labelText: 'uom_barcode'.tr()),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: purchasePrice,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        InputDecoration(labelText: 'uom_purchase_price'.tr()),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: sellingPrice,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration:
                        InputDecoration(labelText: 'uom_selling_price'.tr()),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text('cancel'.tr()),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: Text('save'.tr()),
            ),
          ],
        ),
      ),
    );

    if (accepted == true) {
      final parsedFactor = double.parse(factor.text.trim());
      final purchaseText = purchasePrice.text.trim();
      final sellingText = sellingPrice.text.trim();
      final parsedPurchase = double.tryParse(purchaseText);
      final parsedSelling = double.tryParse(sellingText);
      if ((purchaseText.isNotEmpty &&
              (parsedPurchase == null || !parsedPurchase.isFinite || parsedPurchase < 0)) ||
          (sellingText.isNotEmpty &&
              (parsedSelling == null || !parsedSelling.isFinite || parsedSelling < 0))) {
        setState(() => _error = 'uom_price_invalid'.tr());
      } else {
        setState(() => _saving = true);
        try {
          final saved = await _service.saveProductUnit(ProductUomModel(
            id: existing?.id,
            companyId: widget.companyId,
            productId: widget.productId,
            name: name.text.trim(),
            barcode: barcode.text.trim().isEmpty ? null : barcode.text.trim(),
            kind: kind,
            factorToBase: parsedFactor,
            purchasePrice: parsedPurchase,
            sellingPrice: parsedSelling,
            isBase: existing?.isBase ?? false,
            lastSyncOperationId: existing?.lastSyncOperationId,
          ));
          if (mounted && saved.isPendingSync) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('uom_pending_sync'.tr())),
            );
          }
          await _load();
        } catch (error) {
          if (mounted) setState(() => _error = error.toString());
        } finally {
          if (mounted) setState(() => _saving = false);
        }
      }
    }

    name.dispose();
    factor.dispose();
    barcode.dispose();
    purchasePrice.dispose();
    sellingPrice.dispose();
  }

  Future<void> _deactivate(ProductUomModel unit) async {
    if (unit.id == null || unit.isBase) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('uom_deactivate_title'.tr()),
        content: Text('uom_deactivate_confirm'.tr(args: [unit.name])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel'.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('confirm'.tr()),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _saving = true);
    try {
      final saved = await _service.deactivateProductUnit(
        companyId: widget.companyId,
        unitId: unit.id!,
      );
      if (mounted && saved.isPendingSync) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('uom_pending_sync'.tr())),
        );
      }
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _activate(ProductUomModel unit) async {
    if (unit.id == null || unit.isBase || unit.isActive) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('uom_activate_title'.tr()),
        content: Text('uom_activate_confirm'.tr(args: [unit.name])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('cancel'.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('confirm'.tr()),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    setState(() => _saving = true);
    try {
      final saved = await _service.saveProductUom(ProductUomModel(
        id: unit.id,
        companyId: unit.companyId,
        productId: unit.productId,
        name: unit.name,
        barcode: unit.barcode,
        kind: unit.kind,
        factorToBase: unit.factorToBase,
        purchasePrice: unit.purchasePrice,
        sellingPrice: unit.sellingPrice,
        isBase: unit.isBase,
        isActive: true,
        lastSyncOperationId: unit.lastSyncOperationId,
      ));
      if (mounted && saved.isPendingSync) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('uom_pending_sync'.tr())),
        );
      }
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.scale),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'uom_management_title'.tr(),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'uom_add_title'.tr(),
                  onPressed: _saving ? null : () => _editOrAddUnit(),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            Text(
              'uom_base_unit'.tr(args: [widget.baseUnitName]),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_units.isEmpty)
              Text('uom_empty'.tr())
            else
              ..._units.map(
                (unit) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    unit.isBase ? Icons.inventory_2 : Icons.all_inbox,
                  ),
                  title: Text(unit.name),
                  subtitle: Text(
                    [
                      unit.isBase
                          ? 'uom_base_label'.tr()
                          : 'uom_conversion_label'.tr(args: [
                              unit.factorToBase.toString(),
                              widget.baseUnitName,
                            ]),
                      if (!unit.isActive) 'uom_inactive_label'.tr(),
                      if (unit.isPendingSync) 'uom_pending_sync'.tr(),
                    ].join(' · '),
                  ),
                  trailing: unit.isBase
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'edit'.tr(),
                              onPressed: _saving ? null : _editBaseUnit,
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            Chip(label: Text('uom_base_label'.tr())),
                          ],
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'edit'.tr(),
                              onPressed: _saving ? null : () => _editOrAddUnit(existing: unit),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                            IconButton(
                              tooltip: unit.isActive
                                  ? 'uom_deactivate_title'.tr()
                                  : 'uom_activate_title'.tr(),
                              onPressed: _saving
                                  ? null
                                  : () => unit.isActive
                                      ? _deactivate(unit)
                                      : _activate(unit),
                              icon: Icon(
                                unit.isActive
                                    ? Icons.remove_circle_outline
                                    : Icons.check_circle_outline,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            if (_saving) const LinearProgressIndicator(),
            const SizedBox(height: 4),
            Text(
              'uom_offline_note'.tr(),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
