// lib/providers/accounting_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/accounting_service.dart';
import '../models/account_model.dart';
import '../models/journal_entry_model.dart';
import '../models/journal_detail_model.dart';

class AccountingProvider extends ChangeNotifier {
  final AccountingService _accountingService = AccountingService();

  // ✅ بيانات الحسابات المحفوظة
  List<AccountModel> _accounts = [];
  List<AccountModel> _accountTree = [];
  final Map<String, AccountModel> _accountMapById = {};
  final Map<String, AccountModel> _accountMapByCode = {};

  bool _isLoadingAccounts = false;
  String? _accountsError;

  // ✅ بيانات القيود اليومية المحفوظة
  List<JournalEntryModel> _journalEntries = [];
  List<CompleteJournalEntry> _completeEntries = [];
  final Map<String, List<JournalDetailModel>> _detailsCache = {};

  bool _isLoadingEntries = false;
  String? _entriesError;

  // ✅ بيانات ملخص القيود
  Map<String, dynamic> _entriesStats = {};
  bool _isLoadingStats = false;

  // ✅ Getters
  List<AccountModel> get accounts => _accounts;
  List<AccountModel> get accountTree => _accountTree;
  bool get isLoadingAccounts => _isLoadingAccounts;
  String? get accountsError => _accountsError;

  List<JournalEntryModel> get journalEntries => _journalEntries;
  List<CompleteJournalEntry> get completeEntries => _completeEntries;
  bool get isLoadingEntries => _isLoadingEntries;
  String? get entriesError => _entriesError;

  Map<String, dynamic> get entriesStats => _entriesStats;
  bool get isLoadingStats => _isLoadingStats;

  bool get hasAccounts => _accounts.isNotEmpty;
  bool get hasEntries => _journalEntries.isNotEmpty;

  // ============================================================
  // 📋 جلب الحسابات (مع التحميل السريع)
  // ============================================================

  Future<void> loadAccounts(String companyId,
      {bool forceRefresh = false}) async {
    // ⚡ إذا كانت البيانات متوفرة، لا تعرض مؤشر التحميل واستخدم الكاش فوراً
    if (_accounts.isNotEmpty && !forceRefresh) {
      debugPrint('⚡ Instant Load: Using cached accounts (${_accounts.length})');
      return;
    }

    if (_accounts.isEmpty) {
      _isLoadingAccounts = true;
      _accountsError = null;
      notifyListeners();
    }

    try {
      final fetchedAccounts = await _accountingService.getAccounts(companyId);

      _accounts = fetchedAccounts;
      _accountMapById.clear();
      _accountMapByCode.clear();

      for (var acc in fetchedAccounts) {
        if (acc.id != null) _accountMapById[acc.id!] = acc;
        _accountMapByCode[acc.code] = acc;
      }

      _accountsError = null;
      debugPrint('✅ Accounts Sync Complete: ${_accounts.length} items');
    } catch (e) {
      _accountsError = e.toString();
      debugPrint('❌ Error loading accounts: $e');
    } finally {
      _isLoadingAccounts = false;
      notifyListeners();
    }
  }

  /// جلب شجرة الحسابات
  Future<void> loadAccountTree(String companyId,
      {bool forceRefresh = false}) async {
    if (_accountTree.isNotEmpty && !forceRefresh) {
      debugPrint(
          '⚡ Instant Load: Using cached account tree (${_accountTree.length})');
      return;
    }

    if (_accountTree.isEmpty) {
      _isLoadingAccounts = true;
      _accountsError = null;
      notifyListeners();
    }

    try {
      _accountTree = await _accountingService.getAccountTree(companyId);
      _accountsError = null;
      debugPrint('✅ Account Tree Sync Complete');
    } catch (e) {
      _accountsError = e.toString();
      debugPrint('❌ Error loading account tree: $e');
    } finally {
      _isLoadingAccounts = false;
      notifyListeners();
    }
  }

  /// جلب الحساب بواسطة الكود من الذاكرة اللحظية
  Future<AccountModel?> getAccountByCode(String companyId, String code) async {
    if (_accountMapByCode.containsKey(code)) {
      return _accountMapByCode[code];
    }
    return await _accountingService.getAccountByCode(companyId, code);
  }

  /// جلب الحساب بواسطة المعرف من الذاكرة اللحظية
  Future<AccountModel?> getAccountById(String id) async {
    if (_accountMapById.containsKey(id)) {
      return _accountMapById[id];
    }
    return await _accountingService.getAccountById(id);
  }

