// lib/ai/adapters/sales_adapter.dart

import '../utils/party_resolver.dart';
import '../utils/product_resolver.dart';
import '../utils/warehouse_resolver.dart';
import '../../services/sales_service.dart';
import '../../services/party_service.dart';
import '../../services/product_service.dart';
import '../../services/period_service.dart';
import '../../services/currency_service.dart';
import '../../services/warehouse_service.dart';
import '../../models/sales_invoice_model.dart';
import '../../models/sales_invoice_item_model.dart';
import '../../models/party_model.dart';
import '../../models/product_model.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة المبيعات
class SalesAdapter {
  final SalesService _salesService;
  final PartyService _partyService;
  final ProductService _productService;
  final CurrencyService _currencyService;
  final WarehouseService _warehouseService;

  SalesAdapter({
    SalesService? salesService,
    PartyService? partyService,
    ProductService? productService,
    PeriodService? periodService,
    CurrencyService? currencyService,
    WarehouseService? warehouseService,
  })  : _salesService = salesService ?? SalesService(),
        _partyService = partyService ?? PartyService(),
        _productService = productService ?? ProductService(),
        _currencyService = currencyService ?? CurrencyService(),
        _warehouseService = warehouseService ?? WarehouseService();

  // ============================================================
  // 📄 إنشاء فاتورة مبيعات
  // ============================================================
  Future<Map<String, dynamic>> createInvoice(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final branchId = params['branchId'] as String?;
      if (branchId == null || branchId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_0d0168'.tr(),
        };
      }

      final requestedWarehouseId = params['warehouseId'] as String?;
      final warehouseName = params['warehouseName'] as String?;
      final warehouseResolution = await AIWarehouseResolver.resolve(
        service: _warehouseService,
        companyId: companyId,
        branchId: branchId,
        query: warehouseName,
        warehouseId: requestedWarehouseId,
      );
      if (!warehouseResolution.success) {
        return {
          'success': false,
          'message': warehouseResolution.error,
          'data': {'candidates': warehouseResolution.candidates},
        };
      }
      final warehouseId = warehouseResolution.id!;

