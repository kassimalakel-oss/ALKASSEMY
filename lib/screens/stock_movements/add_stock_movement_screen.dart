// lib/screens/stock_movements/add_stock_movement_screen.dart
// ============================================================
// 🔧 نسخة مُصحَّحة:
// 1. إصلاح خطأ الترجمة (movementTypes — أُعيدت للموديل + باتش منفصل)
// 2. 🔧 مع الخيار A: شراء/بيع = تريغرات الفواتير، والافتتاحي =
//    شاشة الأرصدة (بقيد محاسبي) — لذا هذه الشاشة تعرض الأنواع
//    اليدوية فقط: تسويات، مرتجعات، تحويل
// 3. 🆕 فحص توفر المخزون للأنواع الصادرة (منع الرصيد السالب)
// 4. التحويل بين المخازن يمر عبر RPC واحدة تربط المستند والصرف والاستلام
//    وتخصيصات الدفعات وتمنع تكرار العملية.
// 5. سعر التكلفة للوارد والتحويل (توثيق تقييم المخزون)
// ⚠️ تعتمد على محرك التريغر: أكمل سكربت A (الأجزاء 1-8) قبل
//    الاستخدام الفعلي — وإلا الحركة تُحفظ دون تحديث الأرصدة
// ============================================================
import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../services/stock_movement_service.dart';
import '../../services/product_service.dart';
import '../../services/warehouse_service.dart';
import '../../models/product_model.dart';
import '../../models/warehouse_model.dart';
import '../../models/stock_movement_model.dart';

import 'package:easy_localization/easy_localization.dart';
import 'dart:convert';
import '../../data/offline/stock_transfer_intent_repository.dart';
import '../../data/offline/stock_transfer_submission_coordinator.dart';
import '../../data/offline/offline_document_repository.dart';
import '../../services/offline_sync_service.dart';
class AddStockMovementScreen extends StatefulWidget {
  const AddStockMovementScreen({super.key});

  @override
  State<AddStockMovementScreen> createState() => _AddStockMovementScreenState();
}

class _AddStockMovementScreenState extends State<AddStockMovementScreen> {
  final _formKey = GlobalKey<FormState>();
  final _notesController = TextEditingController();
  final _quantityController = TextEditingController();
  final StockTransferIntentRepository _transferIntentRepository =
      StockTransferIntentRepository();

  /// قيمة وهمية لخيار التحويل — تُترجم عند الحفظ إلى حركتين حقيقيتين
  static const String _transferType = 'transfer';

  /// الأنواع اليدوية المسموحة (شرح الاستبعادات في تعليق الملف أعلاه)
  static final List<Map<String, String>> _manualTypes = [
    {
      'value': StockMovementModel.typeAdjustmentIn,
      'label': 'tr_local_cee638'.tr()
    },
    {
      'value': StockMovementModel.typeAdjustmentOut,
      'label': 'tr_local_57feaa'.tr()
    },
    {'value': StockMovementModel.typeReturnIn, 'label': 'tr_local_c4637b'.tr()},
    {
      'value': StockMovementModel.typeReturnOut,
      'label': 'tr_local_f8a2a0'.tr()
    },
    {'value': _transferType, 'label': 'tr_local_723ac2'.tr()},
  ];

  String _selectedType = StockMovementModel.typeAdjustmentIn;
  String? _selectedProductId;
  String? _selectedFromWarehouseId; // المخزن (أو المصدر في التحويل)
  String? _selectedToWarehouseId; // المستقبل — للتحويل فقط
  double _quantity = 0;
  double _unitCost = 0;

  List<ProductModel> _products = [];
  List<WarehouseModel> _warehouses = [];
  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;

  final StockMovementService _stockMovementService = StockMovementService();
  final ProductService _productService = ProductService();
  final WarehouseService _warehouseService = WarehouseService();

  bool get _isTransfer => _selectedType == _transferType;
  bool get _isIncoming =>
      _selectedType == StockMovementModel.typeAdjustmentIn ||
      _selectedType == StockMovementModel.typeReturnIn;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      final userId = authService.currentUser?.id;

