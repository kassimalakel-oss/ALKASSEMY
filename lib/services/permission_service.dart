// lib/services/permission_service.dart
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/permission_model.dart';
import 'auth_service.dart';

import 'package:easy_localization/easy_localization.dart';
class PermissionService extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final AuthService _authService = AuthService();

  bool _isLoading = false;
  String? _error;

  // تخزين مؤقت للصلاحيات
  List<PermissionModel>? _cachedPermissions;
  Map<String, List<PermissionModel>>? _cachedGroupedPermissions;
  Map<String, Set<String>>? _cachedUserPermissions;

  bool get isLoading => _isLoading;
  String? get error => _error;

  // Platform-level bypass only. Company admins remain subject to their
  // explicitly assigned module.action permissions.
  bool get _isCurrentUserSuperAdmin =>
      _authService.isSuperAdmin || _authService.isOwner;

  // ============================================================
  // 👤 جلب صلاحيات المستخدم الحالي (من JWT مباشرة)
  // ============================================================
  Set<String> getCurrentUserPermissions() {
    final permissions = _authService.userPermissions ?? [];
    return permissions.toSet();
  }

  // ============================================================
  // 🔍 التحقق من صلاحية المستخدم الحالي (من JWT)
  // ============================================================
  bool currentUserHasPermission(String module, String action) {
    if (_isCurrentUserSuperAdmin) return true;

    final key = '$module.$action';
    return _authService.userPermissions?.contains(key) ?? false;
  }

  // ============================================================
  // 🔍 التحقق من صلاحية محددة باسم كامل
  // ============================================================
  bool currentUserHasNamedPermission(String permissionName) {
    if (_isCurrentUserSuperAdmin) return true;
    return _authService.hasPermission(permissionName);
  }

  // ============================================================
  // 🔍 التحقق من صلاحيات متعددة للمستخدم الحالي
  // ============================================================
  bool currentUserHasAnyPermission(List<Map<String, String>> permissions) {
    if (_isCurrentUserSuperAdmin) return true;

    for (var perm in permissions) {
      final key = '${perm['module']}.${perm['action']}';
      if (_authService.userPermissions?.contains(key) == true) {
        return true;
      }
    }
    return false;
  }

  // ============================================================
  // 🔍 التحقق من أن المستخدم الحالي يملك كل الصلاحيات
  // ============================================================
  bool currentUserHasAllPermissions(List<Map<String, String>> permissions) {
    if (_isCurrentUserSuperAdmin) return true;

    for (var perm in permissions) {
      final key = '${perm['module']}.${perm['action']}';
      if (_authService.userPermissions?.contains(key) != true) {
        return false;
      }
    }
    return true;
  }

  // ============================================================
  // 📋 جلب جميع الصلاحيات (من قاعدة البيانات)
  // ============================================================
  Future<List<PermissionModel>> getAllPermissions(
      {bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedPermissions != null) {
      return _cachedPermissions!;
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final response = await _supabase
          .from('permissions')
          .select()
          .eq('is_active', true)
          .neq('name', 'system.owner')
          .order('module')
          .order('action');

      _cachedPermissions = (response as List)
          .map((json) => PermissionModel.fromJson(json as Map<String, dynamic>))
          .toList();

      _isLoading = false;
      notifyListeners();
      return _cachedPermissions!;
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return [];
    }
  }

  // ============================================================
  // 📋 جلب الصلاحيات مجمعة حسب الوحدة
  // ============================================================
  Future<Map<String, List<PermissionModel>>> getGroupedPermissions(
      {bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedGroupedPermissions != null) {
      return _cachedGroupedPermissions!;
    }

    final permissions = await getAllPermissions(forceRefresh: forceRefresh);
    final grouped = <String, List<PermissionModel>>{};

    for (var p in permissions) {
      grouped.putIfAbsent(p.module, () => []).add(p);
    }

    for (var key in grouped.keys) {
      grouped[key]!.sort((a, b) => a.action.compareTo(b.action));
    }

    _cachedGroupedPermissions = grouped;
    return grouped;
  }

  // ============================================================
  // 📋 جلب الصلاحيات حسب الوحدة
  // ============================================================
  Future<List<PermissionModel>> getPermissionsByModule(String module) async {
    final grouped = await getGroupedPermissions();
    return grouped[module] ?? [];
  }

  // ============================================================
  // 📋 جلب قائمة الوحدات
  // ============================================================
  Future<List<String>> getModules() async {
    final grouped = await getGroupedPermissions();
    final modules = grouped.keys.toList();

    const moduleOrder = [
      'dashboard',
      'accounts',
      'journals',
      'journal_vouchers', // 🆕
      'sales',
      'sales_returns',
      'purchases',
      'purchase_returns',
      'inventory',
      'inventory_counts',
      'products',
      'customers',
      'suppliers',
      'employees',
      'branches', // 🆕
      'parties', // 🆕
      'subscriptions', // 🆕
      'reports',
      'settings',
      'users',
      'roles',
      'audit',
    ];

    modules.sort((a, b) {
      final indexA = moduleOrder.indexOf(a);
      final indexB = moduleOrder.indexOf(b);
      if (indexA == -1 && indexB == -1) return a.compareTo(b);
      if (indexA == -1) return 1;
      if (indexB == -1) return -1;
      return indexA.compareTo(indexB);
    });

    return modules;
  }

  // ============================================================
  // 📋 جلب صلاحية محددة
  // ============================================================
  Future<PermissionModel?> getPermissionById(String id) async {
    try {
      final response = await _supabase
          .from('permissions')
          .select()
          .eq('id', id)
          .eq('is_active', true)
          .neq('name', 'system.owner')
          .maybeSingle();

      if (response == null) return null;
      return PermissionModel.fromJson(response);
    } catch (e) {
      return null;
    }
  }

  // ============================================================
  // 📋 جلب صلاحية بالمفتاح (module.action)
  // ============================================================
  PermissionModel? getPermissionByKey(String module, String action) {
    if (_cachedPermissions == null) return null;

    try {
      return _cachedPermissions!.firstWhere(
        (p) => p.module == module && p.action == action,
      );
    } catch (e) {
      return null;
    }
  }

  // ============================================================
  // 👤 جلب صلاحيات مستخدم (استعلام مباشر بدون RPC)
  // ============================================================
  Future<Set<String>> getUserPermissions(String userId,
      {bool forceRefresh = false}) async {
    if (_authService.currentUser?.id == userId) {
      return getCurrentUserPermissions();
    }

    if (!forceRefresh &&
        _cachedUserPermissions != null &&
        _cachedUserPermissions!.containsKey(userId)) {
      return _cachedUserPermissions![userId]!;
    }

    try {
      final response = await _supabase.rpc(
        'get_user_permissions',
        params: {'p_user_id': userId},
      );

      final permissions = <String>{};
      if (response is List) {
        for (final row in response) {
          if (row is Map) {
            final name = row['permission_name']?.toString();
            if (name != null && name.isNotEmpty) {
              permissions.add(name);
            }
          }
        }
      }

      _cachedUserPermissions ??= {};
      _cachedUserPermissions![userId] = permissions;
      return permissions;
    } catch (e) {
      debugPrint('❌ Error getting database-authorized user permissions: $e');
      return {};
    }
  }
  // ============================================================
  // 🔍 التحقق من صلاحية مستخدم
  // ============================================================
  Future<bool> hasPermission(
      String userId, String module, String action) async {
    if (_authService.currentUser?.id == userId) {
      return currentUserHasPermission(module, action);
    }

    try {
      final response = await _supabase.rpc(
        'check_user_permission',
        params: {
          'p_user_id': userId,
          'p_module': module,
          'p_action': action,
        },
      );
      return response ?? false;
    } catch (e) {
      debugPrint('❌ Error checking permission: $e');
      return false;
    }
  }

  // ============================================================
  // 🔍 التحقق من صلاحيات متعددة
  // ============================================================
  Future<Map<String, bool>> hasPermissions(
      String userId, List<Map<String, String>> permissions) async {
    final results = <String, bool>{};

    for (var perm in permissions) {
      final module = perm['module']!;
      final action = perm['action']!;
      results['$module.$action'] = await hasPermission(userId, module, action);
    }

    return results;
  }

  // ============================================================
  // 🔍 التحقق من أن المستخدم يملك أي من الصلاحيات
  // ============================================================
  Future<bool> hasAnyPermission(
      String userId, List<Map<String, String>> permissions) async {
    for (var perm in permissions) {
      if (await hasPermission(userId, perm['module']!, perm['action']!)) {
        return true;
      }
    }
    return false;
  }

  // ============================================================
  // 🔍 التحقق من أن المستخدم يملك كل الصلاحيات
  // ============================================================
  Future<bool> hasAllPermissions(
      String userId, List<Map<String, String>> permissions) async {
    for (var perm in permissions) {
      if (!await hasPermission(userId, perm['module']!, perm['action']!)) {
        return false;
      }
    }
    return true;
  }

  // ============================================================
  // ➕ إنشاء صلاحية جديدة
  // ============================================================
  // The permission catalog is platform-managed metadata. Company users
  // (including company admins) may only assign existing catalog entries
  // through save_company_role_v1; direct catalog mutation is intentionally
  // disabled in the client and revoked at the database layer.
  Future<PermissionModel?> createPermission({
    required String module,
    required String action,
    required String name,
    required String nameAr,
    String? description,
  }) async {
    _error = 'كتالوج الصلاحيات مركزي ولا يمكن للشركات إضافة صلاحيات جديدة';
    return null;
  }

  Future<bool> updatePermission(String id, Map<String, dynamic> data) async {
    _error = 'كتالوج الصلاحيات مركزي ولا يمكن للشركات تعديل تعريفاته';
    return false;
  }

  Future<bool> deletePermission(String id) async {
    _error = 'كتالوج الصلاحيات مركزي ولا يمكن للشركات تعطيل صلاحيات النظام';
    return false;
  }

  // ============================================================
  // 🧹 مسح التخزين المؤقت
  // ============================================================
  void _clearCache() {
    _cachedPermissions = null;
    _cachedGroupedPermissions = null;
    _cachedUserPermissions = null;
  }

  // ============================================================
  // 🔄 تحديث التخزين المؤقت لمستخدم
  // ============================================================
  Future<void> refreshUserPermissions(String userId) async {
    _cachedUserPermissions?.remove(userId);
    await getUserPermissions(userId, forceRefresh: true);
  }

  // ============================================================
  // 📊 أسماء الوحدات بالعربية
  // ============================================================
  static String getModuleNameAr(String module) {
    switch (module) {
      case 'dashboard':
        return 'dashboard'.tr();
      case 'accounts':
        return 'accounts'.tr();
      case 'journals':
        return 'tr_local_f2de0e'.tr();
      case 'journal_vouchers':
        return 'tr_local_c63e63'.tr(); // 🆕
      case 'sales':
        return 'tr_local_f155c0'.tr();
      case 'sales_returns':
        return 'sales_returns'.tr(); // 🆕
      case 'purchases':
        return 'tr_local_fdebed'.tr();
      case 'purchase_returns':
        return 'purchase_returns'.tr(); // 🆕
      case 'inventory':
        return 'stockNotifications'.tr();
      case 'inventory_counts':
        return 'tr_local_8018fe'.tr(); // 🆕
      case 'products':
        return 'purchaseItems'.tr();
      case 'customers':
        return 'customers'.tr();
      case 'suppliers':
        return 'suppliers'.tr();
      case 'employees':
        return 'employees'.tr();
      case 'branches':
        return 'branches'.tr(); // 🆕
      case 'parties':
        return 'tr_local_0198ec'.tr(); // 🆕
      case 'subscriptions':
        return 'tr_local_8d527f'.tr(); // 🆕
      case 'reports':
        return 'reports'.tr();
      case 'settings':
        return 'settings'.tr();
      case 'users':
        return 'users'.tr();
      case 'roles':
        return '_pdf_fragment_0023'.tr();
      case 'audit':
        return 'auditLogs'.tr();
      case 'backup':
        return 'tr_local_86fc7e'.tr();
      case 'budget':
        return 'tr_local_8540e9'.tr();
      case 'companies':
        return 'companies'.tr();
      case 'currencies':
        return 'tr_local_36f412'.tr();
      case 'taxes':
        return 'taxes'.tr();
      case 'units':
        return 'tr_local_fbb5a9'.tr();
      case 'pos':
        return 'pos_title'.tr();
      case 'payments':
        return 'paymentNotifications'.tr();
      case 'notifications':
        return 'notifications'.tr();
      case 'receipt_vouchers':
        return 'tr_local_9ec742'.tr();
      case 'payment_vouchers':
        return 'tr_local_537ec1'.tr();
      case 'stock_movements':
        return 'tr_local_373f4e'.tr();
      case 'warehouses':
        return 'warehouses'.tr();
      default:
        return module;
    }
  }

  // ============================================================
  // 📊 أسماء الإجراءات بالعربية
  // ============================================================
  static String getActionNameAr(String action) {
    switch (action) {
      case 'view':
        return 'view'.tr();
      case 'create':
        return 'generate'.tr();
      case 'update':
        return '_pdf_dynamic_label_0176'.tr();
      case 'edit':
        return '_pdf_dynamic_label_0176'.tr();
      case 'delete':
        return 'confirm_delete_stock'.tr();
      case 'export':
        return 'export'.tr();
      case 'import':
        return 'import'.tr();
      case 'print':
        return 'print'.tr();
      case 'approve':
        return 'tr_local_51cc4e'.tr();
      case 'reject':
        return 'reject'.tr();
      case 'adjust':
        return 'tr_local_31faf5'.tr();
      case 'manage':
        return 'tr_local_14a8ee'.tr();
      case 'upgrade':
        return 'upgrade'.tr();
      case 'view_advances':
        return 'tr_local_3b219a'.tr();
      case 'create_advances':
        return 'tr_local_b4f4fe'.tr();
      case 'approve_advances':
        return 'tr_local_badfd6'.tr();
      case 'view_payroll':
        return 'tr_local_710d45'.tr();
      case 'process_payroll':
        return 'tr_local_8082d8'.tr();
      case 'view_statement':
        return '_pdf_dynamic_label_0295'.tr();
      case 'view_plans':
        return 'view_plans'.tr();
      case 'view_invoices':
        return 'tr_local_87a2aa'.tr();
      case 'view_inventory':
        return 'warehouse_inventory'.tr();
      case 'adjust_inventory':
        return 'tr_local_3ffd3e'.tr();
      case 'view_movements':
        return 'tr_local_373f4e'.tr();
      case 'view_valuation':
        return 'warehouse_valuation'.tr();
      case 'view_stock_card':
        return '_pdf_dynamic_label_0157'.tr();
      case 'manage_company':
        return 'tr_local_9521dd'.tr();
      case 'manage_currency':
        return 'tr_local_70fa2f'.tr();
      case 'manage_opening_balances':
        return 'openingBalances'.tr();
      case 'manage_users':
        return 'userManagement'.tr();
      case 'manage_roles':
        return 'tr_local_34b595'.tr();
      case 'manage_tax':
        return 'tr_local_09b15f'.tr();
      case 'view_audit_logs':
        return 'auditLogs'.tr();
      case 'open_session':
        return 'openSession'.tr();
      case 'cancel':
        return 'unlink'.tr();
      case 'update_rates':
        return 'tr_local_65d81b'.tr();
      case 'restore':
        return 'tr_local_763957'.tr();
      case 'link':
        return 'tr_local_9a375d'.tr();
      default:
        return action;
    }
  }

  // ============================================================
  // 🎨 أيقونات الوحدات
  // ============================================================
  static IconData getModuleIcon(String module) {
    switch (module) {
      case 'dashboard':
        return Icons.dashboard;
      case 'accounts':
        return Icons.account_balance;
      case 'journals':
        return Icons.book;
      case 'journal_vouchers':
        return Icons.book_online; // 🆕
      case 'sales':
        return Icons.shopping_cart;
      case 'sales_returns':
        return Icons.undo; // 🆕
      case 'purchases':
        return Icons.shopping_bag;
      case 'purchase_returns':
        return Icons.undo; // 🆕
      case 'inventory':
        return Icons.inventory;
      case 'inventory_counts':
        return Icons.inventory_2; // 🆕
      case 'products':
        return Icons.category;
      case 'customers':
        return Icons.people;
      case 'suppliers':
        return Icons.local_shipping;
      case 'employees':
        return Icons.badge;
      case 'branches':
        return Icons.storefront; // 🆕
      case 'parties':
        return Icons.group_work; // 🆕
      case 'subscriptions':
        return Icons.workspace_premium; // 🆕
      case 'reports':
        return Icons.bar_chart;
      case 'settings':
        return Icons.settings;
      case 'users':
        return Icons.group;
      case 'roles':
        return Icons.admin_panel_settings;
      case 'audit':
        return Icons.history;
      case 'backup':
        return Icons.backup;
      case 'budget':
        return Icons.account_tree;
      case 'companies':
        return Icons.business;
      case 'currencies':
        return Icons.currency_exchange;
      case 'taxes':
        return Icons.receipt_long;
      case 'units':
        return Icons.straighten;
      case 'pos':
        return Icons.point_of_sale;
      case 'payments':
        return Icons.payment;
      case 'notifications':
        return Icons.notifications;
      case 'receipt_vouchers':
        return Icons.receipt;
      case 'payment_vouchers':
        return Icons.payments;
      case 'stock_movements':
        return Icons.move_to_inbox;
      case 'warehouses':
        return Icons.warehouse;
      default:
        return Icons.apps;
    }
  }

  // ============================================================
  // 🎨 ألوان الوحدات
  // ============================================================
  static Color getModuleColor(String module) {
    switch (module) {
      case 'dashboard':
        return Colors.blue;
      case 'accounts':
        return Colors.green;
      case 'journals':
        return Colors.teal;
      case 'journal_vouchers':
        return Colors.blueGrey; // 🆕
      case 'sales':
        return Colors.orange;
      case 'sales_returns':
        return Colors.deepOrange; // 🆕
      case 'purchases':
        return Colors.deepOrange;
      case 'purchase_returns':
        return Colors.orange; // 🆕
      case 'inventory':
        return Colors.brown;
      case 'inventory_counts':
        return Colors.brown; // 🆕
      case 'products':
        return Colors.purple;
      case 'customers':
        return Colors.indigo;
      case 'suppliers':
        return Colors.cyan;
      case 'employees':
        return Colors.pink;
      case 'branches':
        return Colors.amber; // 🆕
      case 'parties':
        return Colors.deepPurple; // 🆕
      case 'subscriptions':
        return Colors.indigoAccent; // 🆕
      case 'reports':
        return Colors.amber;
      case 'settings':
        return Colors.grey;
      case 'users':
        return Colors.lightBlue;
      case 'roles':
        return Colors.deepPurple;
      case 'audit':
        return Colors.blueGrey;
      case 'backup':
        return Colors.blueGrey;
      case 'budget':
        return Colors.lightGreen;
      case 'companies':
        return Colors.indigo;
      case 'currencies':
        return Colors.amber;
      case 'taxes':
        return Colors.brown;
      case 'units':
        return Colors.grey;
      case 'pos':
        return Colors.lightGreen;
      case 'payments':
        return Colors.green;
      case 'notifications':
        return Colors.red;
      case 'receipt_vouchers':
        return Colors.lightGreen;
      case 'payment_vouchers':
        return Colors.red;
      case 'stock_movements':
        return Colors.blueGrey;
      case 'warehouses':
        return Colors.brown;
      default:
        return Colors.blue;
    }
  }
}
