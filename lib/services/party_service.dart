// lib/services/party_service.dart

import 'package:flutter/foundation.dart';
import '../data/offline/offline_cache_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/party_model.dart';
import '../models/account_model.dart';
import '../models/journal_detail_model.dart';
import 'accounting_service.dart';
import 'currency_service.dart';
import 'exchange_rate_service.dart';

import 'package:easy_localization/easy_localization.dart';
class PartyService extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;

  final AccountingService _accountingService = AccountingService();
  final CurrencyService _currencyService = CurrencyService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();

  bool _isLoading = false;
  String? _error;

  bool get isLoading => _isLoading;
  String? get error => _error;

  // ============================================================
  // Helpers
  // ============================================================

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setError(Object error) {
    _error = error.toString();
    debugPrint('❌ PartyService: $error');
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  // ============================================================
  // 💰 رصيد الجهة الأساسي
  // ============================================================

  Future<double> getCustomerBalance(String partyId) async {
    try {
      return await _accountingService.getPartyBalance(
        partyId: partyId,
        partyType: 'customer',
      );
    } catch (e) {
      debugPrint('❌ getCustomerBalance: $e');
      return 0.0;
    }
  }

  Future<double> getSupplierBalance(String partyId) async {
    try {
      return await _accountingService.getPartyBalance(
        partyId: partyId,
        partyType: 'supplier',
      );
    } catch (e) {
      debugPrint('❌ getSupplierBalance: $e');
      return 0.0;
    }
  }

  // ============================================================
  // 💰 رصيد العميل مع العملة
  // ============================================================

  Future<Map<String, dynamic>> getCustomerBalanceWithCurrency(
    String partyId, {
    String? targetCurrencyCode,
  }) async {
    try {
      final party = await getPartyById(partyId);

      if (party == null) {
        return _emptyBalance();
      }

      final balance = await getCustomerBalance(partyId);

      return await _buildBalanceData(
        party: party,
        balance: balance,
        targetCurrencyCode: targetCurrencyCode,
      );
    } catch (e) {
      debugPrint(
        '❌ getCustomerBalanceWithCurrency: $e',
      );

      return {
        ..._emptyBalance(),
        'error': e.toString(),
      };
    }
  }

  // ============================================================
  // 💰 رصيد المورد مع العملة
  // ============================================================

  Future<Map<String, dynamic>> getSupplierBalanceWithCurrency(
    String partyId, {
    String? targetCurrencyCode,
  }) async {
    try {
      final party = await getPartyById(partyId);

      if (party == null) {
        return _emptyBalance();
      }

      final balance = await getSupplierBalance(partyId);

      return await _buildBalanceData(
        party: party,
        balance: balance,
        targetCurrencyCode: targetCurrencyCode,
      );
    } catch (e) {
      debugPrint(
        '❌ getSupplierBalanceWithCurrency: $e',
      );

      return {
        ..._emptyBalance(),
        'error': e.toString(),
      };
    }
  }

  // ============================================================
  // 💰 بناء بيانات الرصيد والعملات
  // ============================================================

  Future<Map<String, dynamic>> _buildBalanceData({
    required PartyModel party,
    required double balance,
    String? targetCurrencyCode,
  }) async {
    final baseCurrency = await _currencyService.getCompanyBaseCurrency(
      party.companyId,
    );

    final baseCurrencyCode = baseCurrency?.code ?? 'YER';

    final targetCurrency =
        targetCurrencyCode ?? party.preferredCurrencyCode ?? baseCurrencyCode;

    double convertedBalance = balance;

    if (targetCurrency != baseCurrencyCode) {
      final rate = await _exchangeRateService.getExchangeRateValue(
        fromCurrencyCode: baseCurrencyCode,
        toCurrencyCode: targetCurrency,
        companyId: party.companyId,
      );

      if (rate != null && rate > 0) {
        convertedBalance = balance * rate;
      }
    }

    final currency = await _currencyService.getCurrencyByCode(
      targetCurrency,
    );

    final formattedBalance = currency?.format(convertedBalance) ??
        '${convertedBalance.toStringAsFixed(2)} $targetCurrency';

    return {
      'balance': convertedBalance,
      'currencyCode': targetCurrency,
      'formattedBalance': formattedBalance,
      'baseBalance': balance,
      'baseCurrencyCode': baseCurrencyCode,
      'partyId': party.id,
      'partyName': party.displayName,
    };
  }

  Map<String, dynamic> _emptyBalance() {
    return {
      'balance': 0.0,
      'currencyCode': 'YER',
      'formattedBalance': '0.00 YER',
      'baseBalance': 0.0,
      'baseCurrencyCode': 'YER',
    };
  }

  // ============================================================
  // 💰 العملة المفضلة
  // ============================================================

  Future<String> getPartyPreferredCurrency(
    String partyId,
  ) async {
    try {
      final party = await getPartyById(partyId);

      return party?.preferredCurrencyCode ?? 'YER';
    } catch (e) {
      debugPrint(
        '❌ getPartyPreferredCurrency: $e',
      );

      return 'YER';
    }
  }

  Future<bool> updatePartyPreferredCurrency(
    String partyId,
    String currencyCode,
  ) async {
    try {
      await _supabase.from('parties').update({
        'preferred_currency_code': currencyCode,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', partyId);

      notifyListeners();
      return true;
    } catch (e) {
      _setError(e);
      return false;
    }
  }

  // ============================================================
  // 🔍 جلب العملاء مع الأرصدة
  // ============================================================

  Future<List<Map<String, dynamic>>> getCustomersWithBalance(
    String companyId, {
    String? targetCurrencyCode,
  }) async {
    try {
      final customers = await getCustomers(companyId);

      final result = <Map<String, dynamic>>[];

      for (final customer in customers) {
        if (customer.id == null) continue;

        final balanceData = await getCustomerBalanceWithCurrency(
          customer.id!,
          targetCurrencyCode: targetCurrencyCode,
        );

        result.add({
          'party': customer,
          'balance': balanceData['balance'],
          'currencyCode': balanceData['currencyCode'],
          'formattedBalance': balanceData['formattedBalance'],
          'balanceData': balanceData,
        });
      }

      return result;
    } catch (e) {
      debugPrint(
        '❌ getCustomersWithBalance: $e',
      );

      return [];
    }
  }

  // ============================================================
  // 🔍 جلب الموردين مع الأرصدة
  // ============================================================

  Future<List<Map<String, dynamic>>> getSuppliersWithBalance(
    String companyId, {
    String? targetCurrencyCode,
  }) async {
    try {
      final suppliers = await getSuppliers(companyId);

      final result = <Map<String, dynamic>>[];

      for (final supplier in suppliers) {
        if (supplier.id == null) continue;

        final balanceData = await getSupplierBalanceWithCurrency(
          supplier.id!,
          targetCurrencyCode: targetCurrencyCode,
        );

        result.add({
          'party': supplier,
          'balance': balanceData['balance'],
          'currencyCode': balanceData['currencyCode'],
          'formattedBalance': balanceData['formattedBalance'],
          'balanceData': balanceData,
        });
      }

      return result;
    } catch (e) {
      debugPrint(
        '❌ getSuppliersWithBalance: $e',
      );

      return [];
    }
  }

  // ============================================================
  // 🆕 إنشاء جهة
  // ============================================================

  Future<PartyModel?> createParty(
    PartyModel party,
  ) async {
    try {
      _setLoading(true);
      _error = null;

      final partyJson = Map<String, dynamic>.from(
        party.toJson(),
      );

      if (partyJson['first_name'] == null ||
          (partyJson['first_name'] as String?)?.trim().isEmpty == true) {
        partyJson['first_name'] = party.fullName.trim().isNotEmpty == true
            ? party.fullName.trim()
            : '_pdf_fragment_0109'.tr();
      }

      if (partyJson['last_name'] == null ||
          (partyJson['last_name'] as String?)?.trim().isEmpty == true) {
        partyJson['last_name'] = '-';
      }

      if (partyJson['full_name'] == null ||
          (partyJson['full_name'] as String?)?.trim().isEmpty == true) {
        partyJson['full_name'] = partyJson['first_name'];
      }

      final existing = await _supabase
          .from('parties')
          .select()
          .eq(
            'company_id',
            party.companyId,
          )
          .eq(
            'code',
            partyJson['code'],
          )
          .maybeSingle();

      if (existing != null) {
        debugPrint(
          '⚠️ الجهة موجودة مسبقًا: ${partyJson['code']}',
        );

        return PartyModel.fromJson(existing);
      }

      final response =
          await _supabase.from('parties').insert(partyJson).select().single();

      final createdParty = PartyModel.fromJson(response);

      debugPrint(
        'tr_local_ba61e8'.tr() + createdParty.fullName,
      );

      notifyListeners();

      return createdParty;
    } catch (e) {
      _setError(e);
      return null;
    } finally {
      _setLoading(false);
    }
  }

  // ============================================================
  // 🆕 إنشاء عميل كامل
  // ============================================================

  Future<PartyModel?> createFullCustomer({
    required PartyModel party,
    double openingBalance = 0,
    String? openingBalanceCurrency,
    double? openingBalanceExchangeRate,
  }) async {
    try {
      _error = null;

      final created = await createParty(party);

      if (created == null) {
        throw Exception(
          'tr_local_23bbad'.tr(),
        );
      }

      PartyModel updatedParty = created;

      if (updatedParty.customerAccountId == null) {
        final account = await createCustomerAccount(
          updatedParty,
        );

        if (account == null) {
          throw Exception(
            'tr_local_7cee58'.tr(),
          );
        }

        final refreshed = await getPartyById(
          updatedParty.id!,
        );

        if (refreshed != null) {
          updatedParty = refreshed;
        }
      }

      if (openingBalance != 0) {
        final success = await postCustomerOpeningBalance(
          updatedParty,
          openingBalance,
          currencyCode: openingBalanceCurrency,
          exchangeRate: openingBalanceExchangeRate,
        );

        if (!success) {
          debugPrint(
            'tr_local_1a33f8'.tr(),
          );
        }
      }

      return updatedParty;
    } catch (e) {
      _setError(e);
      return null;
    }
  }

  // ============================================================
  // 🆕 إنشاء مورد كامل
  // ============================================================

  Future<PartyModel?> createFullSupplier({
    required PartyModel party,
    double openingBalance = 0,
    String? openingBalanceCurrency,
    double? openingBalanceExchangeRate,
  }) async {
    try {
      _error = null;

      final created = await createParty(party);

      if (created == null) {
        throw Exception(
          'tr_local_fbb620'.tr(),
        );
      }

      PartyModel updatedParty = created;

      if (updatedParty.supplierAccountId == null) {
        final account = await createSupplierAccount(
          updatedParty,
        );

        if (account == null) {
          throw Exception(
            'tr_local_6586b0'.tr(),
          );
        }

        final refreshed = await getPartyById(
          updatedParty.id!,
        );

        if (refreshed != null) {
          updatedParty = refreshed;
        }
      }

      if (openingBalance != 0) {
        final success = await postSupplierOpeningBalance(
          updatedParty,
          openingBalance,
          currencyCode: openingBalanceCurrency,
          exchangeRate: openingBalanceExchangeRate,
        );

        if (!success) {
          debugPrint(
            'tr_local_79d3f7'.tr(),
          );
        }
      }

      return updatedParty;
    } catch (e) {
      _setError(e);
      return null;
    }
  }

  // ============================================================
  // 🆕 إنشاء حساب العميل (تم التعديل لربط الحساب التجميعي للمطابقة فقط)
  // ============================================================

  // ============================================================
  // 🆕 إنشاء حساب العميل — يُنشئ حسابًا فرعيًا تحت 1300
  // ============================================================
  Future<AccountModel?> createCustomerAccount(PartyModel party) async {
    try {
      // إذا كان له حساب موجود، أرجعه
      if (party.customerAccountId != null) {
        final existing = await _getAccountById(party.customerAccountId!);
        if (existing != null) return existing;
      }

      // ✅ أنشئ حسابًا فرعيًا تحت 1300
      final subAccount = await _accountingService.createNextSubAccount(
        companyId: party.companyId,
        parentCode: '1300',
        name: party.displayName,
        nameAr: party.displayName,
        type: 'asset',
      );

      if (subAccount == null) {
        throw Exception('tr_local_6272f4'.tr());
      }

      // اربط الجهة بالحساب الجديد
      await _linkCustomerAccount(party.id!, subAccount.id!);

      debugPrint(
        '✅ تم إنشاء حساب فرعي للعميل ${party.displayName}: ${subAccount.code}',
      );

      return subAccount;
    } catch (e) {
      debugPrint('❌ createCustomerAccount: $e');
      return null;
    }
  }
  // ============================================================
  // 🆕 إنشاء حساب المورد (تم التعديل لربط الحساب التجميعي للمطابقة فقط)
  // ============================================================

  // ============================================================
  // 🆕 إنشاء حساب المورد — يُنشئ حسابًا فرعيًا تحت 2100
  // ============================================================
  Future<AccountModel?> createSupplierAccount(PartyModel party) async {
    try {
      // إذا كان له حساب موجود، أرجعه
      if (party.supplierAccountId != null) {
        final existing = await _getAccountById(party.supplierAccountId!);
        if (existing != null) return existing;
      }

      // ✅ أنشئ حسابًا فرعيًا تحت 2100
      final subAccount = await _accountingService.createNextSubAccount(
        companyId: party.companyId,
        parentCode: '2100',
        name: party.displayName,
        nameAr: party.displayName,
        type: 'liability',
      );

      if (subAccount == null) {
        throw Exception('tr_local_355c4c'.tr());
      }

      // اربط الجهة بالحساب الجديد
      await _linkSupplierAccount(party.id!, subAccount.id!);

      debugPrint(
        '✅ تم إنشاء حساب فرعي للمورد ${party.displayName}: ${subAccount.code}',
      );

      return subAccount;
    } catch (e) {
      debugPrint('❌ createSupplierAccount: $e');
      return null;
    }
  }
  // ============================================================
  // 🔗 ربط حساب العميل بالجهة
  // ============================================================

  Future<void> _linkCustomerAccount(
    String partyId,
    String accountId,
  ) async {
    final linked = await _supabase.from('parties').update({
      'customer_account_id': accountId,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', partyId).select('id, customer_account_id').single();
    if (linked['customer_account_id'] != accountId) {
      throw StateError('Customer account link was not persisted.');
    }
  }

  // ============================================================
  // 🔗 ربط حساب المورد بالجهة
  // ============================================================

  Future<void> _linkSupplierAccount(
    String partyId,
    String accountId,
  ) async {
    final linked = await _supabase.from('parties').update({
      'supplier_account_id': accountId,
      'updated_at': DateTime.now().toIso8601String(),
    }).eq('id', partyId).select('id, supplier_account_id').single();
    if (linked['supplier_account_id'] != accountId) {
      throw StateError('Supplier account link was not persisted.');
    }
  }

  // ============================================================
  // 🔍 جلب حساب بالمعرف
  // ============================================================

  Future<AccountModel?> _getAccountById(
    String accountId,
  ) async {
    try {
      final response = await _supabase
          .from('accounts')
          .select()
          .eq(
            'id',
            accountId,
          )
          .maybeSingle();

      if (response == null) {
        return null;
      }

      return AccountModel.fromJson(
        response,
      );
    } catch (e) {
      debugPrint(
        '❌ _getAccountById: $e',
      );

      return null;
    }
  }

  // ============================================================
  // 💰 رصيد افتتاحي للعميل (تمت إضافة التوثيق في party_transactions)
  // ============================================================

  Future<bool> postCustomerOpeningBalance(
    PartyModel party,
    double amount, {
    String? currencyCode,
    double? exchangeRate,
  }) async {
    if (party.customerAccountId == null) {
      debugPrint(
        'tr_local_f3f383'.tr(),
      );
      return false;
    }

    try {
      final openingSuspenseAccount =
          await _accountingService.getOpeningBalanceAccount(
        party.companyId,
      );

      if (openingSuspenseAccount == null) {
        debugPrint(
          'tr_local_6c0421'.tr(),
        );
        return false;
      }

      final baseCurrency = await _currencyService.getCompanyBaseCurrency(
        party.companyId,
      );

      final baseCurrencyCode = baseCurrency?.code ?? 'YER';
      final entryCurrency = currencyCode ?? baseCurrencyCode;
      final effectiveRate = exchangeRate ?? 1.0;

      final details = <JournalDetailModel>[
        JournalDetailModel(
          entryId: '',
          accountId: party.customerAccountId!,
          partyId: party.id, // تم تفعيل بُعد الجهة التحليلي
          debit: amount > 0 ? amount : 0,
          credit: amount < 0 ? amount.abs() : 0,
          description: 'رصيد افتتاحي للعميل ${party.fullName}',
          currencyCode: entryCurrency,
          exchangeRate: effectiveRate,
          originalAmount: amount,
          originalCurrencyCode: currencyCode,
        ),
        JournalDetailModel(
          entryId: '',
          accountId: openingSuspenseAccount.id!,
          debit: amount < 0 ? amount.abs() : 0,
          credit: amount > 0 ? amount : 0,
          description: 'طرف عكسي - رصيد افتتاحي للعميل ${party.fullName}',
          currencyCode: entryCurrency,
          exchangeRate: effectiveRate,
          originalAmount: amount,
          originalCurrencyCode: currencyCode,
        ),
      ];

      // 1. ترحيل القيد المحاسبي
      await _accountingService.postJournalEntry(
        companyId: party.companyId,
        date: DateTime.now(),
        description: 'tr_local_47ca57'.tr(),
        reference: 'OPENING-CUST-${party.code}',
        createdBy: null,
        details: details,
        currency: entryCurrency,
        exchangeRate: effectiveRate,
      );

      // ✅ 2. رمي الرصيد في الدفتر المساعد للعميل (أهم خطوة)
      await _supabase.from('party_transactions').insert({
        'party_id': party.id,
        'reference_id': party.id, // نستخدم ID العميل كمرجع لغياب مستند
        'reference_type': 'opening_balance',
        'reference_number': 'OB-CUST-${party.code}',
        'amount': amount.abs(),
        'type': amount > 0 ? 'debit' : 'credit', // مدين يعني العميل مدين لنا
        'transaction_date': DateTime.now().toIso8601String().split('T').first,
        'description': 'رصيد افتتاحي للعميل ${party.fullName}',
        'is_posted': true,
        'posted_at': DateTime.now().toIso8601String(),
        'posted_by': _supabase.auth.currentUser?.id,
        'company_id': party.companyId,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });

      debugPrint(
        '${'tr_local_371b8b'.tr()} $amount $entryCurrency',
      );

      return true;
    } catch (e) {
      debugPrint(
        '❌ postCustomerOpeningBalance: $e',
      );

      return false;
    }
  }

  // ============================================================
  // 💰 رصيد افتتاحي للمورد (تمت إضافة التوثيق في party_transactions)
  // ============================================================

  Future<bool> postSupplierOpeningBalance(
    PartyModel party,
    double amount, {
    String? currencyCode,
    double? exchangeRate,
  }) async {
    if (party.supplierAccountId == null) {
      debugPrint(
        'tr_local_6fd2b6'.tr(),
      );
      return false;
    }

    try {
      final openingSuspenseAccount =
          await _accountingService.getOpeningBalanceAccount(
        party.companyId,
      );

      if (openingSuspenseAccount == null) {
        debugPrint(
          'tr_local_6c0421'.tr(),
        );
        return false;
      }

      final baseCurrency = await _currencyService.getCompanyBaseCurrency(
        party.companyId,
      );

      final baseCurrencyCode = baseCurrency?.code ?? 'YER';
      final entryCurrency = currencyCode ?? baseCurrencyCode;
      final effectiveRate = exchangeRate ?? 1.0;

      final details = <JournalDetailModel>[
        JournalDetailModel(
          entryId: '',
          accountId: party.supplierAccountId!,
          partyId: party.id, // تم تفعيل بُعد الجهة التحليلي
          debit: amount < 0 ? amount.abs() : 0,
          credit: amount > 0 ? amount : 0,
          description: 'رصيد افتتاحي للمورد ${party.fullName}',
          currencyCode: entryCurrency,
          exchangeRate: effectiveRate,
          originalAmount: amount,
          originalCurrencyCode: currencyCode,
        ),
        JournalDetailModel(
          entryId: '',
          accountId: openingSuspenseAccount.id!,
          debit: amount > 0 ? amount : 0,
          credit: amount < 0 ? amount.abs() : 0,
          description: 'طرف عكسي - رصيد افتتاحي للمورد ${party.fullName}',
          currencyCode: entryCurrency,
          exchangeRate: effectiveRate,
          originalAmount: amount,
          originalCurrencyCode: currencyCode,
        ),
      ];

      // 1. ترحيل القيد المحاسبي
      await _accountingService.postJournalEntry(
        companyId: party.companyId,
        date: DateTime.now(),
        description: 'tr_local_673903'.tr(),
        reference: 'OPENING-SUPP-${party.code}',
        createdBy: null,
        details: details,
        currency: entryCurrency,
        exchangeRate: effectiveRate,
      );

      // ✅ 2. رمي الرصيد في الدفتر المساعد للمورد (أهم خطوة)
      await _supabase.from('party_transactions').insert({
        'party_id': party.id,
        'reference_id': party.id,
        'reference_type': 'opening_balance',
        'reference_number': 'OB-SUPP-${party.code}',
        'amount': amount.abs(),
        'type': amount > 0 ? 'credit' : 'debit', // دائن يعني المورد دائن لنا
        'transaction_date': DateTime.now().toIso8601String().split('T').first,
        'description': 'رصيد افتتاحي للمورد ${party.fullName}',
        'is_posted': true,
        'posted_at': DateTime.now().toIso8601String(),
        'posted_by': _supabase.auth.currentUser?.id,
        'company_id': party.companyId,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });

      debugPrint(
        '${'tr_local_d8551b'.tr()} $amount $entryCurrency',
      );

      return true;
    } catch (e) {
      debugPrint(
        '❌ postSupplierOpeningBalance: $e',
      );

      return false;
    }
  }

  // ============================================================
  // 🔍 جلب الجهات للبيع
  // ============================================================

  Future<List<PartyModel>> getPartiesForSales(
    String companyId,
  ) async {
    final cache = OfflineCacheRepository();
    try {
      final response = await _supabase
          .from('parties')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('full_name');
      final rows = List<Map<String, dynamic>>.from(response);
      await cache.replaceScope(
        companyId: companyId,
        entityType: 'sales_parties',
        records: rows.map((row) => OfflineCacheRecord(
          companyId: companyId,
          entityType: 'sales_parties',
          entityId: row['id'].toString(),
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        )),
      );
      return rows.map(PartyModel.fromJson).where((party) => party.canSellTo).toList();
    } catch (e) {
      debugPrint('❌ getPartiesForSales: $e');
      final cached = await cache.getAll(companyId: companyId, entityType: 'sales_parties');
      return cached.map((record) => PartyModel.fromJson(record.payload))
          .where((party) => party.canSellTo).toList();
    }
  }

  // ============================================================
  // 🔍 جلب الجهات للشراء
  // ============================================================

  Future<List<PartyModel>> getPartiesForPurchases(
    String companyId,
  ) async {
    final cache = OfflineCacheRepository();
    try {
      final response = await _supabase
          .from('parties')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('full_name');
      final rows = List<Map<String, dynamic>>.from(response);
      await cache.replaceScope(
        companyId: companyId,
        entityType: 'purchase_parties',
        records: rows.map((row) => OfflineCacheRecord(
          companyId: companyId,
          entityType: 'purchase_parties',
          entityId: row['id'].toString(),
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        )),
      );
      return rows.map(PartyModel.fromJson)
          .where((party) => party.canBuyFrom).toList();
    } catch (e) {
      debugPrint('❌ getPartiesForPurchases; using local snapshot: $e');
      final cached = await cache.getAll(
        companyId: companyId,
        entityType: 'purchase_parties',
      );
      return cached.map((record) => PartyModel.fromJson(record.payload))
          .where((party) => party.canBuyFrom).toList();
    }
  }

  // ============================================================
  // 🔍 العملاء فقط
  // ============================================================

  Future<List<PartyModel>> getCustomers(
    String companyId,
  ) async {
    try {
      final response = await _supabase
          .from('parties')
          .select()
          .eq(
            'company_id',
            companyId,
          )
          .eq(
            'is_active',
            true,
          )
          .order(
            'full_name',
          );

      final parties = (response as List)
          .map(
            (json) => PartyModel.fromJson(
              json as Map<String, dynamic>,
            ),
          )
          .toList();

      return parties
          .where(
            (party) => party.isCustomer,
          )
          .toList();
    } catch (e) {
      debugPrint(
        '❌ getCustomers: $e',
      );

      return [];
    }
  }

  // ============================================================
  // 🔍 الموردون فقط
  // ============================================================

  Future<List<PartyModel>> getSuppliers(
    String companyId,
  ) async {
    try {
      final response = await _supabase
          .from('parties')
          .select()
          .eq(
            'company_id',
            companyId,
          )
          .eq(
            'is_active',
            true,
          )
          .order(
            'full_name',
          );

      final parties = (response as List)
          .map(
            (json) => PartyModel.fromJson(
              json as Map<String, dynamic>,
            ),
          )
          .toList();

      return parties
          .where(
            (party) => party.isSupplier,
          )
          .toList();
    } catch (e) {
      debugPrint(
        '❌ getSuppliers: $e',
      );

      return [];
    }
  }

  // ============================================================
  // 🔍 الموظفون فقط
  // ============================================================

  Future<List<PartyModel>> getEmployees(
    String companyId,
  ) async {
    try {
      final response = await _supabase
          .from('parties')
          .select()
          .eq(
            'company_id',
            companyId,
          )
          .eq(
            'is_active',
            true,
          )
          .order(
            'full_name',
          );

      final parties = (response as List)
          .map(
            (json) => PartyModel.fromJson(
              json as Map<String, dynamic>,
            ),
          )
          .toList();

      return parties
          .where(
            (party) => party.isEmployee,
          )
          .toList();
    } catch (e) {
      debugPrint(
        '❌ getEmployees: $e',
      );

      return [];
    }
  }

  // ============================================================
  // 🔍 جلب جهة بالمعرف
  // ============================================================

  Future<PartyModel?> getPartyById(
    String id,
  ) async {
    try {
      final response = await _supabase
          .from('parties')
          .select()
          .eq(
            'id',
            id,
          )
          .eq(
            'is_active',
            true,
          )
          .maybeSingle();

      if (response == null) {
        return null;
      }

      return PartyModel.fromJson(
        response,
      );
    } catch (e) {
      debugPrint(
        '❌ getPartyById: $e',
      );

      return null;
    }
  }

  // ============================================================
  // 🔍 البحث عن الجهات
  // ============================================================

  Future<List<PartyModel>> searchParties(
    String companyId,
    String query, {
    String? role,
    String? preferredCurrency,
  }) async {
    try {
      dynamic queryBuilder = _supabase
          .from('parties')
          .select()
          .eq(
            'company_id',
            companyId,
          )
          .eq(
            'is_active',
            true,
          )
          .or(
            'full_name.ilike.%$query%,'
            'code.ilike.%$query%,'
            'company_name.ilike.%$query%,'
            'phone.ilike.%$query%',
          );

      if (preferredCurrency != null) {
        queryBuilder = queryBuilder.eq(
          'preferred_currency_code',
          preferredCurrency,
        );
      }

      final response = await queryBuilder.limit(20);

      var parties = (response as List)
          .map(
            (json) => PartyModel.fromJson(
              json as Map<String, dynamic>,
            ),
          )
          .toList();

      if (role != null) {
        switch (role) {
          case 'customer':
            parties = parties
                .where(
                  (p) => p.isCustomer,
                )
                .toList();
            break;

          case 'supplier':
            parties = parties
                .where(
                  (p) => p.isSupplier,
                )
                .toList();
            break;

          case 'employee':
            parties = parties
                .where(
                  (p) => p.isEmployee,
                )
                .toList();
            break;
        }
      }

      return parties;
    } catch (e) {
      debugPrint(
        '❌ searchParties: $e',
      );

      return [];
    }
  }

  // ============================================================
  // 📊 إحصائيات الجهات
  // ============================================================

  Future<Map<String, dynamic>> getPartyStats(
    String companyId,
  ) async {
    try {
      final response = await _supabase
          .from('parties')
          .select()
          .eq(
            'company_id',
            companyId,
          )
          .eq(
            'is_active',
            true,
          );

      final parties = (response as List)
          .map(
            (json) => PartyModel.fromJson(
              json as Map<String, dynamic>,
            ),
          )
          .toList();

      return {
        'total': parties.length,
        'customers': parties
            .where(
              (p) => p.isCustomer,
            )
            .length,
        'suppliers': parties
            .where(
              (p) => p.isSupplier,
            )
            .length,
        'employees': parties
            .where(
              (p) => p.isEmployee,
            )
            .length,
        'multi_role': parties
            .where(
              (p) => p.isMultiRole,
            )
            .length,
        'has_preferred_currency': parties
            .where(
              (p) => p.hasPreferredCurrency,
            )
            .length,
        'preferred_currencies': parties
            .where(
              (p) => p.hasPreferredCurrency,
            )
            .map(
              (p) => p.preferredCurrencyCode,
            )
            .toSet()
            .toList(),
      };
    } catch (e) {
      debugPrint(
        '❌ getPartyStats: $e',
      );

      return {
        'total': 0,
        'customers': 0,
        'suppliers': 0,
        'employees': 0,
        'multi_role': 0,
        'has_preferred_currency': 0,
        'preferred_currencies': [],
      };
    }
  }

  // ============================================================
  // 📊 إحصائيات العملاء والموردين مع العملات
  // ============================================================

  Future<Map<String, dynamic>> getCustomerSupplierStatsWithCurrency(
    String companyId, {
    String? targetCurrencyCode,
  }) async {
    try {
      final customers = await getCustomers(
        companyId,
      );

      final suppliers = await getSuppliers(
        companyId,
      );

      double totalCustomerBalance = 0;
      double totalSupplierBalance = 0;

      String? usedCurrency = targetCurrencyCode;

      for (final customer in customers) {
        if (customer.id == null) continue;

        final data = await getCustomerBalanceWithCurrency(
          customer.id!,
          targetCurrencyCode: targetCurrencyCode,
        );

        totalCustomerBalance += (data['balance'] as num?)?.toDouble() ?? 0.0;

        usedCurrency ??= data['currencyCode'] as String?;
      }

      for (final supplier in suppliers) {
        if (supplier.id == null) continue;

        final data = await getSupplierBalanceWithCurrency(
          supplier.id!,
          targetCurrencyCode: targetCurrencyCode,
        );

        totalSupplierBalance += (data['balance'] as num?)?.toDouble() ?? 0.0;

        usedCurrency ??= data['currencyCode'] as String?;
      }

      final currency = await _currencyService.getCurrencyByCode(
        usedCurrency ?? 'YER',
      );

      final finalCurrency = usedCurrency ?? 'YER';

      final formattedCustomerBalance = currency?.format(
            totalCustomerBalance,
          ) ??
          '${totalCustomerBalance.toStringAsFixed(2)} '
              '$finalCurrency';

      final formattedSupplierBalance = currency?.format(
            totalSupplierBalance,
          ) ??
          '${totalSupplierBalance.toStringAsFixed(2)} '
              '$finalCurrency';

      final netPosition = totalCustomerBalance - totalSupplierBalance;

      final formattedNetPosition = currency?.format(
            netPosition,
          ) ??
          '${netPosition.toStringAsFixed(2)} '
              '$finalCurrency';

      return {
        'total_customers': customers.length,
        'total_suppliers': suppliers.length,
        'total_customer_balance': totalCustomerBalance,
        'total_supplier_balance': totalSupplierBalance,
        'net_position': netPosition,
        'currencyCode': finalCurrency,
        'formatted_customer_balance': formattedCustomerBalance,
        'formatted_supplier_balance': formattedSupplierBalance,
        'formatted_net_position': formattedNetPosition,
      };
    } catch (e) {
      debugPrint(
        '❌ getCustomerSupplierStatsWithCurrency: $e',
      );

      return {
        'total_customers': 0,
        'total_suppliers': 0,
        'total_customer_balance': 0.0,
        'total_supplier_balance': 0.0,
        'net_position': 0.0,
        'currencyCode': 'YER',
        'formatted_customer_balance': '0.00 YER',
        'formatted_supplier_balance': '0.00 YER',
        'formatted_net_position': '0.00 YER',
        'error': e.toString(),
      };
    }
  }

  // ============================================================
  // ✏️ تحديث جهة
  // ============================================================

  Future<PartyModel?> updateParty(
    String id,
    Map<String, dynamic> data,
  ) async {
    try {
      final updateData = Map<String, dynamic>.from(data);

      updateData['updated_at'] = DateTime.now().toIso8601String();

      final response = await _supabase
          .from('parties')
          .update(updateData)
          .eq(
            'id',
            id,
          )
          .select()
          .maybeSingle();

      if (response == null) {
        throw Exception(
          'tr_local_319aee'.tr(),
        );
      }

      notifyListeners();

      return PartyModel.fromJson(
        response,
      );
    } catch (e) {
      _setError(e);
      return null;
    }
  }

  // ============================================================
  // 🗑️ حذف منطقي
  // ============================================================

  Future<bool> deleteParty(
    String id,
  ) async {
    try {
      await _supabase.from('parties').update({
        'is_active': false,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq(
        'id',
        id,
      );

      notifyListeners();

      return true;
    } catch (e) {
      _setError(e);
      return false;
    }
  }

  // ============================================================
  // 🔄 التأكد من حسابات الجهة
  // ============================================================

  Future<PartyModel?> ensurePartyAccounts(
    PartyModel party,
  ) async {
    try {
      PartyModel current = party;

      if (current.isCustomer && current.customerAccountId == null) {
        await createCustomerAccount(
          current,
        );
      }

      if (current.isSupplier && current.supplierAccountId == null) {
        await createSupplierAccount(
          current,
        );
      }

      final refreshed = await getPartyById(
        current.id!,
      );

      return refreshed ?? current;
    } catch (e) {
      debugPrint(
        '❌ ensurePartyAccounts: $e',
      );

      return null;
    }
  }

  // ============================================================
  // Dispose
  // ============================================================

  @override
  void dispose() {
    _accountingService.dispose();
    super.dispose();
  }
}
