// lib/services/cash_box_service.dart

import 'package:flutter/foundation.dart';
import '../data/offline/offline_cache_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/default_entity_codes.dart';
import '../config/supabase_config.dart';
import '../models/cash_box_model.dart';
import 'accounting_service.dart';
import 'currency_service.dart';
import 'exchange_rate_service.dart';

import 'package:easy_localization/easy_localization.dart';
class CashBoxService {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final CurrencyService _currencyService = CurrencyService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();
  final AccountingService _accountingService = AccountingService();

  // جلب البيانات من الجدول الأساسي بدلاً من الـ view الوهمية
  static const String _cashBoxSelect = '''
    *,
    branch:company_branches(
      id,
      name,
      name_ar
    )
  ''';

  // ============================================================
  // جلب الصناديق

  Future<List<CashBoxModel>> getCashBoxes(
    String companyId, {
    String? branchId,
  }) async {
    final cache = OfflineCacheRepository();
    final scope = branchId ?? '';
    try {
      var query = _supabase
          .from('cash_boxes')
          .select(_cashBoxSelect)
          .eq('company_id', companyId)
          .eq('is_deleted', false);
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      final response =
          await query.order('is_default', ascending: false).order('code')
          .timeout(const Duration(seconds: 4));
      final rows = List<Map<String, dynamic>>.from(response);
      if (rows.isNotEmpty) {
        await cache.replaceScope(
          companyId: companyId,
          branchId: scope,
          entityType: 'cash_boxes',
          records: rows.map((row) => OfflineCacheRecord(
            companyId: companyId,
            branchId: scope,
            entityType: 'cash_boxes',
            entityId: row['id'].toString(),
            payload: row,
            fetchedAt: DateTime.now().toUtc(),
          )),
        );
      }
      final effectiveRows = rows.isNotEmpty
          ? rows
          : (await cache.getAll(
              companyId: companyId,
              branchId: scope,
              entityType: 'cash_boxes',
            )).map((record) => record.payload).toList();
      return await _convertRowsWithBalances(effectiveRows);
    } catch (e, stackTrace) {
      debugPrint('Error getting cash boxes: $e');
      debugPrintStack(stackTrace: stackTrace);
      final cached = await cache.getAll(
        companyId: companyId,
        branchId: scope,
        entityType: 'cash_boxes',
      );
      return await _convertRowsWithBalances(
        cached.map((record) => record.payload).toList(),
      );
    }
  }

