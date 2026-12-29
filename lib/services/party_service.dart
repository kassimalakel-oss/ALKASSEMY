// lib/services/party_service.dart

import 'package:flutter/foundation.dart';
import '../data/offline/offline_cache_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/party_model.dart';
import '../models/account_model.dart';
import 'accounting_service.dart';
import 'currency_service.dart';
import 'exchange_rate_service.dart';
import 'period_service.dart';

import 'package:easy_localization/easy_localization.dart';
class PartyService extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;

  final AccountingService _accountingService = AccountingService();
  final CurrencyService _currencyService = CurrencyService();
  final ExchangeRateService _exchangeRateService = ExchangeRateService();
  final PeriodService _periodService = PeriodService();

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

      // Match an existing identity only by a stable legal identifier.
      // Generated party codes, names, phone numbers and emails are not
      // identity keys and must never merge two unrelated contacts.
      Map<String, dynamic>? existingByNationalId;
      Map<String, dynamic>? existingByTaxNumber;
      if ((party.nationalId ?? '').trim().isNotEmpty) {
        existingByNationalId = await _supabase
            .from('parties').select()
            .eq('company_id', party.companyId)
            .eq('national_id', party.nationalId!.trim())
            .maybeSingle();
      }
      if ((party.taxNumber ?? '').trim().isNotEmpty) {
        existingByTaxNumber = await _supabase
            .from('parties').select()
            .eq('company_id', party.companyId)
            .eq('tax_number', party.taxNumber!.trim())
            .maybeSingle();
      }
      if (existingByNationalId != null &&
          existingByTaxNumber != null &&
          existingByNationalId['id'] != existingByTaxNumber['id']) {
        throw StateError('رقم الهوية والرقم الضريبي يشيران إلى جهتين مختلفتين؛ راجع البيانات قبل الحفظ.');
      }
      final existing = existingByNationalId ?? existingByTaxNumber;

      if (existing != null) {
        debugPrint(
          '⚠️ الجهة موجودة مسبقًا: ${partyJson['code']}',
        );

        final existingParty = PartyModel.fromJson(existing);
        if (!existingParty.isActive) {
          throw StateError('الجهة موجودة لكنها غير نشطة؛ لا يمكن إضافة دور جديد إليها.');
        }

        // Adding a role from the Customers or Suppliers screen must enrich
        // the same contact, never create a duplicate or replace its old roles.
        final mergedRoles = <String>{
          ...existingParty.roles.map((role) => role.trim().toLowerCase()),
          ...party.roles.map((role) => role.trim().toLowerCase()),
        }.where((role) => role.isNotEmpty).toList()
          ..sort();

        PartyModel mergedParty = existingParty;
        if (mergedRoles.toSet().difference(existingParty.roles.toSet()).isNotEmpty) {
          final updatedRow = await _supabase.from('parties').update({
            'roles': mergedRoles,
            'party_type': mergedRoles.length > 1 ? 'all' : mergedRoles.first,
            'updated_at': DateTime.now().toIso8601String(),
          }).eq('id', existingParty.id!).select().single();
          mergedParty = PartyModel.fromJson(updatedRow);
        }

        final ensuredExisting = await ensurePartyAccounts(mergedParty);
        if (ensuredExisting == null) {
          throw StateError('تعذر استكمال حسابات الذمم للجهة الموجودة.');
        }
        return ensuredExisting;
      }

      final codeCollision = await _supabase
          .from('parties').select('id')
          .eq('company_id', party.companyId)
          .eq('code', partyJson['code'])
          .maybeSingle();
      if (codeCollision != null) {
        partyJson['code'] = 'PRT-${DateTime.now().microsecondsSinceEpoch}';
      }

      final response =
          await _supabase.from('parties').insert(partyJson).select().single();

      final createdParty = PartyModel.fromJson(response);
      final ensuredParty = await ensurePartyAccounts(createdParty);
      if (ensuredParty == null) {
        throw StateError('تعذر ربط حسابات الذمم المطلوبة بالجهة الجديدة.');
      }

      debugPrint(
        'tr_local_ba61e8'.tr() + ensuredParty.fullName,
      );

      notifyListeners();

      return ensuredParty;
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
  /// Odoo-style partner accounting: use the company's shared receivable
  /// control account by default. A pre-existing explicit account remains an
  /// allowed partner-level override for backward compatibility.
  Future<AccountModel?> createCustomerAccount(PartyModel party) async {
    try {
      if (party.id == null || !party.isCustomer) {
        throw StateError('A persisted customer party is required.');
      }

      AccountModel? account;
      if (party.customerAccountId != null) {
        account = await _accountingService.getAccountById(
          party.customerAccountId!,
        );
      }

      account ??= await _accountingService.ensureAccountExists(
        code: '1300',
        name: 'Accounts Receivable',
        nameAr: 'العملاء',
        type: 'asset',
        companyId: party.companyId,
      );
      if (account == null || account.id == null || account.code != '1300' &&
          party.customerAccountId == null) {
        throw StateError('Company receivable control account 1300 is not configured.');
      }

      if (party.customerAccountId != account.id) {
        await _linkCustomerAccount(party.id!, account.id!);
      }
      return account;
    } catch (e) {
      debugPrint('❌ ensure customer receivable account: $e');
      return null;
    }
  }

  /// Odoo-style partner accounting: use the company's shared payable
  /// control account by default. A pre-existing explicit account remains an
  /// allowed partner-level override for backward compatibility.
  Future<AccountModel?> createSupplierAccount(PartyModel party) async {
    try {
      if (party.id == null || !party.isSupplier) {
        throw StateError('A persisted supplier party is required.');
      }

      AccountModel? account;
      if (party.supplierAccountId != null) {
        account = await _accountingService.getAccountById(
          party.supplierAccountId!,
        );
      }

      account ??= await _accountingService.ensureAccountExists(
        code: '2100',
        name: 'Accounts Payable',
        nameAr: 'الموردين',
        type: 'liability',
        companyId: party.companyId,
      );
      if (account == null || account.id == null || account.code != '2100' &&
          party.supplierAccountId == null) {
        throw StateError('Company payable control account 2100 is not configured.');
      }

      if (party.supplierAccountId != account.id) {
        await _linkSupplierAccount(party.id!, account.id!);
      }
      return account;
    } catch (e) {
      debugPrint('❌ ensure supplier payable account: $e');
      return null;
    }
  }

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

  // ============================================================
  // 💰 رصيد افتتاحي للعميل (تمت إضافة التوثيق في party_transactions)
  // ============================================================

  Future<bool> postCustomerOpeningBalance(
    PartyModel party,
    double amount, {
    String? currencyCode,
    double? exchangeRate,
  }) async {
    return _postPartyOpeningBalance(
      party,
      amount,
      partyType: 'customer',
      currencyCode: currencyCode,
      exchangeRate: exchangeRate,
    );
  }

  Future<bool> postSupplierOpeningBalance(
    PartyModel party,
    double amount, {
    String? currencyCode,
    double? exchangeRate,
  }) async {
    return _postPartyOpeningBalance(
      party,
      amount,
      partyType: 'supplier',
      currencyCode: currencyCode,
      exchangeRate: exchangeRate,
    );
  }

  /// Posts the journal and its party-ledger projection in one PostgreSQL
  /// transaction. The stable key makes retries return the original result
  /// instead of creating a second opening balance.
  Future<bool> _postPartyOpeningBalance(
    PartyModel party,
    double amount, {
    required String partyType,
    String? currencyCode,
    double? exchangeRate,
  }) async {
    final partyId = party.id;
    if (partyId == null || partyId.isEmpty || !amount.isFinite || amount == 0) {
      return false;
    }

    final partyAccountId = partyType == 'customer'
        ? party.customerAccountId
        : party.supplierAccountId;
    if (partyAccountId == null || partyAccountId.isEmpty) {
      debugPrint('Missing $partyType account for party $partyId');
      return false;
    }

    try {
      final openingAccount =
          await _accountingService.getOpeningBalanceAccount(party.companyId);
      if (openingAccount?.id == null) {
        debugPrint('Opening balance suspense account is not configured.');
        return false;
      }

      final baseCurrency = await _currencyService.getCompanyBaseCurrency(
        party.companyId,
      );
      final entryCurrency = (currencyCode ?? baseCurrency?.code ?? 'YER')
          .trim()
          .toUpperCase();
      final effectiveRate = exchangeRate ?? 1.0;
      if (!effectiveRate.isFinite || effectiveRate <= 0) {
        debugPrint('Invalid opening balance exchange rate: $effectiveRate');
        return false;
      }

      final transactionDate = DateTime.now();
      final period = await _periodService.getOrCreatePeriod(
        companyId: party.companyId,
        date: transactionDate,
        autoCreate: true,
        autoOpenClosed: false,
      );
      if (period?.id == null) {
        debugPrint('Could not resolve an open fiscal period for opening balance.');
        return false;
      }

      final description = partyType == 'customer'
          ? 'رصيد افتتاحي للعميل ${party.fullName}'
          : 'رصيد افتتاحي للمورد ${party.fullName}';
      final result = await _supabase.rpc(
        'post_party_opening_balance_v1',
        params: {
          'p_company_id': party.companyId,
          'p_party_id': partyId,
          'p_party_type': partyType,
          'p_period_id': period!.id,
          'p_amount': amount,
          'p_opening_account_id': openingAccount!.id,
          'p_currency_code': entryCurrency,
          'p_exchange_rate': effectiveRate,
          'p_transaction_date':
              transactionDate.toIso8601String().split('T').first,
          'p_description': description,
          'p_idempotency_key':
              'party-opening:${party.companyId}:$partyId:$partyType',
        },
      );

      final response = Map<String, dynamic>.from(result as Map);
      final success = response['success'] == true;
      if (!success) {
        debugPrint('Opening balance RPC returned an unsuccessful result: $response');
      } else {
        debugPrint(
          'Posted $partyType opening balance for $partyId '
          '(duplicate=${response['duplicate'] == true}).',
        );
      }
      return success;
    } catch (e) {
      debugPrint('❌ _postPartyOpeningBalance ($partyType): $e');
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
    final cache = OfflineCacheRepository();
    const entityType = 'parties_customers';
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
        entityType: entityType,
        records: rows.map((row) => OfflineCacheRecord(
          companyId: companyId,
          entityType: entityType,
          entityId: row['id'].toString(),
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        )),
      );
      return rows.map(PartyModel.fromJson)
          .where((party) => party.isCustomer).toList();
    } catch (e) {
      debugPrint('getCustomers: using offline snapshot: $e');
      final cached = await cache.getAll(
        companyId: companyId,
        entityType: entityType,
      );
      return cached.map((record) => PartyModel.fromJson(record.payload))
          .where((party) => party.isCustomer).toList();
    }
  }

  // 🔍 الموردون فقط
  // ============================================================

  Future<List<PartyModel>> getSuppliers(
    String companyId,
  ) async {
    final cache = OfflineCacheRepository();
    const entityType = 'parties_suppliers';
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
        entityType: entityType,
        records: rows.map((row) => OfflineCacheRecord(
          companyId: companyId,
          entityType: entityType,
          entityId: row['id'].toString(),
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        )),
      );
      return rows.map(PartyModel.fromJson)
          .where((party) => party.isSupplier).toList();
    } catch (e) {
      debugPrint('getSuppliers: using offline snapshot: $e');
      final cached = await cache.getAll(
        companyId: companyId,
        entityType: entityType,
      );
      return cached.map((record) => PartyModel.fromJson(record.payload))
          .where((party) => party.isSupplier).toList();
    }
  }

  // 🔍 الموظفون فقط
  // ============================================================

  Future<List<PartyModel>> getEmployees(
    String companyId,
  ) async {
    final cache = OfflineCacheRepository();
    const entityType = 'parties_employees';
    try {
      final response = await _supabase
          .from('parties')
          .select()
          .eq('company_id', companyId)
          .eq('is_active', true)
          .order('full_name');
      final rows = List<Map<String, dynamic>>.from(response);
      final employeeRows = await _supabase
          .from('employees')
          .select('party_id')
          .eq('company_id', companyId)
          .eq('is_active', true);
      final activeEmployeePartyIds = employeeRows
          .map((row) => row['party_id'] as String?)
          .whereType<String>()
          .toSet();
      final activeEmployeeParties = rows
          .map(PartyModel.fromJson)
          .where((party) =>
              party.isEmployee &&
              party.id != null &&
              activeEmployeePartyIds.contains(party.id))
          .toList();

      await cache.replaceScope(
        companyId: companyId,
        entityType: entityType,
        records: activeEmployeeParties.map((party) => OfflineCacheRecord(
          companyId: companyId,
          entityType: entityType,
          entityId: party.id!,
          payload: party.toJson(),
          fetchedAt: DateTime.now().toUtc(),
        )),
      );
      return activeEmployeeParties;
    } catch (e) {
      debugPrint('getEmployees: using offline snapshot: $e');
      final cached = await cache.getAll(
        companyId: companyId,
        entityType: entityType,
      );
      return cached.map((record) => PartyModel.fromJson(record.payload))
          .where((party) => party.isEmployee).toList();
    }
  }

  Future<List<PartyModel>> getAllParties(String companyId) async {
    final cache = OfflineCacheRepository();
    const entityType = 'parties_all';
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
        entityType: entityType,
        records: rows.map((row) => OfflineCacheRecord(
          companyId: companyId,
          entityType: entityType,
          entityId: row['id'].toString(),
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        )),
      );
      return rows.map(PartyModel.fromJson).toList();
    } catch (e) {
      debugPrint('getAllParties: using offline snapshot: $e');
      final cached = await cache.getAll(
        companyId: companyId,
        entityType: entityType,
      );
      return cached.map((record) => PartyModel.fromJson(record.payload)).toList();
    }
  }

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

  Future<bool> _hasPartyRoleHistory(PartyModel party, String role) async {
    final partyId = party.id!;
    final journal = await _supabase.from('journal_details').select('id')
        .eq('party_id', partyId).eq('party_type', role).limit(1).maybeSingle();
    if (journal != null) return true;
    Future<bool> exists(String table, String column, String value) async {
      final row = await _supabase.from(table).select('id').eq(column, value).limit(1).maybeSingle();
      return row != null;
    }
    if (await exists('party_transactions', 'party_id', partyId) ||
        await exists('payments', 'party_id', partyId)) {
      return true;
    }
    if (role == 'customer') {
      if (await exists('sales_invoices', 'party_id', partyId) ||
          await exists('sales_returns', 'party_id', partyId) ||
          await exists('receipt_vouchers', 'party_id', partyId)) {
        return true;
      }
      if (party.customerId != null && party.customerId!.isNotEmpty &&
          await exists('pos_transactions', 'customer_id', party.customerId!)) {
        return true;
      }
    } else if (role == 'supplier') {
      if (await exists('purchases', 'party_id', partyId) ||
          await exists('purchase_returns', 'party_id', partyId) ||
          await exists('payment_vouchers', 'party_id', partyId)) {
        return true;
      }
    } else if (role == 'employee') {
      if (await exists('employees', 'party_id', partyId)) return true;
    }
    return false;
  }

  Future<PartyModel?> updateParty(
    String id,
    Map<String, dynamic> data,
  ) async {
    try {
      final updateData = Map<String, dynamic>.from(data);

      if (updateData['roles'] is List) {
        final existingRow = await _supabase.from('parties').select().eq('id', id).maybeSingle();
        if (existingRow == null) throw StateError('الجهة غير موجودة.');
        final existingParty = PartyModel.fromJson(Map<String, dynamic>.from(existingRow));
        final newRoles = (updateData['roles'] as List)
            .map((value) => value.toString().trim().toLowerCase())
            .where((value) => value.isNotEmpty).toSet();
        final removedRoles = existingParty.roles
            .map((value) => value.trim().toLowerCase())
            .where((value) => value.isNotEmpty && !newRoles.contains(value)).toSet();
        for (final role in removedRoles) {
          if (await _hasPartyRoleHistory(existingParty, role)) {
            throw StateError('لا يمكن إزالة دور $role لوجود معاملات أو قيود تاريخية مرتبطة به. احتفظ بالدور التاريخي وأضف الدور الجديد عند الحاجة.');
          }
        }
      }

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

      PartyModel updatedParty = PartyModel.fromJson(response);

      // When a customer/supplier role is added to an existing contact,
      // provision any missing shared control-account link as well.
      if (updateData['roles'] is List) {
        final ensured = await ensurePartyAccounts(updatedParty);
        if (ensured == null) {
          throw StateError('تعذر ربط حسابات الذمم المطلوبة بالجهة.');
        }
        updatedParty = ensured;
      }

      notifyListeners();
      return updatedParty;
    } catch (e) {
      _setError(e);
      return null;
    }
  }

  // ============================================================
  // 🗑️ حذف منطقي
  // ============================================================

  /// Removes a role only when no historical documents or journal lines depend on it.
  Future<bool> removePartyRole(String id, String role) async {
    final normalizedRole = role.trim().toLowerCase();
    if (!{'customer', 'supplier', 'employee'}.contains(normalizedRole)) return false;
    try {
      final row = await _supabase.from('parties').select().eq('id', id).maybeSingle();
      if (row == null) return false;
      final party = PartyModel.fromJson(Map<String, dynamic>.from(row));
      if (!party.roles.any((value) => value.trim().toLowerCase() == normalizedRole)) return true;
      if (await _hasPartyRoleHistory(party, normalizedRole)) {
        _setError(StateError('لا يمكن إزالة هذا الدور لوجود معاملات أو قيود تاريخية مرتبطة به. احتفظ بالدور وأضف الدور الجديد عند الحاجة.'));
        return false;
      }
      final updatedParty = party.withoutRole(normalizedRole);
      await _supabase.from('parties').update({
        'roles': updatedParty.roles,
        'party_type': updatedParty.partyType,
        'is_active': updatedParty.isActive,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', id);
      notifyListeners();
      return true;
    } catch (e) {
      _setError(e);
      return false;
    }
  }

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

      if (current.id == null) {
        throw StateError('A persisted party is required to ensure accounting defaults.');
      }

      if (current.isCustomer && current.customerAccountId == null) {
        final account = await createCustomerAccount(current);
        if (account == null) return null;
      }

      if (current.isSupplier && current.supplierAccountId == null) {
        final account = await createSupplierAccount(current);
        if (account == null) return null;
      }

      final refreshed = await getPartyById(current.id!);
      final result = refreshed ?? current;
      if ((result.isCustomer && result.customerAccountId == null) ||
          (result.isSupplier && result.supplierAccountId == null)) {
        return null;
      }
      return result;
    } catch (e) {
      debugPrint(
        '❌ ensurePartyAccounts: $e',
      );

      return null;
    }
  }

  /// Resolves parent and child contacts from the same company-scoped
  /// offline-aware party snapshot used by the master list.
  Future<Map<String, dynamic>> getPartyHierarchy({
    required String companyId,
    required String partyId,
  }) async {
    final parties = await getAllParties(companyId);
    final currentMatches = parties.where((party) => party.id == partyId).toList();
    if (currentMatches.isEmpty) {
      return {'parent': null, 'children': <PartyModel>[]};
    }
    final current = currentMatches.first;
    final parentMatches = current.parentPartyId == null
        ? <PartyModel>[]
        : parties.where((party) => party.id == current.parentPartyId).toList();
    final children = parties.where((party) => party.parentPartyId == partyId).toList();
    return {
      'parent': parentMatches.isEmpty ? null : parentMatches.first,
      'children': children,
    };
  }

  /// Returns the children/contact records attached to a company partner.
  /// This is a read-only relationship lookup and never creates HR employee rows.
  Future<List<PartyModel>> getPartyChildren(String parentPartyId) async {
    try {
      final response = await _supabase
          .from('parties')
          .select()
          .eq('parent_party_id', parentPartyId)
          .eq('is_active', true)
          .order('full_name');
      return (response as List)
          .map((row) => PartyModel.fromJson(Map<String, dynamic>.from(row)))
          .toList();
    } catch (e) {
      _setError(e);
      return [];
    }
  }

  /// General-ledger statement rows for one explicit partner role.
  /// The same party may have separate customer and supplier ledgers.
  Future<List<Map<String, dynamic>>> getPartyLedgerLines({
    required String partyId,
    required String partyType,
  }) async {
    if (partyType != 'customer' && partyType != 'supplier') {
      throw ArgumentError.value(partyType, 'partyType');
    }
    try {
      final party = await getPartyById(partyId);
      if (party == null) return [];
      final response = await _supabase
          .from('journal_details')
          .select('''
            id, debit, credit, base_currency_debit, base_currency_credit,
            description, party_type,
            journal_entries!inner(
              id, company_id, entry_number, date, description, reference,
              is_posted, is_deleted
            )
          ''')
          .eq('party_id', partyId)
          .eq('party_type', partyType)
          .eq('journal_entries.company_id', party.companyId)
          .eq('journal_entries.is_posted', true)
          .eq('journal_entries.is_deleted', false);

      final rows = <Map<String, dynamic>>[];
      for (final value in response as List) {
        final row = Map<String, dynamic>.from(value as Map);
        final entry = row['journal_entries'];
        if (entry is! Map) continue;
        row['journal'] = Map<String, dynamic>.from(entry);
        rows.add(row);
      }
      rows.sort((a, b) {
        final aj = a['journal'] as Map<String, dynamic>;
        final bj = b['journal'] as Map<String, dynamic>;
        final ad = DateTime.tryParse(aj['date']?.toString() ?? '') ?? DateTime(1970);
        final bd = DateTime.tryParse(bj['date']?.toString() ?? '') ?? DateTime(1970);
        final byDate = ad.compareTo(bd);
        if (byDate != 0) return byDate;
        return ((aj['entry_number'] as num?)?.toInt() ?? 0)
            .compareTo((bj['entry_number'] as num?)?.toInt() ?? 0);
      });

      double running = 0;
      for (final row in rows) {
        final debit = (row['base_currency_debit'] as num?)?.toDouble()
            ?? (row['debit'] as num?)?.toDouble() ?? 0;
        final credit = (row['base_currency_credit'] as num?)?.toDouble()
            ?? (row['credit'] as num?)?.toDouble() ?? 0;
        running += partyType == 'customer' ? debit - credit : credit - debit;
        row['running_balance'] = running;
        row['display_debit'] = debit;
        row['display_credit'] = credit;
      }
      return rows;
    } catch (e) {
      _setError(e);
      rethrow;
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