      StockTransferIntent? pendingTransfer;
      if (companyId != null && userId != null) {
        // A newly opened form may release a retry lock only after the sync
        // worker has recorded server confirmation. Unresolved intents are
        // restored below with the exact original operation payload.
        await _transferIntentRepository.clearCompletedForScope(
          companyId: companyId,
          userId: userId,
        );
        pendingTransfer = await _transferIntentRepository.getPending(
          companyId: companyId,
          userId: userId,
        );
      }

      if (companyId != null) {
        final products = await _productService.getProducts(companyId);
        final warehouses = await _warehouseService.getWarehouses(companyId);

        if (mounted) {
          setState(() {
            _products = products;
            _warehouses = warehouses;
            if (pendingTransfer != null) {
              final payload = pendingTransfer.payload;
              _selectedType = _transferType;
              _selectedProductId = payload['product_id'] as String?;
              _selectedFromWarehouseId =
                  payload['from_warehouse_id'] as String?;
              _selectedToWarehouseId = payload['to_warehouse_id'] as String?;
              _quantity = (payload['quantity'] as num).toDouble();
              _quantityController.text = _quantity.toString();
              _notesController.text = payload['notes'] as String? ?? '';
            } else if (warehouses.isNotEmpty &&
                _selectedFromWarehouseId == null) {
              _selectedFromWarehouseId = warehouses.first.id;
            }
          });
        }
      }
    } catch (e) {
      debugPrint('Error loading data: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _saveMovement() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedProductId == null) {
      setState(() => _error = 'tr_local_5fc9ae'.tr());
      return;
    }
    if (_selectedFromWarehouseId == null) {
      setState(() => _error = 'tr_local_ae0f84'.tr());
      return;
    }
    if (_isTransfer) {
      if (_selectedToWarehouseId == null) {
        setState(() => _error = 'tr_local_369b7c'.tr());
        return;
      }
      if (_selectedToWarehouseId == _selectedFromWarehouseId) {
        setState(() => _error = 'tr_local_7fdac8'.tr());
        return;
      }
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      final userId = authService.currentUser?.id;

      if (companyId == null) throw Exception('company_not_selected'.tr());

      // 🆕 فحص توفر المخزون للأنواع الصادرة (ولمصدر التحويل)
      if (!_isIncoming && !_isTransfer) {
        final balance = await _stockMovementService.getWarehouseBalance(
          productId: _selectedProductId!,
          warehouseId: _selectedFromWarehouseId!,
        );
        if (balance < _quantity) {
          throw Exception('stock_movement_insufficient_balance'.tr(args: [balance.toStringAsFixed(2), _quantity.toStringAsFixed(2)]));
        }
      }

      if (_isTransfer) {
        if (userId == null) throw Exception('يجب تسجيل الدخول لتنفيذ التحويل');
        final transferNotes = _notesController.text.trim();
        final periodId =
            await _stockMovementService.resolveTransferPeriodId(companyId);
        if (periodId == null || periodId.isEmpty) {
          throw StateError(
            'تعذر تحديد الفترة المالية المفتوحة من البيانات المحلية؛ '
            'لن يُحفظ تحويل المخزون بفترة غير محددة.',
          );
        }
        // The identity intentionally excludes the resolved period. If the app
        // restarts after an uncertain response and a period boundary passes,
        // the repository must restore the original period and exact payload.
        final fingerprint = jsonEncode([
          companyId,
          _selectedProductId!,
          _selectedFromWarehouseId!,
          _selectedToWarehouseId!,
          _quantity,
          transferNotes,
        ]);
        final requestedPayload = <String, dynamic>{
          'company_id': companyId,
          'product_id': _selectedProductId!,
          'from_warehouse_id': _selectedFromWarehouseId!,
          'to_warehouse_id': _selectedToWarehouseId!,
          'quantity': _quantity,
          'period_id': periodId,
          'notes': transferNotes.isEmpty ? null : transferNotes,
        };
        // Persist the exact payload before sending. A retry after process death
        // reuses both the original operation ID and the original fiscal period.
        await StockTransferSubmissionCoordinator(
          repository: _transferIntentRepository,
        ).submit(
          companyId: companyId,
          userId: userId,
          fingerprint: fingerprint,
          payload: requestedPayload,
          send: (intent) async {
            // The repository has already committed the immutable transfer
            // document and outbox event in one SQLite transaction. The normal
            // sync worker uses the authenticated SupabaseClient session and
            // the server's atomic RPC; no client-side stock is changed here.
            final previousDocument = await OfflineDocumentRepository().getById(
              companyId: companyId,
              documentId: intent.operationId,
            );
            if (previousDocument?.status == OfflineDocumentStatus.conflict) {
              await _transferIntentRepository.retryInsufficientStockConflict(
                operationId: intent.operationId,
                companyId: companyId,
                userId: userId,
              );
            }
            await OfflineSyncService.instance.syncPendingNow();
            final document = await OfflineDocumentRepository().getById(
              companyId: companyId,
              documentId: intent.operationId,
            );
            if (document?.status != OfflineDocumentStatus.synced) {
              final detail = document?.lastError;
              throw StateError(
                detail == null || detail.isEmpty
                    ? 'تم حفظ التحويل محلياً بانتظار الاتصال واعتماد الخادم.'
                    : 'تم حفظ التحويل محلياً ولم يُعتمد بعد: $detail',
              );
            }
          },
        );
      } else {
        final movement = StockMovementModel(
          movementNumber: '',
          movementType: _selectedType,
          productId: _selectedProductId,
          warehouseId: _selectedFromWarehouseId,
          quantity: _quantity,
          unitCost: _unitCost > 0 ? _unitCost : null,
          referenceType: 'manual',
          notes:
              _notesController.text.isNotEmpty ? _notesController.text : null,
          createdBy: userId,
          companyId: companyId,
          createdAt: DateTime.now(),
        );
        final created =
            await _stockMovementService.createStockMovement(movement);
        if (created == null) throw Exception('tr_local_b634ef'.tr());
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('lbl_تم_إضافة_حركة_المخزون_بنجاح'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  IconData get _quantityIcon {
    if (_isTransfer) return Icons.swap_horiz;
    if (_isIncoming) return Icons.add_circle;
    return Icons.remove_circle;
  }

  @override
  void dispose() {
    _notesController.dispose();
    _quantityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('lbl_إضافة_حركة_مخزون'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
      ),
      body: ResponsivePageContent(child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // نوع الحركة (الأنواع اليدوية فقط)
                  DropdownButtonFormField<String>(
                    key: ValueKey(_selectedType),
                    initialValue: _selectedType,
                    decoration: InputDecoration(
                      labelText: 'lbl_نوع_الحركة'.tr(),
                      prefixIcon: const Icon(Icons.category),
                      border: const OutlineInputBorder(),
                    ),
                    items: _manualTypes.map((type) {
                      return DropdownMenuItem(
                        value: type['value'],
                        child: Text(type['label']!),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() => _selectedType = value);
                    },
                  ),
                  const SizedBox(height: 16),

                  // المنتج
                  DropdownButtonFormField<String>(
                    key: ValueKey(_selectedProductId),
                    initialValue: _selectedProductId,
                    decoration: InputDecoration(
                      labelText: '_pdf_dynamic_label_0147'.tr(),
                      prefixIcon: const Icon(Icons.inventory),
                      border: const OutlineInputBorder(),
                    ),
                    items: [
                      DropdownMenuItem(
                          value: null, child: Text('select_product'.tr())),
                      ..._products.map((product) {
                        return DropdownMenuItem(
                          value: product.id,
                          child:
                              Text('${product.code} - ${product.displayName}'),
                        );
                      }),
                    ],
                    onChanged: (value) {
                      setState(() => _selectedProductId = value);
                    },
                    validator: (value) {
                      if (value == null) {
                        return 'tr_local_5fc9ae'.tr();
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // المخزن (المصدر في حالة التحويل)
                  DropdownButtonFormField<String>(
                    key: ValueKey(_selectedFromWarehouseId),
                    initialValue: _selectedFromWarehouseId,
                    decoration: InputDecoration(
                      labelText: _isTransfer ? 'source_warehouse'.tr() : '_pdf_dynamic_label_0133'.tr(),
                      prefixIcon: const Icon(Icons.warehouse),
                      border: const OutlineInputBorder(),
                    ),
                    items: _warehouses.map((warehouse) {
                      return DropdownMenuItem(
                        value: warehouse.id,
                        child: Text(warehouse.name),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setState(() => _selectedFromWarehouseId = value);
                    },
                    validator: (value) {
                      if (value == null) {
                        return 'tr_local_ae0f84'.tr();
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // المخزن المستقبل — للتحويل فقط
                  if (_isTransfer) ...[
                    DropdownButtonFormField<String>(
                      key: ValueKey(_selectedToWarehouseId),
                      initialValue: _selectedToWarehouseId,
                      decoration: InputDecoration(
                        labelText: 'lbl_المخزن_المستقبل'.tr(),
                        prefixIcon: const Icon(Icons.move_to_inbox),
                        border: const OutlineInputBorder(),
                      ),
                      items: _warehouses.map((warehouse) {
                        return DropdownMenuItem(
                          value: warehouse.id,
                          child: Text(warehouse.name),
                        );
                      }).toList(),
                      onChanged: (value) {
                        setState(() => _selectedToWarehouseId = value);
                      },
                      validator: (value) {
                        if (value == null) {
                          return 'tr_local_369b7c'.tr();
                        }
                        if (value == _selectedFromWarehouseId) {
                          return 'tr_local_092200'.tr();
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                  ],

                  // الكمية
                  TextFormField(
                    controller: _quantityController,
                    decoration: InputDecoration(
                      labelText: '_pdf_dynamic_label_0121'.tr(),
                      prefixIcon: Icon(_quantityIcon),
                      border: const OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    onChanged: (value) {
                      _quantity = double.tryParse(value) ?? 0;
                    },
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'tr_local_7271e7'.tr();
                      }
                      final qty = double.tryParse(value);
                      if (qty == null || qty <= 0) {
                        return 'tr_local_4bbec8'.tr();
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // سعر التكلفة للوارد اليدوي فقط؛ تكلفة التحويل يحددها الخادم من تخصيصات المصدر.
                  if (_isIncoming)
                    TextFormField(
                      decoration: InputDecoration(
                        labelText: 'lbl_سعر_التكلفة_للوحدة_اختياري'.tr(),
                        prefixIcon: const Icon(Icons.attach_money),
                        suffixText: '_pdf_fragment_0130'.tr(),
                        border: const OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      onChanged: (value) {
                        _unitCost = double.tryParse(value) ?? 0;
                      },
                    ),
                  const SizedBox(height: 16),

                  // ملاحظات
                  TextFormField(
                    controller: _notesController,
                    decoration: InputDecoration(
                      labelText: '_pdf_dynamic_label_0344'.tr(),
                      prefixIcon: const Icon(Icons.note),
                      border: const OutlineInputBorder(),
                    ),
                    maxLines: 3,
                  ),
                  const SizedBox(height: 24),

                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Colors.red),
                        textAlign: TextAlign.center,
                      ),
                    ),

                  ElevatedButton(
                    onPressed: _isSaving ? null : _saveMovement,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: _isSaving
                        ? const CircularProgressIndicator(color: Colors.white)
                        : Text(
                            'save'.tr(),
                            style: const TextStyle(fontSize: 18, color: Colors.white),
                          ),
                  ),
                ],
              ),
            ),
          ),
          if (_isLoading)
            const ModalBarrier(dismissible: false, color: Colors.black26),
        ],
      )),
    );
  }
}
