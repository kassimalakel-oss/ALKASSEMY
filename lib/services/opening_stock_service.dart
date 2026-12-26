// lib/services/opening_stock_service.dart
// ============================================================
// 🔧 نسخة مُصحَّحة — إغلاق المسار الخامس للتضاعف:
// 1. postOpeningStock: حُذف التحديث المباشر لـ products.quantity
//    (كان +10 يدوياً و+10 من التريغر عبر الحركة = افتتاحية مضاعفة).
//    الحركة الوحيدة تصون كل جداول الرصيد.
// 2. الحركة الآن مرتبطة بالمستند: reference_type='opening_stock'
//    + reference_id=معرف المستند → درع الترحيل المزدوج + قابلية العكس.
// 3. كل خطوة ترحيل idempotent بشكل مستقل (الحركة / القيد / الحالة)
//    — إصلاح حالة "قيد بلا حركة" العالقة القديمة.
// 4. branchId يُجلب من المخزن → branch_inventory يتحدث (POS).
// 5. إصلاح البحث (sku → code).
// ⚠️ يتطلب: SQL الترحيل (التريغر) + stock_movement_service.dart الجديد
// ============================================================
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/opening_stock_model.dart';
import '../models/stock_movement_model.dart';
import 'stock_movement_service.dart';
import 'period_service.dart';
import 'accounting_service.dart';
import '../models/journal_detail_model.dart';