      final userId = params['userId'] as String?;
      if (userId == null || userId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_92ba21'.tr(),
        };
      }

      final customerQuery = params['customer'] as String?;
      if (customerQuery == null || customerQuery.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_14f94c'.tr(),
        };
      }

      final itemsData = params['items'] as List?;
      if (itemsData == null || itemsData.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_7a8178'.tr(),
        };
      }

      final invoiceDate = params['invoiceDate'] as DateTime? ?? DateTime.now();
      final discountPercent =
          (params['discountPercent'] as num?)?.toDouble() ?? 0;
      final paymentMethod = params['paymentMethod'] as String? ?? 'credit';
      final paidAmount = (params['paidAmount'] as num?)?.toDouble() ?? 0;
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      if (baseCurrency == null || baseCurrency.code.trim().isEmpty) {
        return {
          'success': false,
          'message': 'لم يتم ضبط العملة الأساسية للشركة؛ أوقفنا إنشاء الفاتورة لتجنب تسجيل مبلغ بعملة خاطئة.',
        };
      }
      final requestedCurrency = params['currency'] as String?;
      final currency = requestedCurrency == null ||
              requestedCurrency.trim().isEmpty
          ? baseCurrency.code
          : requestedCurrency.trim().toUpperCase();
      final transactionCurrency = currency == baseCurrency.code
          ? baseCurrency
          : await _currencyService.getCurrencyByCode(currency);
      if (transactionCurrency == null) {
        return {
          'success': false,
          'message': 'العملة $currency غير معرفة أو غير متاحة للشركة.',
        };
      }
      final exchangeRate = currency == baseCurrency.code
          ? 1.0
          : await _currencyService.getExchangeRateValue(
              fromCurrencyCode: baseCurrency.code,
              toCurrencyCode: currency,
              companyId: companyId,
              date: invoiceDate,
            );
      if (exchangeRate == null || exchangeRate <= 0) {
        return {
          'success': false,
          'message': 'لا يوجد سعر صرف صالح من ${baseCurrency.code} إلى $currency؛ لم يتم إنشاء الفاتورة.',
        };
      }
      if (discountPercent < 0 || discountPercent > 100 || paidAmount < 0) {
        return {
          'success': false,
          'message': 'نسبة الخصم يجب أن تكون بين 0 و100، والمبلغ المدفوع لا يمكن أن يكون سالباً.',
        };
      }
      final dueDate = params['dueDate'] as DateTime?;
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;
      final notes = params['notes'] as String?;

      // 1. التحقق من العميل الموجود دون إنشاء جهة ضمنياً
      final customer = await _resolveCustomer(companyId, customerQuery);

      // 2. تجهيز الأصناف
      final items = <SalesInvoiceItemModel>[];
      for (final itemData in itemsData) {
        final productQuery = itemData['product'] as String?;
        if (productQuery == null || productQuery.isEmpty) {
          return {
            'success': false,
            'message': 'tr_local_5884a2'.tr(),
          };
        }

        final quantity = (itemData['quantity'] as num?)?.toDouble();
        if (quantity == null || quantity <= 0) {
          return {
            'success': false,
            'message': 'tr_local_966f6f'.tr(),
          };
        }

        final unitPrice = itemData['unitPrice'] as num?;
        final itemDiscount =
            (itemData['discountPercent'] as num?)?.toDouble() ?? 0;
        final itemTaxRate =
            (itemData['taxRate'] as num?)?.toDouble() ?? 0;
        if ((unitPrice != null && unitPrice < 0) ||
            itemDiscount < 0 ||
            itemDiscount > 100 ||
            itemTaxRate < 0 ||
            itemTaxRate > 100) {
          return {
            'success': false,
            'message': 'تحقق من سعر الوحدة والخصم والضريبة للمنتج $productQuery.',
          };
        }

        final product = await _getProduct(companyId, productQuery);
        if (product == null) {
          return {
            'success': false,
            'message': '❌ المنتج غير موجود: $productQuery',
          };
        }
        final resolvedUnitPrice = unitPrice?.toDouble() ??
            (product.getEffectivePrice(branchId: branchId) * exchangeRate);

        items.add(SalesInvoiceItemModel(
          invoiceId: '', // سيتم تعيينه لاحقاً
          productId: product.id,
          productName: product.name,
          quantity: quantity,
          unitPrice: resolvedUnitPrice,
          discountPercent: itemDiscount,
          taxRate: itemTaxRate,
          total: quantity * resolvedUnitPrice,
          createdAt: DateTime.now(),
          product: product,
        ));
      }

      // 3. تحديد حالة الدفع
      final estimatedGross = items.fold<double>(
        0,
        (total, item) => total + item.total + (item.total * item.taxRate / 100),
      );
      final estimatedNet =
          estimatedGross * (1 - (discountPercent / 100));
      if (paymentMethod != 'credit' && paidAmount <= 0) {
        return {
          'success': false,
          'message': 'حدّد المبلغ المدفوع عند اختيار طريقة دفع غير آجلة.',
        };
      }
      if (paidAmount > estimatedNet + 0.000001) {
        return {
          'success': false,
          'message': 'المبلغ المدفوع يتجاوز صافي قيمة الفاتورة.',
        };
      }
      final paymentStatus = paidAmount <= 0
          ? SalesInvoiceModel.paymentUnpaid
          : paidAmount + 0.000001 >= estimatedNet
              ? SalesInvoiceModel.paymentPaid
              : SalesInvoiceModel.paymentPartial;

      // 4. إنشاء الفاتورة
      final invoice = await _salesService.createSalesInvoice(
        partyId: customer.id!,
        branchId: branchId,
        warehouseId: warehouseId,
        date: invoiceDate,
        dueDate: dueDate,
        items: items,
        discountPercent: discountPercent,
        taxRate: 0,
        bonusPercent: 0,
        bonusAmount: 0,
        currency: currency,
        exchangeRate: exchangeRate,
        paymentMethod: paymentMethod,
        paidAmount: paidAmount,
        paymentStatus: paymentStatus,
        notes: notes,
        companyId: companyId,
        userId: userId,
        periodId: periodId,
        cashBoxId: cashBoxId,
      );

      if (invoice == null) {
        return {
          'success': false,
          'message': 'tr_local_7462ee'.tr(),
        };
      }

      // ✅ حساب netAmount من totalAmount - discountAmount
      final netAmount = invoice.totalAmount - invoice.discountAmount;

      return {
        'success': true,
        'message': 'tr_local_ed41ce'.tr(),
        'data': {
          'invoiceId': invoice.id,
          'invoiceNumber': invoice.invoiceNumber,
          'totalAmount': invoice.totalAmount,
          'netAmount': netAmount,
          'taxAmount': invoice.taxAmount,
          'discountAmount': invoice.discountAmount,
          'currency': invoice.currency,
          'paymentMethod': invoice.paymentMethod,
          'paymentStatus': invoice.paymentStatus,
          'customerName': customer.displayName,
          'customerCode': customer.code,
          'itemsCount': items.length,
          'periodId': invoice.periodId,
          'cashBoxId': invoice.cashBoxId,
        },
        'command': 'create_sales_invoice',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إنشاء الفاتورة: $e',
      };
    }
  }

  // ============================================================
  // 📋 جلب فواتير المبيعات
  // ============================================================
  Future<Map<String, dynamic>> getInvoices(Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
          'data': {'invoices': []},
        };
      }

      final customerQuery = params['customer'] as String?;
      final limit = params['limit'] as int? ?? 20;
      final status = params['status'] as String?;
      final fromDate = params['fromDate'] as DateTime?;
      final toDate = params['toDate'] as DateTime?;
      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;
      final branchId = params['branchId'] as String?;

      String? partyId;
      if (customerQuery != null && customerQuery.trim().isNotEmpty) {
        final resolution = await AIPartyResolver.resolve(
          service: _partyService,
          companyId: companyId,
          query: customerQuery,
          entityLabel: 'العميل',
          role: 'customer',
        );
        if (!resolution.success) {
          return {
            'success': false,
            'message': resolution.error,
            'data': {'candidates': resolution.candidates},
          };
        }
        partyId = resolution.id;
      }

      List<SalesInvoiceModel> invoices;

      if (fromDate != null && toDate != null) {
        invoices = await _salesService.getInvoicesByDateRange(
          companyId: companyId,
          startDate: fromDate,
          endDate: toDate,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
        );
      } else if (partyId != null) {
        invoices = await _salesService.getInvoicesByParty(
          companyId: companyId,
          partyId: partyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
        );
      } else {
        invoices = await _salesService.getSalesInvoices(
          companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
        );
      }
      if (partyId != null) {
        invoices = invoices.where((invoice) => invoice.partyId == partyId).toList();
      }

      // تطبيق الفلتر حسب الحالة
      if (status != null) {
        invoices =
            invoices.where((inv) => inv.paymentStatus == status).toList();
      }

      // تطبيق الحد
      if (invoices.length > limit) {
        invoices = invoices.take(limit).toList();
      }

      // حساب الإجماليات
      double totalAmount = 0;
      double totalPaid = 0;
      double totalRemaining = 0;
      for (final inv in invoices) {
        totalAmount += inv.totalAmount;
        totalPaid += inv.paidAmount;
        totalRemaining += inv.remainingAmount;
      }

      return {
        'success': true,
        'message': '✅ تم جلب ${invoices.length} فاتورة',
        'data': {
          'count': invoices.length,
          'totalAmount': totalAmount,
          'totalPaid': totalPaid,
          'totalRemaining': totalRemaining,
          'invoices': invoices
              .map((inv) => {
                    'id': inv.id,
                    'number': inv.invoiceNumber,
                    'date': inv.date.toString(),
                    'customer': inv.party?.displayName ?? 'not_specified'.tr(),
                    'total': inv.totalAmount,
                    'net': inv.totalAmount - inv.discountAmount,
                    'tax': inv.taxAmount,
                    'discount': inv.discountAmount,
                    'currency': inv.currency,
                    'paymentStatus': inv.paymentStatus,
                    'paymentMethod': inv.paymentMethod,
                    'paidAmount': inv.paidAmount,
                    'remainingAmount': inv.remainingAmount,
                    'dueDate': inv.dueDate?.toString(),
                    'periodId': inv.periodId,
                    'cashBoxId': inv.cashBoxId,
                  })
              .toList(),
        },
        'command': 'get_sales_invoices',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب الفواتير: $e',
        'data': {'invoices': []},
      };
    }
  }

  // ============================================================
  // 📄 جلب فاتورة محددة
  // ============================================================
  Future<Map<String, dynamic>> getInvoice(Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final invoiceNumber = params['invoiceNumber'] as String?;
      if (invoiceNumber == null || invoiceNumber.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_78fcbb'.tr(),
        };
      }

      final branchId = params['branchId'] as String?;
      final invoices = await _salesService.getSalesInvoices(
        companyId,
        branchId: branchId,
      );

      // ✅ استخدام where بدلاً من firstWhere
      final matchingInvoices = invoices
          .where(
            (inv) => inv.invoiceNumber == invoiceNumber,
          )
          .toList();

      if (matchingInvoices.length != 1) {
        return {
          'success': false,
          'message': matchingInvoices.isEmpty
              ? 'tr_local_e92a4f'.tr()
              : 'رقم الفاتورة غير فريد؛ حدّد رقم المستند مع الفرع أو التاريخ.',
        };
      }

      final invoice = matchingInvoices.single;

      // جلب تفاصيل الفاتورة
      final items = await _salesService.getSalesInvoiceItems(invoice.id!);

      // حساب netAmount
      final netAmount = invoice.totalAmount - invoice.discountAmount;

      return {
        'success': true,
        'message': 'tr_local_e40b80'.tr(),
        'data': {
          'id': invoice.id,
          'number': invoice.invoiceNumber,
          'date': invoice.date.toString(),
          'customer': invoice.party?.displayName ?? 'not_specified'.tr(),
          'customerId': invoice.partyId,
          'subtotal': invoice.subtotal,
          'discountPercent': invoice.discountPercent,
          'discountAmount': invoice.discountAmount,
          'taxRate': invoice.taxRate,
          'taxAmount': invoice.taxAmount,
          'totalAmount': invoice.totalAmount,
          'netAmount': netAmount,
          'currency': invoice.currency,
          'paymentMethod': invoice.paymentMethod,
          'paymentStatus': invoice.paymentStatus,
          'paidAmount': invoice.paidAmount,
          'remainingAmount': invoice.remainingAmount,
          'dueDate': invoice.dueDate?.toString(),
          'periodId': invoice.periodId,
          'cashBoxId': invoice.cashBoxId,
          'items': items
              .map((item) => ({
                    'productId': item.productId,
                    'productName': item.productName,
                    'quantity': item.quantity,
                    'unitPrice': item.unitPrice,
                    'discountPercent': item.discountPercent,
                    'discountAmount': item.discountAmount,
                    'taxRate': item.taxRate,
                    'taxAmount': item.taxAmount,
                    'total': item.total,
                  }))
              .toList(),
        },
        'command': 'get_sales_invoice',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب الفاتورة: $e',
      };
    }
  }

  // ============================================================
  // ❌ إلغاء فاتورة
  // ============================================================
  Future<Map<String, dynamic>> cancelInvoice(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final invoiceNumber = params['invoiceNumber'] as String?;
      if (invoiceNumber == null || invoiceNumber.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_78fcbb'.tr(),
        };
      }

      final reason = params['reason'] as String?;
      final branchId = params['branchId'] as String?;

      final invoices = await _salesService.getSalesInvoices(
        companyId,
        branchId: branchId,
      );

      // ✅ استخدام where بدلاً من firstWhere
      final matchingInvoices = invoices
          .where(
            (inv) => inv.invoiceNumber == invoiceNumber,
          )
          .toList();

      if (matchingInvoices.length != 1) {
        return {
          'success': false,
          'message': matchingInvoices.isEmpty
              ? 'tr_local_e92a4f'.tr()
              : 'رقم الفاتورة غير فريد؛ حدّد رقم المستند مع الفرع أو التاريخ.',
        };
      }

      final invoice = matchingInvoices.single;

      final success = await _salesService.deleteSalesInvoice(invoice.id!);

      if (!success) {
        return {
          'success': false,
          'message': 'tr_local_a67fb2'.tr(),
        };
      }

      return {
        'success': true,
        'message': '✅ تم إلغاء الفاتورة $invoiceNumber بنجاح',
        'data': {
          'invoiceNumber': invoiceNumber,
          'reason': reason ?? 'tr_local_7f3a03'.tr(),
        },
        'command': 'cancel_sales_invoice',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إلغاء الفاتورة: $e',
      };
    }
  }

  // ============================================================
  // 📊 إحصائيات المبيعات
  // ============================================================
  Future<Map<String, dynamic>> getSalesStats(
      Map<String, dynamic> params) async {
    try {
      // ✅ التحقق من companyId
      final companyId = params['companyId'] as String?;
      if (companyId == null || companyId.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_1992df'.tr(),
        };
      }

      final periodId = params['periodId'] as String?;
      final cashBoxId = params['cashBoxId'] as String?;
      final customerQuery = params['customer'] as String?;
      final fromDate = params['fromDate'] as DateTime?;
      final toDate = params['toDate'] as DateTime?;
      final branchId = params['branchId'] as String?;

      List<SalesInvoiceModel> invoices;

      if (fromDate != null && toDate != null) {
        invoices = await _salesService.getInvoicesByDateRange(
          companyId: companyId,
          startDate: fromDate,
          endDate: toDate,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
        );
      } else {
        invoices = await _salesService.getSalesInvoices(
          companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
          branchId: branchId,
        );
      }

      // تصفية حسب العميل
      if (customerQuery != null && customerQuery.isNotEmpty) {
        final resolution = await AIPartyResolver.resolve(
          service: _partyService,
          companyId: companyId,
          query: customerQuery,
          entityLabel: 'العميل',
          role: 'customer',
        );
        if (!resolution.success) {
          return {
            'success': false,
            'message': resolution.error,
            'data': {'candidates': resolution.candidates},
          };
        }
        final resolvedPartyId = resolution.id;
        invoices = invoices
            .where((invoice) => invoice.partyId == resolvedPartyId)
            .toList();
      }

      double totalSales = 0;
      double totalPaid = 0;
      double totalRemaining = 0;
      double totalTax = 0;
      int totalCount = 0;

      for (final inv in invoices) {
        if (inv.status == SalesInvoiceModel.statusConfirmed ||
            inv.status == SalesInvoiceModel.statusCompleted) {
          totalSales += inv.totalAmount;
          totalPaid += inv.paidAmount;
          totalRemaining += inv.remainingAmount;
          totalTax += inv.taxAmount;
          totalCount++;
        }
      }

      return {
        'success': true,
        'message': 'tr_local_d7caed'.tr(),
        'data': {
          'totalInvoices': invoices.length,
          'confirmedInvoices': totalCount,
          'totalSales': totalSales,
          'totalPaid': totalPaid,
          'totalRemaining': totalRemaining,
          'totalTax': totalTax,
          'averageInvoice': totalCount > 0 ? totalSales / totalCount : 0,
          'periodId': periodId,
          'cashBoxId': cashBoxId,
        },
        'command': 'get_sales_stats',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب إحصائيات المبيعات: $e',
      };
    }
  }

  // ============================================================
  // 🏭 دوال مساعدة
  // ============================================================
  Future<PartyModel> _resolveCustomer(
    String companyId,
    String? query,
  ) async {
    if (query == null || query.trim().isEmpty) {
      throw StateError('اسم العميل مطلوب لإنشاء فاتورة المبيعات.');
    }
    final resolution = await AIPartyResolver.resolve(
      service: _partyService,
      companyId: companyId,
      query: query,
      entityLabel: 'العميل',
      role: 'customer',
    );
    if (!resolution.success) {
      throw StateError(resolution.error ?? 'تعذر تحديد العميل.');
    }
    return resolution.party!;
  }

  Future<ProductModel?> _getProduct(String companyId, String query) async {
    final resolution = await AIProductResolver.resolve(
      service: _productService,
      companyId: companyId,
      query: query,
    );
    if (!resolution.success) {
      if (resolution.candidates.isNotEmpty) {
        throw StateError(resolution.error ?? 'اسم المنتج غير محدد.');
      }
      return null;
    }
    return resolution.product;
  }

}
