// lib/providers/party_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/party_service.dart';
import '../models/party_model.dart';

class PartyProvider extends ChangeNotifier {
  final PartyService _service = PartyService();

  // ✅ بيانات الجهات
  List<PartyModel> _parties = [];
  List<PartyModel> _customers = [];
  List<PartyModel> _suppliers = [];
  List<PartyModel> _employees = [];
  List<PartyModel> _filteredParties = [];
  PartyModel? _selectedParty;

  // ✅ بيانات الجهات مع الأرصدة
  List<Map<String, dynamic>> _customersWithBalance = [];
  List<Map<String, dynamic>> _suppliersWithBalance = [];
  Map<String, dynamic> _partyStats = {};
  Map<String, dynamic> _customerSupplierStats = {};

  // ✅ حالات التحميل
  bool _isLoadingParties = false;
  bool _isLoadingCustomers = false;
  bool _isLoadingSuppliers = false;
  bool _isLoadingEmployees = false;
  bool _isLoadingStats = false;
  bool _isLoadingBalances = false;

  // ✅ الأخطاء
  String? _partiesError;
  String? _customersError;
  String? _suppliersError;
  String? _employeesError;
  String? _statsError;
  String? _balancesError;

  // ============================================================
  // Getters - الجهات
  // ============================================================

  List<PartyModel> get parties => _parties;
  List<PartyModel> get customers => _customers;
  List<PartyModel> get suppliers => _suppliers;
  List<PartyModel> get employees => _employees;
  List<PartyModel> get filteredParties => _filteredParties;
  PartyModel? get selectedParty => _selectedParty;

  bool get isLoadingParties => _isLoadingParties;
  bool get isLoadingCustomers => _isLoadingCustomers;
  bool get isLoadingSuppliers => _isLoadingSuppliers;
  bool get isLoadingEmployees => _isLoadingEmployees;

  String? get partiesError => _partiesError;
  String? get customersError => _customersError;
  String? get suppliersError => _suppliersError;
  String? get employeesError => _employeesError;

  bool get hasParties => _parties.isNotEmpty;
  bool get hasCustomers => _customers.isNotEmpty;
  bool get hasSuppliers => _suppliers.isNotEmpty;
  bool get hasEmployees => _employees.isNotEmpty;

  // ============================================================
  // Getters - الأرصدة والإحصائيات
  // ============================================================

  List<Map<String, dynamic>> get customersWithBalance => _customersWithBalance;
  List<Map<String, dynamic>> get suppliersWithBalance => _suppliersWithBalance;
  Map<String, dynamic> get partyStats => _partyStats;
  Map<String, dynamic> get customerSupplierStats => _customerSupplierStats;

  bool get isLoadingStats => _isLoadingStats;
  bool get isLoadingBalances => _isLoadingBalances;

  String? get statsError => _statsError;
  String? get balancesError => _balancesError;

  // ============================================================
  // 📋 جلب جميع الجهات
  // ============================================================