import 'package:easy_localization/easy_localization.dart';
class OpeningStockService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final StockMovementService _stockMovementService = StockMovementService();
  final PeriodService _periodService = PeriodService();
  final AccountingService _accountingService = AccountingService();

  // ============================================================
  // 🆕 التحقق من صحة الصندوق
  // ============================================================
  Future<bool> _validateCashBox(String cashBoxId, String companyId) async {
    try {
      final response = await _supabase
          .from('cash_boxes')
          .select('id, is_active, is_closed')
          .eq('id', cashBoxId)
          .eq('company_id', companyId)
          .eq('is_deleted', false)
          .maybeSingle();

      if (response == null) return false;
      if (response['is_active'] != true) return false;
      if (response['is_closed'] == true) return false;

      return true;
    } catch (e) {
      debugPrint('❌ Error validating cash box: $e');
      return false;
    }
  }

  // ============================================================
  // 📋 جلب جميع أرصدة أول المدة (مع دعم الصندوق)
  // ============================================================
  Future<List<OpeningStockModel>> getOpeningStock(
    String companyId, {
    String? cashBoxId,
    String? periodId,
  }) async {
    try {
      var query = _supabase.from('opening_stock').select('''
            *,
            product:product_id(*),
            warehouse:warehouse_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''').eq('company_id', companyId);

      if (cashBoxId != null) {
        query = query.eq('cash_box_id', cashBoxId);
      }

      if (periodId != null) {
        query = query.eq('period_id', periodId);
      }

      final response = await query.order('created_at', ascending: false);

      return response.map((json) => OpeningStockModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching opening stock: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب أرصدة أول المدة حسب الفترة (مع دعم الصندوق)
  // ============================================================
  Future<List<OpeningStockModel>> getOpeningStockByPeriod({
    required String companyId,
    required String periodId,
    String? cashBoxId,
  }) async {
    try {
      final period = await _periodService.getPeriodById(periodId);
      if (period == null) return [];

      var query = _supabase.from('opening_stock').select('''
            *,
            product:product_id(*),
            warehouse:warehouse_id(*),
            cash_box:cash_boxes(id, code, name_ar),
            period:fiscal_periods(id, period_name)
          ''').eq('company_id', companyId).eq('period_id', periodId);

      if (cashBoxId != null) {
        query = query.eq('cash_box_id', cashBoxId);
      }

      final response = await query.order('created_at', ascending: false);

      return response.map((json) => OpeningStockModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching opening stock by period: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب الأرصدة غير المرحلة (مع دعم الصندوق)
  // ============================================================
  Future<List<OpeningStockModel>> getUnpostedOpeningStock(
    String companyId, {
    String? periodId,
    String? cashBoxId,
  }) async {
    try {
      var query = _supabase.from('opening_stock').select('''
            *,
            product:product_id(*),
            warehouse:warehouse_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''').eq('company_id', companyId).eq('is_posted', false);

      if (periodId != null && periodId.isNotEmpty) {
        query = query.eq('period_id', periodId);
      }

      if (cashBoxId != null) {
        query = query.eq('cash_box_id', cashBoxId);
      }

      final response = await query.order('created_at', ascending: false);

      return response.map((json) => OpeningStockModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching unposted opening stock: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب أرصدة أول المدة مع دعم الترحيل والفلترة
  // 🔧 إصلاح البحث: عمود sku غير موجود في products (الصحيح: code)
  //    — الاستثناء كان يُبتلع والبحث يعيد دائماً قائمة فارغة
  // ============================================================
  Future<Map<String, dynamic>> getOpeningStockPaginated(
    String companyId, {
    int page = 1,
    int limit = 20,
    String? search,
    bool onlyUnposted = false,
    String? warehouseId,
    String? productId,
    String? periodId,
    String? cashBoxId,
  }) async {
    try {
      // 1. بناء الاستعلام الأساسي
      var query = _supabase.from('opening_stock').select('''
        *,
        product:product_id(*),
        warehouse:warehouse_id(*),
        cash_box:cash_boxes(id, code, name_ar),
        period:fiscal_periods(id, period_name)
      ''').eq('company_id', companyId);

      // 2. تطبيق الفلاتر
      if (search != null && search.isNotEmpty) {
        // 🔧 البحث بالأعمدة الصحيحة (name/code/barcode) في استعلام واحد
        final productIds = await _supabase
            .from('products')
            .select('id')
            .or('name.ilike.%$search%,code.ilike.%$search%,barcode.ilike.%$search%');

        if (productIds.isNotEmpty) {
          final ids = productIds.map((p) => p['id'] as String).toList();
          query = query.inFilter('product_id', ids);
        } else {
          return {
            'data': [],
            'currentPage': page,
            'totalPages': 0,
            'totalRecords': 0,
            'hasMore': false,
          };
        }
      }

      if (onlyUnposted) {
        query = query.eq('is_posted', false);
      }

      if (warehouseId != null && warehouseId.isNotEmpty) {
        query = query.eq('warehouse_id', warehouseId);
      }

      if (productId != null && productId.isNotEmpty) {
        query = query.eq('product_id', productId);
      }

      if (periodId != null && periodId.isNotEmpty) {
        query = query.eq('period_id', periodId);
      }

      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        query = query.eq('cash_box_id', cashBoxId);
      }

      // 3. حساب العدد الإجمالي
      var countQuery = _supabase
          .from('opening_stock')
          .select('id')
          .eq('company_id', companyId);
      if (onlyUnposted) {
        countQuery = countQuery.eq('is_posted', false);
      }
      if (warehouseId != null && warehouseId.isNotEmpty) {
        countQuery = countQuery.eq('warehouse_id', warehouseId);
      }
      if (productId != null && productId.isNotEmpty) {
        countQuery = countQuery.eq('product_id', productId);
      }
      if (periodId != null && periodId.isNotEmpty) {
        countQuery = countQuery.eq('period_id', periodId);
      }
      if (cashBoxId != null && cashBoxId.isNotEmpty) {
        countQuery = countQuery.eq('cash_box_id', cashBoxId);
      }

      final countResponse = await countQuery;
      final totalRecords = countResponse.length;

      // 4. حساب إجمالي الصفحات
      final totalPages = limit > 0 ? (totalRecords / limit).ceil() : 0;

      // 5. جلب البيانات مع الترحيل
      final offset = (page - 1) * limit;

      final response = await query
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1);

      final data =
          response.map((json) => OpeningStockModel.fromJson(json)).toList();

      return {
        'data': data,
        'currentPage': page,
        'totalPages': totalPages,
        'totalRecords': totalRecords,
        'hasMore': page < totalPages,
        'limit': limit,
      };
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching paginated opening stock: $e');
      return {
        'data': [],
        'currentPage': page,
        'totalPages': 0,
        'totalRecords': 0,
        'hasMore': false,
        'error': e.toString(),
      };
    }
  }

  // ============================================================
  // 📋 جلب الأرصدة حسب الصندوق
  // ============================================================
  Future<List<OpeningStockModel>> getOpeningStockByCashBox({
    required String companyId,
    required String cashBoxId,
  }) async {
    try {
      final response = await _supabase
          .from('opening_stock')
          .select('''
            *,
            product:product_id(*),
            warehouse:warehouse_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''')
          .eq('company_id', companyId)
          .eq('cash_box_id', cashBoxId)
          .order('created_at', ascending: false);

      return response.map((json) => OpeningStockModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching opening stock by cash box: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب رصيد افتتاحي بالمعرف (مع دعم الصندوق)
  // ============================================================
  Future<OpeningStockModel?> getOpeningStockById(
    String id, {
    String? cashBoxId,
  }) async {
    try {
      var query = _supabase.from('opening_stock').select('''
            *,
            product:product_id(*),
            warehouse:warehouse_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''').eq('id', id);

      if (cashBoxId != null) {
        query = query.eq('cash_box_id', cashBoxId);
      }

      final response = await query.maybeSingle();

      if (response == null) return null;
      return OpeningStockModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching opening stock by id: $e');
      return null;
    }
  }

  // ============================================================
  // ➕ إضافة رصيد افتتاحي (مع ترحيل تلقائي)
  // ✅ الترحيل يتم مباشرة بعد الإدخال (عبر postOpeningStock المصلَّحة)
  // ============================================================
  Future<OpeningStockModel?> addOpeningStock(
    OpeningStockModel stock, {
    String? periodId,
    String? cashBoxId,
  }) async {
    try {
      if (cashBoxId != null) {
        final isValid = await _validateCashBox(cashBoxId, stock.companyId);
        if (!isValid) {
          throw Exception('tr_local_826757'.tr());
        }
      }

      String? finalPeriodId = periodId ?? stock.periodId;

      if (finalPeriodId == null || finalPeriodId.isEmpty) {
        final period = await _periodService.getPeriodByDate(
          stock.companyId,
          DateTime.now(),
        );
        if (period != null && !period.isClosed) {
          finalPeriodId = period.id;
        }
      }

      if (finalPeriodId == null || finalPeriodId.isEmpty) {
        throw Exception('tr_local_869661'.tr());
      }

      final existing = await _supabase
          .from('opening_stock')
          .select()
          .eq('company_id', stock.companyId)
          .eq('product_id', stock.productId)
          .eq('warehouse_id', stock.warehouseId)
          .eq('period_id', finalPeriodId)
          .maybeSingle();

      if (existing != null) {
        throw Exception(
            'tr_local_c964a7'.tr());
      }

      final data = stock.toJson();
      data['period_id'] = finalPeriodId;
      if (cashBoxId != null) {
        data['cash_box_id'] = cashBoxId;
      }

      final response =
          await _supabase.from('opening_stock').insert(data).select().single();

      final inserted = OpeningStockModel.fromJson(response);

      final userId = stock.createdBy ?? 'system';

      final posted = await postOpeningStock(
        inserted.id!,
        userId,
        cashBoxId: cashBoxId,
      );

      if (!posted) {
        throw Exception('tr_local_c23f38'.tr());
      }

      return inserted;
    } catch (e) {
      if (kDebugMode) print('❌ Error adding opening stock: $e');
      return null;
    }
  }

  // ============================================================
  // ➕ إضافة دفعة واحدة (عدة منتجات) - مع ترحيل تلقائي
  // ✅ آمن للتكرار: postOpeningStock يفحص is_posted والحركة
  //    والقيد قبل أي كتابة (كل خطوة idempotent)
  // ============================================================
  Future<bool> addBulkOpeningStock(
    List<OpeningStockModel> stocks, {
    String? periodId,
    String? cashBoxId,
  }) async {
    try {
      if (stocks.isEmpty) return true;

      final companyId = stocks.first.companyId;

      if (cashBoxId != null) {
        final isValid = await _validateCashBox(cashBoxId, companyId);
        if (!isValid) {
          throw Exception('tr_local_826757'.tr());
        }
      }

      String? finalPeriodId = periodId;
      if (finalPeriodId == null || finalPeriodId.isEmpty) {
        final period = await _periodService.getPeriodByDate(
          companyId,
          DateTime.now(),
        );
        if (period != null && !period.isClosed) {
          finalPeriodId = period.id;
        }
      }

      final data = stocks.map((s) {
        final json = s.toJson();
        json['period_id'] = finalPeriodId;
        if (cashBoxId != null) {
          json['cash_box_id'] = cashBoxId;
        }
        return json;
      }).toList();

      final inserted =
          await _supabase.from('opening_stock').insert(data).select('id');

      final userId = stocks.first.createdBy ?? 'system';

      for (var row in inserted) {
        await postOpeningStock(
          row['id'],
          userId,
          cashBoxId: cashBoxId,
        );
      }

      return true;
    } catch (e) {
      if (kDebugMode) print('❌ Error adding bulk opening stock: $e');
      return false;
    }
  }

  // ============================================================
  // ✏️ تحديث رصيد افتتاحي (غير مرحل فقط — التصحيح بعد الترحيل
  //    يكون عبر عكس الرصيد أو تسوية جرد)
  // ============================================================
  Future<OpeningStockModel?> updateOpeningStock(
    String id,
    Map<String, dynamic> data, {
    String? cashBoxId,
  }) async {
    try {
      final stock = await getOpeningStockById(id);
      if (stock == null) {
        if (kDebugMode) print('❌ الرصيد الافتتاحي غير موجود: $id');
        return null;
      }
      if (stock.isPosted) {
        throw Exception('tr_local_82cc82'.tr());
      }

      final companyId = stock.companyId;
      if (cashBoxId != null) {
        final isValid = await _validateCashBox(cashBoxId, companyId);
        if (!isValid) {
          throw Exception('tr_local_826757'.tr());
        }
        data['cash_box_id'] = cashBoxId;
      }

      final payload = Map<String, dynamic>.from(data)
        ..remove('posted_by')
        ..remove('updated_at');
      if (payload.containsKey('base_amount')) {
        payload['base_currency_total_cost'] = payload.remove('base_amount');
      }
      if (payload.containsKey('currency_code')) {
        payload['original_currency_code'] = payload.remove('currency_code');
      }
      payload.remove('exchange_rate');
      final response = await _supabase
          .from('opening_stock')
          .update(payload)
          .eq('id', id)
          .select()
          .single();

      return OpeningStockModel.fromJson(response);
    } catch (e) {
      if (kDebugMode) print('❌ Error updating opening stock: $e');
      return null;
    }
  }

  // ============================================================
  // ❌ حذف رصيد افتتاحي (غير مرحل فقط)
  // ============================================================
  Future<bool> deleteOpeningStock(String id) async {
    try {
      final stock = await getOpeningStockById(id);
      if (stock != null && stock.isPosted) {
        throw Exception('tr_local_ed7683'.tr());
      }

      await _supabase.from('opening_stock').delete().eq('id', id);
      return true;
    } catch (e) {
      if (kDebugMode) print('❌ Error deleting opening stock: $e');
      return false;
    }
  }

  // ============================================================
  // ✅ ترحيل رصيد افتتاحي (المحرك المصلَّح)
  // 🔧 الإصلاحات الجوهرية:
  //    - ❌ (محذوفة) الخطوة 6: تحديث products.quantity مباشرة —
  //      كانت تضاعف الافتتاحية مع التريغر (+10 يدوي +10 من الحركة)
  //    - ✅ الحركة مرتبطة بالمستند (reference_type='opening_stock',
  //      reference_id=معرف المستند) → درع التكرار + قابلية العكس
  //    - ✅ كل خطوة idempotent باستقلال: الحركة تُفحص منفصلة عن
  //      القيد (إصلاح حالة "قيد موجود بلا حركة" العالقة قديماً)
  //    - ✅ branchId من المخزن → branch_inventory يتحدث (POS)
  // ============================================================
  Future<bool> postOpeningStock(
    String id,
    String userId, {
    String? cashBoxId,
  }) async {
    try {
      // 1️⃣ جلب بيانات الرصيد الافتتاحي
      final stockResponse = await _supabase
          .from('opening_stock')
          .select('*')
          .eq('id', id)
          .maybeSingle();

      if (stockResponse == null) {
        debugPrint('❌ الرصيد الافتتاحي غير موجود');
        return false;
      }

      // 2️⃣ التحقق من أنه غير مرحل بالفعل (لمنع التكرار)
      if (stockResponse['is_posted'] == true) {
        debugPrint('⚠️ الرصيد مرحل بالفعل، لن يتم تكرار الترحيل');
        return true; // ✅ يعتبر نجاحاً
      }

      final companyId = stockResponse['company_id'] as String;
      final productId = stockResponse['product_id'] as String;
      final warehouseId = stockResponse['warehouse_id'] as String;
      final quantity = (stockResponse['quantity'] ?? 0).toDouble();
      final unitCost = (stockResponse['base_currency_unit_cost'] ?? stockResponse['unit_cost'] ?? 0).toDouble();
      final periodId = stockResponse['period_id'] as String?;

      // 3️⃣ التحقق من صحة الصندوق
      if (cashBoxId != null) {
        final isValid = await _validateCashBox(cashBoxId, companyId);
        if (!isValid) {
          throw Exception('tr_local_826757'.tr());
        }
      }

      // 4️⃣ التحقق من الفترة المالية
      if (periodId != null && periodId.isNotEmpty) {
        final period = await _periodService.getPeriodById(periodId);
        if (period != null && period.isClosed) {
          throw Exception('tr_local_114679'.tr());
        }
      }

      // 5️⃣ 🆕 الحركة المخزنية — المرتبطة بالمستند
      //    (فحص مسبق مستقل: قد يوجد قيد قديم بلا حركة — هذه
      //    الحالة كانت عالقة للأبد في النسخة السابقة)
      final existingMovement = await _supabase
          .from('stock_movements')
          .select('id')
          .eq('reference_type', 'opening_stock')
          .eq('reference_id', id)
          .maybeSingle();

      if (existingMovement == null) {
        // جلب فرع المخزن ليُصان branch_inventory أيضاً
        final warehouseRow = await _supabase
            .from('warehouses')
            .select('branch_id')
            .eq('id', warehouseId)
            .maybeSingle();
        final warehouseBranchId = warehouseRow?['branch_id'] as String?;

        // ❌ (محذوف) التحديث المباشر لـ products.quantity —
        //    كان السبب في مضاعفة الرصيد الافتتاحي (+يدوي +تريغر)
        // ✅ الحركة الواحدة → التريغر يصون كل جداول الرصيد
        final movement = await _stockMovementService.createStockMovement(
          StockMovementModel(
            movementNumber: '',
            movementType: StockMovementModel.typeInitialBalance,
            productId: productId,
            warehouseId: warehouseId,
            branchId: warehouseBranchId, // 🆕 POS يرى الافتتاحية فوراً
            quantity: quantity,
            unitCost: unitCost, // ✅ يُحفظ فعلياً (القيمة الافتتاحية موثقة)
            referenceType: 'opening_stock',
            referenceId: id, // 🔗 ربط المستند — درع التكرار + العكس
            notes: 'رصيد افتتاحي (مستند OS: $id)',
            createdBy: userId,
            companyId: companyId,
            periodId: periodId,
            createdAt: DateTime.now(),
          ),
          periodId: periodId,
        );

        if (movement == null) {
          throw Exception('tr_local_00205b'.tr());
        }
      } else {
        debugPrint('♻️ حركة مخزنية موجودة مسبقاً للمستند $id — تخطي');
      }

      // 6️⃣ التحقق من وجود قيد محاسبي مسبق (لمنع التكرار)
      final referenceKey = 'OPENING-STOCK-$id';
      final existingEntry = await _supabase
          .from('journal_entries')
          .select('id')
          .eq('reference', referenceKey)
          .eq('entry_type', 'OPENING')
          .maybeSingle();

      if (existingEntry != null) {
        debugPrint('⚠️ يوجد قيد محاسبي مسبق للمستند $id');

        // ✅ تحديث الحالة فقط (الحركة عولجت أعلاه بشكل مستقل)
        final updateResult = await _supabase
            .from('opening_stock')
            .update({
              'is_posted': true,
              'posted_at': DateTime.now().toIso8601String(),
              
            })
            .eq('id', id)
            .select('is_posted')
            .maybeSingle();

        if (updateResult != null && updateResult['is_posted'] == true) {
          debugPrint('✅ تم تحديث حالة الرصيد بنجاح: $id');
          return true;
        } else {
          throw Exception('tr_local_958912'.tr());
        }
      }

      // 7️⃣ إنشاء قيد محاسبي (مرة واحدة فقط)
      final inventoryAccount =
          await _accountingService.getInventoryAccount(companyId);
      final capitalAccount =
          await _accountingService.getCapitalAccount(companyId);

      if (inventoryAccount != null && capitalAccount != null) {
        final totalValue = quantity * unitCost;

        final details = <JournalDetailModel>[
          JournalDetailModel(
            entryId: '',
            accountId: inventoryAccount.id!,
            debit: totalValue,
            credit: 0,
            description: 'tr_local_8a6f30'.tr(),
          ),
          JournalDetailModel(
            entryId: '',
            accountId: capitalAccount.id!,
            debit: 0,
            credit: totalValue,
            description: 'tr_local_8a6f30'.tr(),
          ),
        ];

        final result = await _accountingService.postJournalEntry(
          companyId: companyId,
          date: DateTime.now(),
          description: 'tr_local_9d4d44'.tr(),
          reference: referenceKey, // ✅ مفتاح فريد
          createdBy: userId,
          details: details,
          entryType: 'OPENING',
          periodId: periodId,
          cashBoxId: cashBoxId,
        );

        if (!result['success']) {
          throw Exception('فشل ترحيل القيد المحاسبي: ${result['error']}');
        }
      } else {
        if (kDebugMode) {
          print('⚠️ حسابات المخزون/رأس المال غير مهيأة — '
              'tr_local_67c6d2'.tr());
        }
      }

      // 8️⃣ تحديث حالة الرصيد
      final updateResult = await _supabase
          .from('opening_stock')
          .update({
            'is_posted': true,
            'posted_at': DateTime.now().toIso8601String(),
            
          })
          .eq('id', id)
          .select('is_posted')
          .maybeSingle();

      if (updateResult == null || updateResult['is_posted'] != true) {
        throw Exception('tr_local_958912'.tr());
      }

      debugPrint('✅ تم ترحيل الرصيد الافتتاحي بنجاح: $id');
      return true;
    } catch (e) {
      debugPrint('❌ Error posting opening stock: $e');
      return false;
    }
  }

  // ============================================================
  // 🔄 🆕 عكس رصيد افتتاحي مرحَّل (بديل الحذف — معيار ERP)
  //    يعكس حركة المخزون (المخزون يعود لما قبل الافتتاحية)
  //    ⚠️ القيد المحاسبي لا يُعكس هنا — عالجه من وحدة المحاسبة
  // ============================================================
  Future<bool> reversePostedOpeningStock({
    required String id,
    required String userId,
    String? reason,
  }) async {
    try {
      final stock = await getOpeningStockById(id);
      if (stock == null) return false;
      if (!stock.isPosted) {
        throw Exception('tr_local_5379c4'.tr());
      }

      // عكس الحركة المرتبطة بالمستند (الكمية تُستعاد تلقائياً)
      final reversed = await _stockMovementService.reverseMovementsForReference(
        referenceType: 'opening_stock',
        referenceId: id,
        userId: userId,
        reason: reason ?? 'عكس رصيد افتتاحي (مستند: $id)',
      );

      if (reversed == 0) {
        throw Exception('tr_local_159a1d'.tr());
      }

      // إلغاء حالة الترحيل (يسمح بالتعديل/الحذف لاحقاً)
      await _supabase.from('opening_stock').update({
        'is_posted': false,
        'posted_at': null,
      }).eq('id', id);

      return true;
    } catch (e) {
      if (kDebugMode) print('❌ Error reversing opening stock: $e');
      return false;
    }
  }

  // ============================================================
  // ✅ ترحيل جميع الأرصدة دفعة واحدة (مع دعم الصندوق)
  // ✅ آمن للتكرار — كل مستند يُفحص قبل الترحيل
  // ============================================================
  Future<int> postAllOpeningStock(
    String companyId,
    String userId, {
    String? periodId,
    String? cashBoxId,
  }) async {
    try {
      final unposted = await getUnpostedOpeningStock(companyId,
          periodId: periodId, cashBoxId: cashBoxId);
      int successCount = 0;

      for (var stock in unposted) {
        if (stock.id != null) {
          final success =
              await postOpeningStock(stock.id!, userId, cashBoxId: cashBoxId);
          if (success) successCount++;
        }
      }

      return successCount;
    } catch (e) {
      if (kDebugMode) print('❌ Error posting all opening stock: $e');
      return 0;
    }
  }

  // ============================================================
  // 📊 إحصائيات (مع دعم الصندوق)
  // ============================================================
  Future<Map<String, dynamic>> getOpeningStockStats(
    String companyId, {
    String? periodId,
    String? cashBoxId,
  }) async {
    try {
      List<OpeningStockModel> stocks;
      if (periodId != null && periodId.isNotEmpty) {
        stocks = await getOpeningStockByPeriod(
          companyId: companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
        );
      } else {
        stocks = await getOpeningStock(companyId,
            cashBoxId: cashBoxId, periodId: periodId);
      }

      double totalValue = 0;
      int totalItems = 0;
      int postedCount = 0;
      Map<String, double> valueByWarehouse = {};

      for (var s in stocks) {
        totalValue += s.totalCost;
        totalItems++;
        if (s.isPosted) postedCount++;
        final warehouseName = s.warehouse?.name ?? 'unknown'.tr();
        valueByWarehouse[warehouseName] =
            (valueByWarehouse[warehouseName] ?? 0) + s.totalCost;
      }

      final currentPeriod = await _periodService.getCurrentPeriod(companyId);
      final periodName = currentPeriod?.periodName ?? 'lbl_بدون_فترة'.tr();

      return {
        'totalItems': totalItems,
        'totalValue': totalValue,
        'formattedTotalValue': '${totalValue.toStringAsFixed(2)} ر.ي',
        'postedCount': postedCount,
        'unpostedCount': totalItems - postedCount,
        'valueByWarehouse': valueByWarehouse,
        'periodName': periodName,
        'periodId': currentPeriod?.id,
        'cashBoxId': cashBoxId,
      };
    } catch (e) {
      return {
        'totalItems': 0,
        'totalValue': 0.0,
        'formattedTotalValue': 'tr_local_dad87a'.tr(),
        'postedCount': 0,
        'unpostedCount': 0,
        'valueByWarehouse': {},
        'periodName': 'lbl_بدون_فترة'.tr(),
        'periodId': null,
        'cashBoxId': cashBoxId,
      };
    }
  }

  // ============================================================
  // 📊 إحصائيات حسب الصندوق
  // ============================================================
  Future<Map<String, dynamic>> getOpeningStockStatsByCashBox({
    required String companyId,
    required String cashBoxId,
  }) async {
    try {
      final stocks = await getOpeningStockByCashBox(
        companyId: companyId,
        cashBoxId: cashBoxId,
      );

      double totalValue = 0;
      int totalItems = 0;
      int postedCount = 0;
      Map<String, double> valueByWarehouse = {};

      for (var s in stocks) {
        totalValue += s.totalCost;
        totalItems++;
        if (s.isPosted) postedCount++;
        final warehouseName = s.warehouse?.name ?? 'unknown'.tr();
        valueByWarehouse[warehouseName] =
            (valueByWarehouse[warehouseName] ?? 0) + s.totalCost;
      }

      return {
        'totalItems': totalItems,
        'totalValue': totalValue,
        'formattedTotalValue': '${totalValue.toStringAsFixed(2)} ر.ي',
        'postedCount': postedCount,
        'unpostedCount': totalItems - postedCount,
        'valueByWarehouse': valueByWarehouse,
        'cashBoxId': cashBoxId,
      };
    } catch (e) {
      return {
        'totalItems': 0,
        'totalValue': 0.0,
        'formattedTotalValue': 'tr_local_dad87a'.tr(),
        'postedCount': 0,
        'unpostedCount': 0,
        'valueByWarehouse': {},
        'cashBoxId': cashBoxId,
      };
    }
  }

  // ============================================================
  // 🔍 التحقق من وجود رصيد لمنتج في مخزن وفترة
  // ============================================================
  Future<bool> hasOpeningStock({
    required String companyId,
    required String productId,
    required String warehouseId,
    String? periodId,
  }) async {
    try {
      if (periodId != null && periodId.isNotEmpty) {
        final response = await _supabase
            .from('opening_stock')
            .select('id')
            .eq('company_id', companyId)
            .eq('product_id', productId)
            .eq('warehouse_id', warehouseId)
            .eq('period_id', periodId)
            .maybeSingle();

        return response != null;
      }

      final response = await _supabase
          .from('opening_stock')
          .select('id')
          .eq('company_id', companyId)
          .eq('product_id', productId)
          .eq('warehouse_id', warehouseId)
          .maybeSingle();

      return response != null;
    } catch (e) {
      return false;
    }
  }

  // ============================================================
  // 📋 جلب الأرصدة حسب المنتج (مع دعم الصندوق)
  // ============================================================
  Future<List<OpeningStockModel>> getOpeningStockByProduct({
    required String companyId,
    required String productId,
    String? periodId,
    String? cashBoxId,
  }) async {
    try {
      var query = _supabase.from('opening_stock').select('''
            *,
            product:product_id(*),
            warehouse:warehouse_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''').eq('company_id', companyId).eq('product_id', productId);

      if (periodId != null && periodId.isNotEmpty) {
        query = query.eq('period_id', periodId);
      }

      if (cashBoxId != null) {
        query = query.eq('cash_box_id', cashBoxId);
      }

      final response = await query.order('created_at', ascending: false);

      return response.map((json) => OpeningStockModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching opening stock by product: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب الأرصدة حسب المخزن (مع دعم الصندوق)
  // ============================================================
  Future<List<OpeningStockModel>> getOpeningStockByWarehouse({
    required String companyId,
    required String warehouseId,
    String? periodId,
    String? cashBoxId,
  }) async {
    try {
      var query = _supabase.from('opening_stock').select('''
            *,
            product:product_id(*),
            warehouse:warehouse_id(*),
            cash_box:cash_boxes(id, code, name_ar)
          ''').eq('company_id', companyId).eq('warehouse_id', warehouseId);

      if (periodId != null && periodId.isNotEmpty) {
        query = query.eq('period_id', periodId);
      }

      if (cashBoxId != null) {
        query = query.eq('cash_box_id', cashBoxId);
      }

      final response = await query.order('created_at', ascending: false);

      return response.map((json) => OpeningStockModel.fromJson(json)).toList();
    } catch (e) {
      if (kDebugMode) print('❌ Error fetching opening stock by warehouse: $e');
      return [];
    }
  }

  // ============================================================
  // 📊 إحصائيات حسب الفترة (مع دعم الصندوق)
  // ============================================================
  Future<Map<String, dynamic>> getOpeningStockStatsByPeriod({
    required String companyId,
    required String periodId,
    String? cashBoxId,
  }) async {
    return await getOpeningStockStats(
      companyId,
      periodId: periodId,
      cashBoxId: cashBoxId,
    );
  }

  // ============================================================
  // ✅ ترحيل أرصدة الفترة بالكامل (مع دعم الصندوق)
  // ============================================================
  Future<Map<String, dynamic>> postPeriodOpeningStock({
    required String companyId,
    required String periodId,
    required String userId,
    String? cashBoxId,
  }) async {
    try {
      final period = await _periodService.getPeriodById(periodId);
      if (period == null) {
        return {
          'success': false,
          'error': 'tr_local_ad632b'.tr(),
        };
      }

      if (period.isClosed) {
        return {
          'success': false,
          'error': 'tr_local_88e7d2'.tr(),
        };
      }

      final unposted = await getUnpostedOpeningStock(companyId,
          periodId: periodId, cashBoxId: cashBoxId);

      if (unposted.isEmpty) {
        return {
          'success': true,
          'message': 'tr_local_0b992d'.tr(),
          'total': 0,
          'posted': 0,
        };
      }

      int posted = 0;
      int failed = 0;
      final errors = <String>[];

      for (var stock in unposted) {
        if (stock.id != null) {
          try {
            final success =
                await postOpeningStock(stock.id!, userId, cashBoxId: cashBoxId);
            if (success) {
              posted++;
            } else {
              failed++;
              errors.add('فشل ترحيل المنتج ${stock.productId}');
            }
          } catch (e) {
            failed++;
            errors.add('خطأ في ترحيل المنتج ${stock.productId}: $e');
          }
        }
      }

      return {
        'success': true,
        'message': 'تم ترحيل $posted من أصل ${unposted.length} رصيد',
        'total': unposted.length,
        'posted': posted,
        'failed': failed,
        'errors': errors,
      };
    } catch (e) {
      return {
        'success': false,
        'error': e.toString(),
      };
    }
  }
}