  // ============================================================
  // 📋 جلب القيود اليومية (مع الكاش الذكي)
  // ============================================================

  Future<void> loadJournalEntries({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    int? limit,
    bool forceRefresh = false,
  }) async {
    if (_journalEntries.isNotEmpty && !forceRefresh) {
      debugPrint(
          '⚡ Instant Load: Using cached journal entries (${_journalEntries.length})');
      return;
    }

    if (_journalEntries.isEmpty) {
      _isLoadingEntries = true;
      _entriesError = null;
      notifyListeners();
    }

    try {
      _journalEntries = await _accountingService.getJournalEntries(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        limit: limit,
      );
      _entriesError = null;
      debugPrint('✅ Loaded ${_journalEntries.length} journal entries');
    } catch (e) {
      _entriesError = e.toString();
      debugPrint('❌ Error loading journal entries: $e');
    } finally {
      _isLoadingEntries = false;
      notifyListeners();
    }
  }

  /// جلب تفاصيل قيد محدد من الذاكرة المؤقتة مباشرة
  Future<List<JournalDetailModel>> getEntryDetails(
    String entryId, {String? companyId}
  ) async {
    if (_detailsCache.containsKey(entryId)) return _detailsCache[entryId]!;
    final details = await _accountingService.getJournalDetails(
      entryId, companyId: companyId);
    _detailsCache[entryId] = details;
    return details;
  }

  /// جلب إحصائيات القيود
  Future<void> loadEntriesStats({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    bool forceRefresh = false,
  }) async {
    if (_entriesStats.isNotEmpty && !forceRefresh) {
      return;
    }

    if (_entriesStats.isEmpty) {
      _isLoadingStats = true;
      notifyListeners();
    }

    try {
      _entriesStats = await _accountingService.getJournalEntriesStats(
        companyId: companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
      );
    } catch (e) {
      debugPrint('❌ Error loading entries stats: $e');
    } finally {
      _isLoadingStats = false;
      notifyListeners();
    }
  }

  /// جلب القيود الكاملة (مع التفاصيل) - تمت إعادتها مع دعم الكاش الذكي
  Future<void> loadCompleteEntries({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    int? limit,
    bool forceRefresh = false,
  }) async {
    if (_completeEntries.isNotEmpty && !forceRefresh) {
      debugPrint(
          '⚡ Instant Load: Using cached complete entries (${_completeEntries.length})');
      return;
    }

    if (_completeEntries.isEmpty) {
      _isLoadingEntries = true;
      _entriesError = null;
      notifyListeners();
    }

    try {
      final entries = await _accountingService.getJournalEntries(
        companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        limit: limit,
      );

      _completeEntries = [];
      for (var entry in entries) {
        if (entry.id != null) {
          // نستخدم دالة getEntryDetails التي تستفيد من الكاش اللحظي
          final details = await getEntryDetails(entry.id!, companyId: companyId);
          _completeEntries.add(
            CompleteJournalEntry(entry: entry, details: details),
          );
        }
      }
      _entriesError = null;
      debugPrint('✅ Loaded ${_completeEntries.length} complete entries');
    } catch (e) {
      _entriesError = e.toString();
      debugPrint('❌ Error loading complete entries: $e');
    } finally {
      _isLoadingEntries = false;
      notifyListeners();
    }
  }
  // ============================================================
  // 🧹 تنظيف الذاكرة
  // ============================================================

  void clearCache() {
    _accounts.clear();
    _accountTree.clear();
    _accountMapById.clear();
    _accountMapByCode.clear();
    _journalEntries.clear();
    _completeEntries.clear();
    _detailsCache.clear();
    _entriesStats.clear();
    _accountsError = null;
    _entriesError = null;
    notifyListeners();
  }

  Future<void> refreshAll({
    required String companyId,
    String? periodId,
    String? cashBoxId,
    String? branchId,
    String? costCenterId,
    int? limit,
  }) async {
    await Future.wait([
      loadAccounts(companyId, forceRefresh: true),
      loadJournalEntries(
        companyId: companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        limit: limit,
        forceRefresh: true,
      ),
      loadEntriesStats(
        companyId: companyId,
        periodId: periodId,
        cashBoxId: cashBoxId,
        branchId: branchId,
        costCenterId: costCenterId,
        forceRefresh: true,
      ),
    ]);
  }
}