  Future<List<CashBoxModel>> getActiveCashBoxes(
    String companyId, {
    String? branchId,
  }) async {
    final cache = OfflineCacheRepository();
    final scope = branchId ?? '';
    try {
      var query = _supabase
          .from('cash_boxes')
          .select(_cashBoxSelect)
          .eq('company_id', companyId)
          .eq('is_deleted', false)
          .eq('is_active', true)
          .eq('is_closed', false);
      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }
      final response =
          await query.order('is_default', ascending: false).order('code')
              .timeout(const Duration(seconds: 4));
      final rows = List<Map<String, dynamic>>.from(response);
      // An empty response can be caused by a transiently incomplete
      // permission/session refresh. Preserve the last known-good snapshot;
      // an explicit empty list is returned only when no snapshot exists.
      if (rows.isNotEmpty) {
        await cache.replaceScope(
          companyId: companyId,
          branchId: scope,
          entityType: 'active_cash_boxes',
          records: rows.map((row) => OfflineCacheRecord(
            companyId: companyId,
            branchId: scope,
            entityType: 'active_cash_boxes',
            entityId: row['id'].toString(),
            payload: row,
            fetchedAt: DateTime.now().toUtc(),
          )),
        );
      }
      final effectiveRows = rows.isNotEmpty
          ? rows
          : (await cache.getAll(
              companyId: companyId,
              branchId: scope,
              entityType: 'active_cash_boxes',
            )).map((record) => record.payload).toList();
      return await _convertRowsWithBalances(effectiveRows);
    } catch (e, stackTrace) {
      debugPrint('Error getting active cash boxes: $e');
      debugPrintStack(stackTrace: stackTrace);
      final cached = await cache.getAll(
        companyId: companyId,
        branchId: scope,
        entityType: 'active_cash_boxes',
      );
      return await _convertRowsWithBalances(
        cached.map((record) => record.payload).toList(),
      );
    }
  }

    Future<CashBoxModel?> getDefaultCashBox(
    String companyId, {
    String? branchId,
  }) async {
    try {
      var query = _supabase
          .from('cash_boxes')
          .select(_cashBoxSelect)
          .eq('company_id', companyId)
          .eq('is_deleted', false)
          .eq('is_default', true)
          .eq('is_active', true)
          .eq('is_closed', false);

      if (branchId != null && branchId.isNotEmpty) {
        query = query.eq('branch_id', branchId);
      }

      final response =
          await query.order('created_at', ascending: true).limit(1);

      final rows = List<Map<String, dynamic>>.from(response);
      if (rows.isEmpty) return null;

      final result = await _convertRowsWithBalances(rows);
      return result.isEmpty ? null : result.first;
    } catch (e, stackTrace) {
      debugPrint('Error getting default cash box: $e');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
  }

  Future<CashBoxModel?> getCashBoxById(String id) async {
    final cache = OfflineCacheRepository();
    for (final entityType in ['cash_boxes', 'active_cash_boxes']) {
      final cached = await cache.getByEntityId(
        entityType: entityType,
        entityId: id,
      );
      if (cached != null) {
        final converted = await _convertRowsWithBalances([cached.payload]);
        if (converted.isNotEmpty) return converted.first;
      }
    }
    try {
      final response = await _supabase
          .from('cash_boxes')
          .select(_cashBoxSelect)
          .eq('id', id)
          .eq('is_deleted', false)
          .maybeSingle();

      if (response == null) return null;

      final row = Map<String, dynamic>.from(response);
      await cache.put(OfflineCacheRecord(
        companyId: row['company_id'].toString(),
        branchId: row['branch_id']?.toString() ?? '',
        entityType: 'cash_boxes',
        entityId: id,
        payload: row,
        fetchedAt: DateTime.now().toUtc(),
      ));
      final result = await _convertRowsWithBalances([row]);
      return result.isEmpty ? null : result.first;
    } catch (e, stackTrace) {
      debugPrint('Error getting cash box by id: $e');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
  }

  Future<CashBoxModel?> getCashBoxByCode(
    String companyId,
    String code,
  ) async {
    try {
      final response = await _supabase
          .from('cash_boxes')
          .select(_cashBoxSelect)
          .eq('company_id', companyId)
          .eq('code', code)
          .eq('is_deleted', false)
          .maybeSingle();

      if (response == null) return null;

      final rows = <Map<String, dynamic>>[
        Map<String, dynamic>.from(response),
      ];

      final result = await _convertRowsWithBalances(rows);
      return result.isEmpty ? null : result.first;
    } catch (e, stackTrace) {
      debugPrint('Error getting cash box by code: $e');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
  }

  // ============================================================
  // 💰 الرصيد — من base_currency_balance مباشرة
  // ============================================================

  /// ✅ يُقرأ من cash_boxes.base_currency_balance
  /// يُحدَّث من RPC sync_cash_box_balance_v2 عبر post_journal_entry_v2
  Future<double> getCashBoxBalance(String cashBoxId) async {
    try {
      final response = await _supabase
          .from('cash_boxes')
          .select('base_currency_balance')
          .eq('id', cashBoxId)
          .eq('is_deleted', false)
          .maybeSingle();

      if (response == null) return 0.0;
      return _toDouble(response['base_currency_balance']);
    } catch (e, stackTrace) {
      debugPrint('Error getting cash box balance: $e');
      debugPrintStack(stackTrace: stackTrace);
      return 0.0;
    }
  }

  Future<List<CashBoxModel>> _convertRowsWithBalances(
    List<Map<String, dynamic>> rows,
  ) async {
    // ✅ بدون cash_box_summary — نقرأ من cash_boxes مباشرة
    return rows.map((row) {
      final r = Map<String, dynamic>.from(row);
      if (r['current_balance'] == null) {
        r['current_balance'] = _toDouble(
          r['base_currency_balance'] ?? r['opening_balance'] ?? 0,
        );
      }
      return CashBoxModel.fromJson(r);
    }).toList();
  }

  // ============================================================
  // إنشاء صندوق مع ربط ذاتي بالحساب
  // ============================================================

  Future<CashBoxModel?> createCashBox({
    required String companyId,
    required String code,
    required String name,
    required String nameAr,
    String boxType = 'main',
    double openingBalance = 0,
    String currencyCode = 'YER',
    String? branchId,
    String? periodId,
    bool isDefault = false,
    String? description,
    String? createdBy,
    String? accountId, // اختياري — إذا null يُنشأ تلقائيًا
  }) async {
    try {
      final existing = await getCashBoxByCode(companyId, code);
      if (existing != null) {
        throw Exception('tr_local_85ddbb'.tr());
      }

      if (isDefault) {
        await _supabase
            .from('cash_boxes')
            .update({
              'is_default': false,
              'updated_at': DateTime.now().toIso8601String(),
            })
            .eq('company_id', companyId)
            .eq('is_deleted', false);
      }

      // ============================================================
      // 🔗 الربط الذاتي: إنشاء حساب فرعي تحت 1100
      // ============================================================
      String? finalAccountId = accountId;

      if (finalAccountId == null) {
        final subAccount = await _accountingService.createNextSubAccount(
          companyId: companyId,
          parentCode: '1100',
          name: name,
          nameAr: nameAr,
          type: 'asset',
        );
        finalAccountId = subAccount?.id;
        if (finalAccountId == null) {
          debugPrint('⚠️ فشل إنشاء حساب فرعي للصندوق $code');
        }
      }

      // ============================================================
      // العملة
      // ============================================================
      final baseCurrency =
          await _currencyService.getCompanyBaseCurrency(companyId);
      final baseCurrencyCode = baseCurrency?.code ?? 'YER';

      double? baseCurrencyBalance;
      double exchangeRate = 1.0;

      if (currencyCode != baseCurrencyCode) {
        final rate = await _exchangeRateService.getExchangeRateValue(
          fromCurrencyCode: currencyCode,
          toCurrencyCode: baseCurrencyCode,
          companyId: companyId,
        );
        if (rate != null && rate > 0) {
          exchangeRate = rate;
          baseCurrencyBalance = openingBalance * exchangeRate;
        }
      } else {
        baseCurrencyBalance = openingBalance;
      }

      // ============================================================
      // البيانات
      // ============================================================
      final data = <String, dynamic>{
        'company_id': companyId,
        'code': code,
        'name': name,
        'name_ar': nameAr,
        'box_type': boxType,
        'opening_balance': openingBalance,
        'currency_code': currencyCode,
        'company_currency_code': baseCurrencyCode,
        'base_currency_balance': baseCurrencyBalance,
        'exchange_rate': exchangeRate,
        'branch_id': branchId,
        'period_id': periodId,
        'is_default': isDefault,
        'is_active': true,
        'is_closed': false,
        'is_deleted': false,
        'description': description,
        'account_id': finalAccountId,
      };

      if (_isUuid(createdBy)) {
        data['created_by'] = createdBy;
      }

      final response =
          await _supabase.from('cash_boxes').insert(data).select('id').single();

      return await getCashBoxById(response['id'].toString());
    } catch (e, stackTrace) {
      debugPrint('Error creating cash box: $e');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
  }

  // ============================================================
  // الصندوق الافتراضي
  // ============================================================

  Future<CashBoxModel?> createDefaultCashBox(
    String companyId, {
    String? accountId,
  }) async {
    final existing = await getCashBoxByCode(
      companyId,
      DefaultEntityCodes.cashBox,
    );

    if (existing != null) {
      // إذا لم يكن له حساب، أضفه
      if (existing.accountId == null) {
        final subAccount = await _accountingService.createNextSubAccount(
          companyId: companyId,
          parentCode: '1100',
          name: existing.name,
          nameAr: existing.nameAr,
          type: 'asset',
        );
        if (subAccount?.id != null) {
          return await updateCashBox(existing.id!, {
            'account_id': subAccount!.id,
          });
        }
      }
      return existing;
    }

    return await createCashBox(
      companyId: companyId,
      code: DefaultEntityCodes.cashBox,
      name: 'Main Cash Box',
      nameAr: 'tr_local_cc80f9'.tr(),
      boxType: 'main',
      openingBalance: 0,
      currencyCode: 'YER',
      isDefault: true,
      description: 'tr_local_8bc7cd'.tr(),
      // accountId: null → createCashBox يُنشئه
    );
  }

  Future<bool> hasDefaultCashBox(String companyId) async {
    final cashBox = await getCashBoxByCode(
      companyId,
      DefaultEntityCodes.cashBox,
    );
    return cashBox != null;
  }

  // ============================================================
  // تحديث وحذف وإغلاق الصناديق
  // ============================================================

  Future<CashBoxModel?> updateCashBox(
    String id,
    Map<String, dynamic> data,
  ) async {
    try {
      final cleanData = Map<String, dynamic>.from(data);
      cleanData.remove('current_balance'); // لا يُحفظ بل يُحسب

      if (cleanData['is_default'] == true) {
        final existingBox = await _supabase
            .from('cash_boxes')
            .select('company_id')
            .eq('id', id)
            .maybeSingle();

        final companyId = existingBox?['company_id']?.toString();
        if (companyId != null) {
          await _supabase
              .from('cash_boxes')
              .update({'is_default': false})
              .eq('company_id', companyId)
              .neq('id', id);
        }
      }

      cleanData['updated_at'] = DateTime.now().toIso8601String();

      final response = await _supabase
          .from('cash_boxes')
          .update(cleanData)
          .eq('id', id)
          .select('id')
          .single();

      return await getCashBoxById(response['id'].toString());
    } catch (e, stackTrace) {
      debugPrint('Error updating cash box: $e');
      debugPrintStack(stackTrace: stackTrace);
      return null;
    }
  }

  Future<bool> deleteCashBox(String id, {String? deletedBy}) async {
    try {
      await _supabase.from('cash_boxes').update({
        'is_deleted': true,
        'is_active': false,
        'deleted_at': DateTime.now().toIso8601String(),
      }).eq('id', id);
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> closeCashBox(
    String id, {
    String? closedBy,
  }) async {
    try {
      final data = <String, dynamic>{
        'is_closed': true,
        'closed_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };

      if (_isUuid(closedBy)) {
        data['closed_by'] = closedBy;
      }

      await _supabase
          .from('cash_boxes')
          .update(data)
          .eq('id', id)
          .eq('is_deleted', false);

      return true;
    } catch (e, stackTrace) {
      debugPrint('Error closing cash box: $e');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  Future<bool> reopenCashBox(String id) async {
    try {
      await _supabase
          .from('cash_boxes')
          .update({
            'is_closed': false,
            'closed_at': null,
            'closed_by': null,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', id)
          .eq('is_deleted', false);

      return true;
    } catch (e, stackTrace) {
      debugPrint('Error reopening cash box: $e');
      debugPrintStack(stackTrace: stackTrace);
      return false;
    }
  }

  // ============================================================
  // الإحصائيات
  // ============================================================

  Future<Map<String, dynamic>> getCashBoxStats(String companyId) async {
    final boxes = await getCashBoxes(companyId);
    final activeBoxes = boxes.where((b) => b.isActive && !b.isClosed).length;
    final closedBoxes = boxes.where((b) => b.isClosed).length;
    final totalBalance =
        boxes.fold<double>(0.0, (sum, b) => sum + b.currentBalance);

    return {
      'total_boxes': boxes.length,
      'active_boxes': activeBoxes,
      'closed_boxes': closedBoxes,
      'total_balance': totalBalance,
      'boxes': boxes,
    };
  }

  Future<List<Map<String, dynamic>>> getCashBoxTransactions(
    String cashBoxId, {
    DateTime? startDate,
    DateTime? endDate,
    int? limit,
  }) async {
    try {
      var query = _supabase.from('cash_box_transactions').select('''
            *,
            journal_entry:journal_entry_id(
              id,
              date,
              description,
              reference,
              entry_type
            )
          ''').eq('cash_box_id', cashBoxId);

      if (startDate != null) {
        query = query.gte('created_at', startDate.toIso8601String());
      }
      if (endDate != null) {
        query = query.lte('created_at', endDate.toIso8601String());
      }

      final response = await query.order('created_at', ascending: false);
      List<Map<String, dynamic>> list =
          List<Map<String, dynamic>>.from(response);

      if (limit != null && limit > 0 && list.length > limit) {
        list = list.sublist(0, limit);
      }
      return list;
    } catch (e) {
      return [];
    }
  }

  // ============================================================
  // أدوات مساعدة
  // ============================================================

  double _toDouble(dynamic value) {
    if (value == null) return 0.0;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0.0;
  }

  bool _isUuid(String? value) {
    if (value == null || value.isEmpty) return false;
    final uuidRegex = RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$');
    return uuidRegex.hasMatch(value);
  }
}