  /// جلب جميع الجهات
  Future<void> loadParties({
    required String companyId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasParties) {
      debugPrint('📦 Using cached parties (${_parties.length})');
      return;
    }

    _isLoadingParties = true;
    _partiesError = null;
    notifyListeners();

    try {
      // جلب الجهات من جميع الأدوار
      final customers = await _service.getCustomers(companyId);
      final suppliers = await _service.getSuppliers(companyId);
      final employees = await _service.getEmployees(companyId);

      // دمج بدون تكرار
      final allParties = <PartyModel>[];
      final ids = <String>{};

      for (var p in customers) {
        if (ids.add(p.id!)) allParties.add(p);
      }
      for (var p in suppliers) {
        if (ids.add(p.id!)) allParties.add(p);
      }
      for (var p in employees) {
        if (ids.add(p.id!)) allParties.add(p);
      }

      _parties = allParties;
      _filteredParties = allParties;
      _partiesError = null;
      debugPrint('✅ Loaded ${_parties.length} parties');
    } catch (e) {
      _partiesError = e.toString();
      _parties = [];
      _filteredParties = [];
      debugPrint('❌ Error loading parties: $e');
    } finally {
      _isLoadingParties = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب العملاء
  // ============================================================

  /// جلب العملاء فقط
  Future<void> loadCustomers({
    required String companyId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasCustomers) {
      debugPrint('📦 Using cached customers (${_customers.length})');
      return;
    }

    _isLoadingCustomers = true;
    _customersError = null;
    notifyListeners();

    try {
      _customers = await _service.getCustomers(companyId);
      _customersError = null;
      debugPrint('✅ Loaded ${_customers.length} customers');
    } catch (e) {
      _customersError = e.toString();
      _customers = [];
      debugPrint('❌ Error loading customers: $e');
    } finally {
      _isLoadingCustomers = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب الموردين
  // ============================================================

  /// جلب الموردين فقط
  Future<void> loadSuppliers({
    required String companyId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasSuppliers) {
      debugPrint('📦 Using cached suppliers (${_suppliers.length})');
      return;
    }

    _isLoadingSuppliers = true;
    _suppliersError = null;
    notifyListeners();

    try {
      _suppliers = await _service.getSuppliers(companyId);
      _suppliersError = null;
      debugPrint('✅ Loaded ${_suppliers.length} suppliers');
    } catch (e) {
      _suppliersError = e.toString();
      _suppliers = [];
      debugPrint('❌ Error loading suppliers: $e');
    } finally {
      _isLoadingSuppliers = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب الموظفين
  // ============================================================

  /// جلب الموظفين فقط
  Future<void> loadEmployees({
    required String companyId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && hasEmployees) {
      debugPrint('📦 Using cached employees (${_employees.length})');
      return;
    }

    _isLoadingEmployees = true;
    _employeesError = null;
    notifyListeners();

    try {
      _employees = await _service.getEmployees(companyId);
      _employeesError = null;
      debugPrint('✅ Loaded ${_employees.length} employees');
    } catch (e) {
      _employeesError = e.toString();
      _employees = [];
      debugPrint('❌ Error loading employees: $e');
    } finally {
      _isLoadingEmployees = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 📋 جلب الجهات حسب الدور
  // ============================================================

  /// جلب الجهات للبيع (العملاء)
  Future<List<PartyModel>> getPartiesForSales(String companyId) async {
    try {
      return await _service.getPartiesForSales(companyId);
    } catch (e) {
      debugPrint('❌ getPartiesForSales: $e');
      return [];
    }
  }

  /// جلب الجهات للشراء (الموردين)
  Future<List<PartyModel>> getPartiesForPurchases(String companyId) async {
    try {
      return await _service.getPartiesForPurchases(companyId);
    } catch (e) {
      debugPrint('❌ getPartiesForPurchases: $e');
      return [];
    }
  }

  // ============================================================
  // 📊 الأرصدة والإحصائيات
  // ============================================================

  /// جلب العملاء مع الأرصدة
  Future<void> loadCustomersWithBalance({
    required String companyId,
    String? targetCurrencyCode,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _customersWithBalance.isNotEmpty) {
      debugPrint('📦 Using cached customers with balance');
      return;
    }

    _isLoadingBalances = true;
    _balancesError = null;
    notifyListeners();

    try {
      _customersWithBalance = await _service.getCustomersWithBalance(
        companyId,
        targetCurrencyCode: targetCurrencyCode,
      );
      _balancesError = null;
      debugPrint(
          '✅ Loaded ${_customersWithBalance.length} customers with balance');
    } catch (e) {
      _balancesError = e.toString();
      _customersWithBalance = [];
      debugPrint('❌ Error loading customers with balance: $e');
    } finally {
      _isLoadingBalances = false;
      notifyListeners();
    }
  }

  /// جلب الموردين مع الأرصدة
  Future<void> loadSuppliersWithBalance({
    required String companyId,
    String? targetCurrencyCode,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _suppliersWithBalance.isNotEmpty) {
      debugPrint('📦 Using cached suppliers with balance');
      return;
    }

    _isLoadingBalances = true;
    _balancesError = null;
    notifyListeners();

    try {
      _suppliersWithBalance = await _service.getSuppliersWithBalance(
        companyId,
        targetCurrencyCode: targetCurrencyCode,
      );
      _balancesError = null;
      debugPrint(
          '✅ Loaded ${_suppliersWithBalance.length} suppliers with balance');
    } catch (e) {
      _balancesError = e.toString();
      _suppliersWithBalance = [];
      debugPrint('❌ Error loading suppliers with balance: $e');
    } finally {
      _isLoadingBalances = false;
      notifyListeners();
    }
  }

  /// جلب إحصائيات الجهات
  Future<void> loadPartyStats({
    required String companyId,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _partyStats.isNotEmpty) {
      debugPrint('📦 Using cached party stats');
      return;
    }

    _isLoadingStats = true;
    _statsError = null;
    notifyListeners();

    try {
      _partyStats = await _service.getPartyStats(companyId);
      _statsError = null;
      debugPrint('✅ Loaded party stats');
    } catch (e) {
      _statsError = e.toString();
      _partyStats = {};
      debugPrint('❌ Error loading party stats: $e');
    } finally {
      _isLoadingStats = false;
      notifyListeners();
    }
  }

  /// جلب إحصائيات العملاء والموردين مع العملات
  Future<void> loadCustomerSupplierStats({
    required String companyId,
    String? targetCurrencyCode,
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _customerSupplierStats.isNotEmpty) {
      debugPrint('📦 Using cached customer supplier stats');
      return;
    }

    _isLoadingStats = true;
    _statsError = null;
    notifyListeners();

    try {
      _customerSupplierStats =
          await _service.getCustomerSupplierStatsWithCurrency(
        companyId,
        targetCurrencyCode: targetCurrencyCode,
      );
      _statsError = null;
      debugPrint('✅ Loaded customer supplier stats');
    } catch (e) {
      _statsError = e.toString();
      _customerSupplierStats = {};
      debugPrint('❌ Error loading customer supplier stats: $e');
    } finally {
      _isLoadingStats = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 🔍 البحث والفلترة
  // ============================================================

  /// البحث في الجهات (من الذاكرة المؤقتة)
  List<PartyModel> searchParties(String query) {
    if (query.isEmpty) return _parties;
    final q = query.toLowerCase();
    return _parties
        .where((p) =>
            p.fullName.toLowerCase().contains(q) ||
            p.code.toLowerCase().contains(q) ||
            (p.companyName?.toLowerCase().contains(q) ?? false) ||
            (p.phone?.toLowerCase().contains(q) ?? false))
        .toList();
  }

  /// فلترة الجهات حسب الدور
  List<PartyModel> filterByRole(String role) {
    if (role.isEmpty) return _parties;
    switch (role) {
      case 'customer':
        return _parties.where((p) => p.isCustomer).toList();
      case 'supplier':
        return _parties.where((p) => p.isSupplier).toList();
      case 'employee':
        return _parties.where((p) => p.isEmployee).toList();
      default:
        return _parties;
    }
  }

  /// فلترة الجهات حسب العملة المفضلة
  List<PartyModel> filterByPreferredCurrency(String currencyCode) {
    if (currencyCode.isEmpty) return _parties;
    return _parties
        .where((p) => p.preferredCurrencyCode == currencyCode)
        .toList();
  }

  // ============================================================
  // 📋 جلب جهة من الذاكرة المؤقتة
  // ============================================================

  PartyModel? getPartyById(String id) {
    try {
      return _parties.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  PartyModel? getPartyByCode(String code) {
    try {
      return _parties.firstWhere((p) => p.code == code);
    } catch (_) {
      return null;
    }
  }

  // ============================================================
  // 💰 جلب رصيد جهة (مباشر)
  // ============================================================

  Future<double> getCustomerBalance(String partyId) async {
    return await _service.getCustomerBalance(partyId);
  }

  Future<double> getSupplierBalance(String partyId) async {
    return await _service.getSupplierBalance(partyId);
  }

  Future<Map<String, dynamic>> getCustomerBalanceWithCurrency({
    required String partyId,
    String? targetCurrencyCode,
  }) async {
    return await _service.getCustomerBalanceWithCurrency(
      partyId,
      targetCurrencyCode: targetCurrencyCode,
    );
  }

  Future<Map<String, dynamic>> getSupplierBalanceWithCurrency({
    required String partyId,
    String? targetCurrencyCode,
  }) async {
    return await _service.getSupplierBalanceWithCurrency(
      partyId,
      targetCurrencyCode: targetCurrencyCode,
    );
  }

  // ============================================================
  // 🏷️ قائمة العملات المفضلة المستخدمة
  // ============================================================

  List<String> getPreferredCurrencies() {
    final currencies = <String>{};
    for (var p in _parties) {
      if (p.hasPreferredCurrency) {
        currencies.add(p.preferredCurrencyCode!);
      }
    }
    return currencies.toList()..sort();
  }

  // ============================================================
  // 📊 إحصائيات سريعة (من الذاكرة المؤقتة)
  // ============================================================

  Map<String, dynamic> getQuickStats() {
    int total = _parties.length;
    int customers = _parties.where((p) => p.isCustomer).length;
    int suppliers = _parties.where((p) => p.isSupplier).length;
    int employees = _parties.where((p) => p.isEmployee).length;
    int multiRole = _parties.where((p) => p.isMultiRole).length;
    int withPreferredCurrency =
        _parties.where((p) => p.hasPreferredCurrency).length;

    return {
      'total': total,
      'customers': customers,
      'suppliers': suppliers,
      'employees': employees,
      'multiRole': multiRole,
      'withPreferredCurrency': withPreferredCurrency,
    };
  }

  // ============================================================
  // 🧹 تنظيف البيانات المؤقتة
  // ============================================================

  void clearCache() {
    _parties = [];
    _customers = [];
    _suppliers = [];
    _employees = [];
    _filteredParties = [];
    _selectedParty = null;
    _customersWithBalance = [];
    _suppliersWithBalance = [];
    _partyStats = {};
    _customerSupplierStats = {};
    _partiesError = null;
    _customersError = null;
    _suppliersError = null;
    _employeesError = null;
    _statsError = null;
    _balancesError = null;
    notifyListeners();
  }

  // ============================================================
  // 🔄 تحديث جميع البيانات
  // ============================================================

  Future<void> refreshAll({
    required String companyId,
    String? targetCurrencyCode,
  }) async {
    await Future.wait([
      loadParties(
        companyId: companyId,
        forceRefresh: true,
      ),
      loadCustomers(
        companyId: companyId,
        forceRefresh: true,
      ),
      loadSuppliers(
        companyId: companyId,
        forceRefresh: true,
      ),
      loadEmployees(
        companyId: companyId,
        forceRefresh: true,
      ),
      loadPartyStats(
        companyId: companyId,
        forceRefresh: true,
      ),
      loadCustomerSupplierStats(
        companyId: companyId,
        targetCurrencyCode: targetCurrencyCode,
        forceRefresh: true,
      ),
      loadCustomersWithBalance(
        companyId: companyId,
        targetCurrencyCode: targetCurrencyCode,
        forceRefresh: true,
      ),
      loadSuppliersWithBalance(
        companyId: companyId,
        targetCurrencyCode: targetCurrencyCode,
        forceRefresh: true,
      ),
    ]);
  }

  // ============================================================
  // ✅ التحقق من وجود بيانات
  // ============================================================

  bool hasDataForCompany(String companyId) {
    return _parties.isNotEmpty && _parties.first.companyId == companyId;
  }
}
