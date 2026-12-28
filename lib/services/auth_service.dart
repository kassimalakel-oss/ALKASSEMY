// lib/services/auth_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import '../config/supabase_config.dart';
import '../main.dart';
import '../models/branch_model.dart';
import '../services/branch_service.dart';
import '../services/local_storage_service.dart';
import '../services/offline_auth_cache.dart';

import 'package:easy_localization/easy_localization.dart';

class AuthService extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;

  bool _isLoading = false;
  String? _error;
  User? _currentUser;
  Map<String, dynamic>? _userProfile;
  String? _cachedCompanyId;

  SharedPreferences? _preferences;
  BranchModel? _currentBranch;

  String? _userRole;
  List<String>? _userPermissions;

  bool _isInitialized = false;
  bool _offlineSession = false;
  bool _isSettingUpUser = false;
  bool _isRefreshingJWT = false;
  bool _isLoadingPermissions = false;

  // Share one initialization future so screens cannot race offline snapshot restoration.
  Future<void>? _initializeFuture;

  StreamSubscription<AuthState>? _authSubscription;

  static const String _keyCurrentBranch = 'current_branch';
  static const String _keyCurrentBranchId = 'current_branch_id';

  List<BranchModel> _userBranches = [];

  // ============================================================
  // ✅ Getters
  // ============================================================
  bool get isLoading => _isLoading;
  bool get isOfflineSession => _offlineSession;
  String? get error => _error;
  User? get currentUser => _currentUser;
  Map<String, dynamic>? get userProfile => _userProfile;
  String? get companyId => _cachedCompanyId;
  bool get isEmailConfirmed => _currentUser?.emailConfirmedAt != null;
  BranchModel? get currentBranch => _currentBranch;
  String? get currentBranchId =>
      _currentBranch?.id ?? _preferences?.getString(_keyCurrentBranchId);
  String? get userRole => _userRole;
  List<String>? get userPermissions => _userPermissions;
  List<BranchModel> get userBranches => _userBranches;
  bool get hasMultipleBranches => _userBranches.length > 1;
  bool get hasAnyBranch => _userBranches.isNotEmpty;
  String get currentBranchName =>
      _currentBranch?.displayName ?? 'not_specified'.tr();
  String? get currentUserId => _currentUser?.id;
  // ✅ تحديد نوع المستخدم بشكل صحيح
  // The single platform identity is pinned by immutable auth user id.
  // Company roles and profile text values can never confer platform authority.
  static const String _platformAdminUserId =
      '88372e89-63ab-4ff9-9e27-f52b119725d7';

  bool get isSuperAdmin => _currentUser?.id == _platformAdminUserId;
  bool get isOwner => _currentUser?.id == _platformAdminUserId;
  bool get isAdmin => _userProfile?['user_type'] == 'admin' || isOwner;
  bool get isUser => _userProfile?['user_type'] == 'user';

  bool hasPermission(String permission) {
    if (_currentUser == null) return false;
    if (isOwner || isSuperAdmin) return true;
    return _userPermissions?.contains(permission) ?? false;
  }

  bool hasAnyPermission(List<String> permissions) {
    for (final permission in permissions) {
      if (hasPermission(permission)) return true;
    }
    return false;
  }

  bool hasAllPermissions(List<String> permissions) {
    for (final permission in permissions) {
      if (!hasPermission(permission)) return false;
    }
    return true;
  }

  // ============================================================
  // 🚀 التهيئة
  // ============================================================

  Future<void> initialize() {
    if (_isInitialized) return Future<void>.value();
    return _initializeFuture ??= _initialize();
  }

  Future<void> _initialize() async {
    await _initPreferences();
    _currentUser = _supabase.auth.currentUser;
    _initAuthListener();
    _loadUserRoleFromJWT();

    if (_currentUser != null && isEmailConfirmed) {
      try {
        final profile = await _supabase
            .from(SupabaseConfig.tableUserProfiles)
            .select('id, is_active, company_id')
            .eq('id', _currentUser!.id)
            .maybeSingle()
            .timeout(const Duration(seconds: 5));

        if (profile == null || profile['is_active'] != true) {
          await signOut();
        } else {
          final companyId = profile['company_id']?.toString();
          if (companyId != null && companyId.isNotEmpty) {
            final company = await _supabase
                .from(SupabaseConfig.tableCompanies)
                .select('is_active')
                .eq('id', companyId)
                .maybeSingle()
                .timeout(const Duration(seconds: 5));
            if (company == null || company['is_active'] != true) {
              await signOut();
            } else {
              _cachedCompanyId = companyId;
              await LocalStorageService.saveLastCompanyId(companyId);
              await _loadUserData();
              await _loadUserPermissionsFromDB();
            }
          } else {
            _cachedCompanyId = null;
            await _loadUserData();
            await _loadUserPermissionsFromDB();
          }
          await _persistOfflineAuthCache();
        }
      } catch (e) {
        if (_isNetworkUnavailable(e)) {
          // A transport failure is not evidence that the account was revoked.
          // Restore only the last server-authorized snapshot and retain the
          // persisted session for refresh/re-authentication when online.
          debugPrint(
              'Auth revalidation unavailable; trying secure offline snapshot: $e');
          await _restoreOfflineSnapshot(expectedUserId: _currentUser!.id);
        } else {
          // RLS denials, missing profiles, and server-side authorization errors
          // must never be converted into an offline authorization bypass.
          debugPrint(
              'Auth revalidation rejected; clearing local authorization: $e');
          await signOut();
        }
      }
    }
    _isInitialized = true;
  }

  AuthService();

  Future<void> _initPreferences() async {
    _preferences = await SharedPreferences.getInstance();
    await _loadCachedBranch();
  }

  Future<void> _loadCachedBranch() async {
    try {
      final branchJson = _preferences?.getString(_keyCurrentBranch);
      if (branchJson != null) {
        _currentBranch = BranchModel.fromJson(jsonDecode(branchJson));
      }
    } catch (e) {
      debugPrint('❌ خطأ في تحميل الفرع المخزن: $e');
    }
  }

  void _loadUserRoleFromJWT() {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      _userRole = null;
      _userPermissions = null;
      return;
    }
    _userRole = user.appMetadata['role'] as String? ?? 'user';
  }

  Future<void> _loadUserPermissionsFromDB() async {
    if (_isLoadingPermissions || _currentUser == null) return;
    _isLoadingPermissions = true;
    try {
      final profile = await _supabase
          .from(SupabaseConfig.tableUserProfiles)
          .select('role, is_active, company_id')
          .eq('id', _currentUser!.id)
          .maybeSingle();

      if (profile == null || profile['is_active'] != true) {
        _userRole = 'user';
        _userPermissions = [];
        return;
      }

      _userRole = profile['role'] as String? ?? 'user';

      // Keep the app cache aligned with the authenticated database resolver.
      final response = await _supabase.rpc(
        'get_user_permissions',
        params: {'p_user_id': _currentUser!.id},
      );

      final permissions = <String>{};
      if (response is List) {
        for (final row in response) {
          if (row is Map) {
            final name = row['permission_name']?.toString();
            if (name != null && name.isNotEmpty && name != 'system.owner') {
              permissions.add(name);
            }
          }
        }
      }
      _userPermissions = permissions.toList()..sort();
      // Persist only the permissions just resolved by the server, and only
      // when the existing device verifier belongs to this same user/company.
      await _persistOfflineAuthCache();
    } catch (e) {
      if (_isNetworkUnavailable(e)) {
        // Keep the last server-authorized permission snapshot during a
        // transient network outage; never manufacture permissions locally.
        final cached = await OfflineAuthCache.instance.read();
        if (cached != null &&
            cached['user_id'] == _currentUser?.id &&
            cached['company_id'] == _cachedCompanyId) {
          _userRole = cached['role']?.toString() ?? 'user';
          _userPermissions = (cached['permissions'] as List? ?? const [])
              .whereType<String>()
              .where((value) => value.isNotEmpty && value != 'system.owner')
              .toList();
        } else {
          _userPermissions = [];
        }
      } else {
        _userPermissions = [];
      }
      debugPrint('Failed to load database-authorized permissions: $e');
    } finally {
      _isLoadingPermissions = false;
    }
  }

  Future<void> refreshPermissions() async {
    await _loadUserPermissionsFromDB();
    notifyListeners();
  }

  Future<void> refreshUserPermissions() async {
    try {
      if (_isRefreshingJWT || _supabase.auth.currentSession == null) return;
      await _forceRefreshJWT();
      await _loadUserPermissionsFromDB();
      notifyListeners();
    } catch (e) {
      debugPrint('❌ Error refreshing permissions: $e');
    }
  }

  Future<void> _forceRefreshJWT({int maxRetries = 3}) async {
    if (_isRefreshingJWT) return;
    final session = _supabase.auth.currentSession;
    if (session == null) return;
    _isRefreshingJWT = true;
    try {
      for (int i = 0; i < maxRetries; i++) {
        await _supabase.auth.refreshSession();
        await Future.delayed(const Duration(milliseconds: 200));
        _currentUser = _supabase.auth.currentUser;
        _loadUserRoleFromJWT();
        if (i < maxRetries - 1) {
          await Future.delayed(const Duration(milliseconds: 500));
        }
      }
      await _loadUserPermissionsFromDB();
    } finally {
      _isRefreshingJWT = false;
    }
  }

  void _initAuthListener() {
    _authSubscription = _supabase.auth.onAuthStateChange.listen((event) async {
      if (event.event == AuthChangeEvent.tokenRefreshed) return;
      _currentUser = event.session?.user;
      if (_currentUser == null) {
        _userProfile = null;
        _cachedCompanyId = null;
        _currentBranch = null;
        _userRole = null;
        _userPermissions = null;
        await _preferences?.remove(_keyCurrentBranch);
        await _preferences?.remove(_keyCurrentBranchId);
        notifyListeners();
        return;
      }
      _loadUserRoleFromJWT();
      if (_currentUser != null && _currentUser!.emailConfirmedAt != null) {
        if (!_isSettingUpUser) {
          final profile = await _supabase
              .from(SupabaseConfig.tableUserProfiles)
              .select('id')
              .eq('id', _currentUser!.id)
              .maybeSingle();
          if (profile == null) {
            await _setupUserIfFirstTime(_currentUser!);
          }
        }
        await _loadUserData();
        await _loadUserPermissionsFromDB();
      }
      notifyListeners();
    });
  }

  // ✅ دالة _loadUserData المعدلة
  Future<void> _loadUserData() async {
    if (_currentUser == null) return;
    try {
      final profile = await _supabase
          .from(SupabaseConfig.tableUserProfiles)
          .select()
          .eq('id', _currentUser!.id)
          .maybeSingle();

      if (profile != null) {
        _userProfile = Map<String, dynamic>.from(profile);
      } else {
        _userProfile = null;
      }

      _cachedCompanyId = _userProfile?['company_id'];

      if (_cachedCompanyId != null && _cachedCompanyId!.isNotEmpty) {
        await LocalStorageService.saveLastCompanyId(_cachedCompanyId!);
        debugPrint('🏢 CompanyId saved from profile: $_cachedCompanyId');
      }

      if (_cachedCompanyId != null && _currentUser != null) {
        final branchService = BranchService();
        _userBranches = await branchService.getUserBranches(_currentUser!.id);

        // Revalidate persisted branch state after every account/company load.
        // SharedPreferences is a cache, never an authorization source.
        if (_currentBranch != null && !await _canUseBranch(_currentBranch!)) {
          await clearCurrentBranch();
        }
        if (_currentBranch == null) {
          await _loadCachedBranch();
          if (_currentBranch != null && !await _canUseBranch(_currentBranch!)) {
            await clearCurrentBranch();
          }

          if (_currentBranch == null && _userBranches.isNotEmpty) {
            await setCurrentBranch(_userBranches.first);
          }

          // The company principal may access all active branches, including
          // the headquarters even when no explicit membership row is needed.
          if (_currentBranch == null && _cachedCompanyId != null) {
            final headquarters =
                await branchService.getHeadquarters(_cachedCompanyId!);
            if (headquarters != null) {
              await setCurrentBranch(headquarters);
            }
          }
        }

        if (_userProfile != null) {
          _userProfile!['assigned_branches'] =
              _userBranches.map((b) => b.toJson()).toList();
        }
      } else {
        // The central platform identity has no tenant context.
        // Clear cached company and branch state from any previous tenant session.
        await LocalStorageService.clearLastCompanyId();
        _userBranches = [];
        _currentBranch = null;
        await _preferences?.remove(_keyCurrentBranch);
        await _preferences?.remove(_keyCurrentBranchId);
      }
    } catch (e) {
      debugPrint('❌ Error loading user data: $e');
    }
  }

  // ============================================================
  // 💱 إدارة companyId
  // ============================================================

  Future<void> setCompanyId(String companyId) async {
    _cachedCompanyId = companyId;
    await LocalStorageService.saveLastCompanyId(companyId);
    debugPrint('🏢 CompanyId set manually: $companyId');
    notifyListeners();
  }

  Future<String?> getCurrentCompanyId() async {
    if (_cachedCompanyId != null && _cachedCompanyId!.isNotEmpty) {
      return _cachedCompanyId;
    }

    final savedId = await LocalStorageService.getLastCompanyId();
    if (savedId != null && savedId.isNotEmpty) {
      _cachedCompanyId = savedId;
      return _cachedCompanyId;
    }

    if (_currentUser != null) {
      try {
        final response = await _supabase
            .from(SupabaseConfig.tableUserProfiles)
            .select('company_id')
            .eq('id', _currentUser!.id)
            .maybeSingle();

        if (response != null && response['company_id'] != null) {
          _cachedCompanyId = response['company_id'] as String?;
          if (_cachedCompanyId != null && _cachedCompanyId!.isNotEmpty) {
            await LocalStorageService.saveLastCompanyId(_cachedCompanyId!);
            return _cachedCompanyId;
          }
        }
      } catch (e) {
        debugPrint('❌ Error fetching companyId from DB: $e');
      }
    }

    return null;
  }

  // ============================================================
  // 👤 إعداد المستخدم لأول مرة (معدل)
  // ============================================================

  Future<void> _setupUserIfFirstTime(User user, {String? planId}) async {
    if (_isSettingUpUser) return;
    _isSettingUpUser = true;
    try {
      final existingCompany = await _supabase
          .from(SupabaseConfig.tableCompanies)
          .select('id')
          .eq('owner_id', user.id)
          .maybeSingle();

      if (existingCompany != null) {
        final existingProfile = await _supabase
            .from(SupabaseConfig.tableUserProfiles)
            .select()
            .eq('id', user.id)
            .maybeSingle();
        if (existingProfile != null) {
          _cachedCompanyId = existingProfile['company_id'];
          await _loadUserData();
          await _loadUserPermissionsFromDB();
          return;
        }
      }

      final existingProfile = await _supabase
          .from(SupabaseConfig.tableUserProfiles)
          .select('id, company_id, role_id, full_name, role')
          .eq('id', user.id)
          .maybeSingle();

      if (existingProfile != null) {
        _cachedCompanyId = existingProfile['company_id'];
        await _loadUserData();
        await _loadUserPermissionsFromDB();
        return;
      }

      await _supabase.auth.refreshSession();
      final refreshedUser = _supabase.auth.currentUser ?? user;

      String fullName =
          refreshedUser.userMetadata?['full_name']?.toString().trim() ??
              refreshedUser.userMetadata?['name']?.toString().trim() ??
              '';

      if (fullName.isEmpty) {
        try {
          final userRecord = await _supabase.rpc(
            'get_user_metadata_name',
            params: {'uid': user.id},
          );
          if (userRecord != null && userRecord.toString().isNotEmpty) {
            fullName = userRecord.toString();
          }
        } catch (_) {}
      }

      if (fullName.isEmpty) {
        fullName = user.email?.split('@').first ?? 'admin'.tr();
      }

      final String companyName =
          refreshedUser.userMetadata?['company_name']?.toString().trim() ??
              'شركة $fullName';

      final companyResponse = await _supabase.rpc(
        'create_company_with_owner',
        params: {
          'p_company_name': companyName,
          'p_owner_email': user.email,
          'p_owner_full_name': fullName,
        },
      );

      if (companyResponse is! Map || companyResponse['company_id'] == null) {
        throw StateError('تعذر إنشاء الشركة عبر المسار الآمن');
      }

      final companyId = companyResponse['company_id'].toString();
      _cachedCompanyId = companyId;
      await LocalStorageService.saveLastCompanyId(companyId);

      if (planId != null && planId.isNotEmpty) {
        await _activateSubscription(companyId, planId);
      }

      // The database RPC creates the company, default entities, protected
      // admin role, viewer role, permissions, and the initial admin profile
      // atomically. Do not recreate these records from the client.
      await _updateUserAppMetadataViaEdgeFunction(user.id, 'admin');
      await _loadUserData();
      await _loadUserPermissionsFromDB();
    } catch (e) {
      debugPrint('❌ Critical error in user setup: $e');
    } finally {
      _isSettingUpUser = false;
    }
  }

  // ============================================================
  // 📦 الاشتراكات والأدوار
  // ============================================================

  Future<void> _activateSubscription(String companyId, String planId) async {
    try {
      final planResponse = await _supabase
          .from('subscription_plans')
          .select()
          .eq('id', planId)
          .maybeSingle();
      if (planResponse == null) return;
      final planType = planResponse['type'] as String? ?? 'monthly';
      final isLifetime = planType == 'lifetime';
      String? endDate;
      if (!isLifetime) {
        final start = DateTime.now();
        final end = planType == 'yearly'
            ? DateTime(start.year + 1, start.month, start.day)
            : DateTime(start.year, start.month + 1, start.day);
        endDate = end.toIso8601String().split('T').first;
      }
      await _supabase.from('company_subscriptions').insert({
        'company_id': companyId,
        'plan_id': planId,
        'status': 'active',
        'start_date': DateTime.now().toIso8601String().split('T').first,
        'end_date': endDate,
        'auto_renew': false,
        'amount_paid': planResponse['price'] ?? 0,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      });
      await _supabase.from('companies').update({
        'subscription_status': 'active',
        'trial_ends_at': null,
        'updated_at': DateTime.now().toIso8601String()
      }).eq('id', companyId);
    } catch (e) {
      debugPrint('❌ Error activating subscription: $e');
    }
  }

  Future<bool> _updateUserAppMetadataViaEdgeFunction(
      String userId, String role) async {
    try {
      final session = _supabase.auth.currentSession;
      final token = session?.accessToken;
      if (token == null) return false;
      final url = Uri.parse(
          '${SupabaseConfig.supabaseUrl}/functions/v1/update-user-metadata-index-ts');
      final response = await http.post(url,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token'
          },
          body: jsonEncode({'user_id': userId, 'role': role}));
      if (response.statusCode == 200) {
        await Future.delayed(const Duration(seconds: 1));
        await _forceRefreshJWT();
        return true;
      }
      return false;
    } catch (e) {
      return false;
    }
  }

  // ============================================================
  // 🔐 المصادقة وإدارة الفروع
  // ============================================================

  Future<bool> _canUseBranch(BranchModel branch) async {
    final user = _currentUser;
    final companyId = _cachedCompanyId;
    final branchId = branch.id;
    if (user == null ||
        companyId == null ||
        companyId.isEmpty ||
        branchId == null ||
        branchId.isEmpty ||
        !branch.isActive ||
        branch.companyId != companyId) {
      return false;
    }

    // Only the registered company principal may select any active branch.
    // Other users must have an explicit active branch assignment.
    final isCompanyPrincipal =
        _userProfile?['user_type']?.toString().toLowerCase() == 'admin';
    if (isCompanyPrincipal) return true;

    return _userBranches.any((assigned) =>
        assigned.id == branchId &&
        assigned.companyId == companyId &&
        assigned.isActive);
  }

  Future<void> setCurrentBranch(BranchModel branch) async {
    if (!await _canUseBranch(branch)) {
      debugPrint('رفض اختيار فرع خارج نطاق الشركة أو إسناد المستخدم');
      return;
    }
    _currentBranch = branch;
    await _preferences?.setString(
        _keyCurrentBranch, jsonEncode(branch.toJson()));
    await _preferences?.setString(_keyCurrentBranchId, branch.id!);
    notifyListeners();
  }

  Future<void> clearCurrentBranch() async {
    _currentBranch = null;
    await _preferences?.remove(_keyCurrentBranch);
    await _preferences?.remove(_keyCurrentBranchId);
    notifyListeners();
  }

  Future<void> refreshCurrentBranch() async {
    if (_currentBranch?.id == null) return;
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableBranches)
          .select()
          .eq('id', _currentBranch!.id!)
          .maybeSingle();
      if (response == null) {
        await clearCurrentBranch();
        return;
      }
      final refreshed = BranchModel.fromJson(response);
      if (!await _canUseBranch(refreshed)) {
        await clearCurrentBranch();
        return;
      }
      _currentBranch = refreshed;
      await _preferences?.setString(_keyCurrentBranch, jsonEncode(response));
      notifyListeners();
    } catch (e) {
      debugPrint('❌ خطأ في تحديث بيانات الفرع: $e');
    }
  }

  Future<void> loadUserBranches() async {
    if (_currentUser == null) return;
    try {
      final branchService = BranchService();
      _userBranches = await branchService.getUserBranches(_currentUser!.id);
      if (_userBranches.length == 1 && _currentBranch == null) {
        await setCurrentBranch(_userBranches.first);
      }
      notifyListeners();
    } catch (e) {
      _userBranches = [];
    }
  }

  Future<bool> switchToBranch(String branchId) async {
    final userId = _currentUser?.id;
    if (userId == null || branchId.isEmpty) return false;
    try {
      final branchService = BranchService();
      final branch = await branchService.getBranchById(branchId);
      if (branch == null || !await _canUseBranch(branch)) return false;

      final isCompanyPrincipal =
          _userProfile?['user_type']?.toString().toLowerCase() == 'admin';
      if (!isCompanyPrincipal) {
        // Persist the switch through the server-side membership check;
        // a client-side branch selection must never grant branch access.
        final switched = await branchService.updateUserCurrentBranch(
          userId: userId,
          branchId: branchId,
        );
        if (!switched) return false;
      }

      await setCurrentBranch(branch);
      return _currentBranch?.id == branchId;
    } catch (e) {
      debugPrint('Branch switch rejected: $e');
      return false;
    }
  }

  // ============================================================
  // 🔐 دوال التسجيل والدخول
  // ============================================================

  Future<bool> signIn({required String email, required String password}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      final response = await _supabase.auth
          .signInWithPassword(email: email.trim(), password: password)
          .timeout(const Duration(seconds: 8));
      _currentUser = response.user;
      _loadUserRoleFromJWT();

      if (_currentUser?.emailConfirmedAt == null) {
        _error = 'confirmEmailMessage'.tr();
        await _supabase.auth.signOut();
        _currentUser = null;
        _isLoading = false;
        notifyListeners();
        return false;
      }

      final profile = await _supabase
          .from(SupabaseConfig.tableUserProfiles)
          .select('id, is_active, company_id')
          .eq('id', _currentUser!.id)
          .maybeSingle()
          .timeout(const Duration(seconds: 5));

      if (profile == null && !_isSettingUpUser) {
        await _setupUserIfFirstTime(_currentUser!);
      } else if (profile != null) {
        if (profile['is_active'] != true) {
          _error = 'tr_local_9bcc9c'.tr();
          await _supabase.auth.signOut();
          _currentUser = null;
          _isLoading = false;
          notifyListeners();
          return false;
        }
        final companyId = profile['company_id'];
        if (companyId != null) {
          _cachedCompanyId = companyId;
          await LocalStorageService.saveLastCompanyId(companyId);
          debugPrint('🏢 CompanyId saved after signIn: $companyId');

          final company = await _supabase
              .from(SupabaseConfig.tableCompanies)
              .select('is_active')
              .eq('id', companyId)
              .maybeSingle()
              .timeout(const Duration(seconds: 5));
          if (company == null || company['is_active'] != true) {
            _error = 'tr_local_a5f79f'.tr();
            await _supabase.auth.signOut();
            _currentUser = null;
            _isLoading = false;
            notifyListeners();
            return false;
          }
        }
      }

      await _loadUserData();
      await _loadUserPermissionsFromDB();
      await _persistOfflineAuthCache(password: password);
      _offlineSession = false;
      _isLoading = false;
      notifyListeners();

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (navigatorKey.currentContext != null) {
          Navigator.of(navigatorKey.currentContext!, rootNavigator: true)
              .pushNamedAndRemoveUntil('/dashboard', (route) => false);
        }
      });

      return true;
    } catch (e) {
      // Never turn invalid credentials, disabled accounts, or RLS denials
      // into an offline bypass. Local unlock is permitted only on transport
      // failure, and only with the last device-verified password.
      final networkUnavailable = _isNetworkUnavailable(e);
      final unlocked = networkUnavailable
          ? await _tryOfflineSignIn(email: email, password: password)
          : false;
      if (unlocked) {
        _isLoading = false;
        notifyListeners();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (navigatorKey.currentContext != null) {
            Navigator.of(navigatorKey.currentContext!, rootNavigator: true)
                .pushNamedAndRemoveUntil('/dashboard', (route) => false);
          }
        });
        return true;
      }
      _error = _getErrorMessage(e.toString());
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  bool _isNetworkUnavailable(Object error) {
    final message = error.toString().toLowerCase();
    return const [
      'socketexception',
      'authretryablefetchexception',
      'failed host lookup',
      'network is unreachable',
      'connection refused',
      'connection reset',
      'clientexception',
      'handshakeexception',
      'connection timed out',
      'timeoutexception',
      'failed to fetch',
      'xmlhttprequest error',
      'network_error',
    ].any(message.contains);
  }

  Future<void> _persistOfflineAuthCache({String? password}) async {
    final user = _currentUser;
    final companyId = _cachedCompanyId;
    if (user == null || companyId == null || companyId.isEmpty) return;
    final profile = Map<String, dynamic>.from(_userProfile ?? {});
    profile['assigned_branches'] =
        _userBranches.map((b) => b.toJson()).toList();
    try {
      if (password != null) {
        await OfflineAuthCache.instance.save(
          email: user.email ?? '',
          password: password,
          userId: user.id,
          companyId: companyId,
          profile: profile,
          role: _userRole ?? 'user',
          permissions: _userPermissions ?? const <String>[],
          emailConfirmed: isEmailConfirmed,
        );
      } else {
        // Refresh authorization/profile snapshots without changing the
        // previously stored password verifier.
        await OfflineAuthCache.instance.updateSnapshot(
          userId: user.id,
          companyId: companyId,
          profile: profile,
          role: _userRole ?? 'user',
          permissions: _userPermissions ?? const <String>[],
          emailConfirmed: isEmailConfirmed,
        );
      }
    } catch (error) {
      // Secure storage is optional on unsupported targets (for example web);
      // it must never turn a successful online login into a failed login.
      debugPrint('Offline auth cache could not be saved: $error');
    }
  }

  Future<bool> _restoreOfflineSnapshot({String? expectedUserId}) async {
    final record = await OfflineAuthCache.instance.read();
    if (record == null ||
        (expectedUserId != null && record['user_id'] != expectedUserId) ||
        (_currentUser?.email != null &&
            record['email'] != _currentUser!.email!.trim().toLowerCase())) {
      return false;
    }
    final profile = Map<String, dynamic>.from(record['profile'] as Map);
    final companyId = record['company_id']?.toString();
    // A snapshot is accepted only when its user, tenant and active profile
    // agree. A stale or malformed tenant context must fail closed.
    if (profile['is_active'] != true ||
        companyId == null ||
        companyId.isEmpty ||
        profile['company_id']?.toString() != companyId ||
        record['email_confirmed'] != true ||
        record['role'] is! String ||
        (record['permissions'] is! List)) {
      return false;
    }
    _cachedCompanyId = companyId;
    _userProfile = profile;
    _offlineSession = true;
    _userRole = record['role']?.toString() ?? 'user';
    _userPermissions = (record['permissions'] as List? ?? const [])
        .map((value) => value.toString())
        .toList();
    _userBranches = ((profile['assigned_branches'] as List?) ?? const [])
        .whereType<Map>()
        .map((value) => BranchModel.fromJson(Map<String, dynamic>.from(value)))
        .toList();
    await LocalStorageService.saveLastCompanyId(companyId);
    _currentUser ??= User.fromJson({
      'id': record['user_id'],
      'app_metadata': <String, dynamic>{},
      'user_metadata': <String, dynamic>{},
      'aud': 'authenticated',
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'email': record['email'],
      'email_confirmed_at': record['email_confirmed'] == true
          ? DateTime.now().toUtc().toIso8601String()
          : null,
    });
    _isInitialized = true;
    return true;
  }

  Future<bool> _tryOfflineSignIn({
    required String email,
    required String password,
  }) async {
    final valid = await OfflineAuthCache.instance.verify(email, password);
    if (!valid) return false;
    final record = await OfflineAuthCache.instance.read();
    if (record == null ||
        (_currentUser != null && _currentUser!.id != record['user_id'])) {
      return false;
    }
    final restored = await _restoreOfflineSnapshot(
      expectedUserId: _currentUser?.id,
    );
    if (!restored || !isEmailConfirmed) return false;
    debugPrint(
        'Offline login unlocked from the last verified device snapshot.');
    return true;
  }

  // ============================================================
  // 🔐 التسجيل - الطريقة القديمة (للتوافق مع الكود القديم)
  // ============================================================

  Future<Map<String, dynamic>> signUp({
    required String email,
    required String password,
    required String fullName,
    required String companyName,
    String? planId,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      if (fullName.trim().isEmpty) throw Exception('full_name_required'.tr());
      final response = await _supabase.auth.signUp(
          email: email.trim(),
          password: password,
          data: {
            'full_name': fullName.trim(),
            'company_name': companyName.trim(),
            'plan_id': planId ?? ''
          },
          emailRedirectTo: _getRedirectUrl());
      if (response.user == null) throw Exception('failed_to_create_user'.tr());
      _isLoading = false;
      notifyListeners();
      return {
        'success': true,
        'message': 'tr_local_c00792'.tr(),
        'email': email,
      };
    } catch (e) {
      _error = _getErrorMessage(e.toString());
      _isLoading = false;
      notifyListeners();
      return {'success': false, 'message': _error};
    }
  }

  // ============================================================
  // 🔐 التسجيل - الطريقة الجديدة (باستخدام RPC)
  // ============================================================

  /// ✅ تسجيل مالك جديد للشركة (باستخدام create_company_with_owner RPC)
  Future<Map<String, dynamic>> signUpOwner({
    required String email,
    required String password,
    required String fullName,
    required String companyName,
    required String currencyCode,
    required String language,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      if (language != 'ar' && language != 'en') {
        throw Exception('لغة الشركة المختارة غير صالحة');
      }

      // Validate the manager's explicit base-currency choice before creating
      // an Auth user, so invalid currency data cannot leave an orphan account.
      final currencyData = await _supabase
          .from('currencies')
          .select('id, code, name, name_ar, symbol')
          .eq('code', currencyCode.trim().toUpperCase())
          .eq('is_active', true)
          .maybeSingle();

      if (currencyData == null) {
        throw Exception('العملة المختارة غير موجودة أو غير نشطة');
      }
      final selectedCurrencyCode = currencyData['code'].toString();

      // 1. تسجيل المستخدم في Supabase Auth
      final response = await _supabase.auth.signUp(
        email: email.trim(),
        password: password,
        data: {
          'full_name': fullName.trim(),
          'company_name': companyName.trim(),
        },
        emailRedirectTo: _getRedirectUrl(),
      );

      if (response.user == null) {
        throw Exception('failed_to_create_user'.tr());
      }

      // 2. انتظار إنشاء الحساب في auth.users
      await Future.delayed(const Duration(seconds: 1));

      // 3. تسجيل الدخول للحصول على session صالح
      await _supabase.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );

      // 4. تنفيذ RPC لإنشاء الشركة والمالك
      final result = await _supabase.rpc(
        'create_company_with_owner',
        params: {
          'p_company_name': companyName.trim(),
          'p_owner_email': email.trim(),
          'p_owner_full_name': fullName.trim(),
          'p_base_currency_code': selectedCurrencyCode,
        },
      );

      if (result == null) {
        throw Exception('tr_local_779b56'.tr());
      }

      // 5. Verify that the RPC created all currency records from the
      // selected base currency. Currency is not patched in a second request.
      final companyId = result['company_id']?.toString();
      if (companyId == null || companyId.isEmpty) {
        throw Exception('لم يتم إرجاع معرّف الشركة من عملية الإنشاء');
      }

      final companyData = await _supabase
          .from('companies')
          .select('currency_code')
          .eq('id', companyId)
          .single();
      final settingsData = await _supabase
          .from('company_settings')
          .select('base_currency_id, base_currency_code')
          .eq('company_id', companyId)
          .single();

      if (companyData['currency_code'] != selectedCurrencyCode ||
          settingsData['base_currency_id']?.toString() !=
              currencyData['id'].toString() ||
          settingsData['base_currency_code'] != selectedCurrencyCode ||
          result['base_currency_code'] != selectedCurrencyCode) {
        throw Exception(
            'Company registration did not persist the selected base currency consistently');
      }

      // Save only the non-financial company language/name preferences here.
      // The base currency was committed atomically by create_company_with_owner.
      bool settingsSaved = true;
      String? settingsWarning;
      try {
        await _supabase.from('company_settings').update({
          'company_name': companyName.trim(),
          'language': language,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('company_id', companyId);
      } catch (settingsError) {
        settingsSaved = false;
        settingsWarning =
            'تم إنشاء الحساب والشركة بالعملة المختارة، لكن تعذر حفظ لغة الشركة. '
            'يمكن ضبط اللغة لاحقاً من إعدادات الشركة. السبب: $settingsError';
        debugPrint('Company language save failed: $settingsError');
      }

      // 6. تحديث البيانات المحلية بعد إنشاء الشركة
      _currentUser = _supabase.auth.currentUser;
      _loadUserRoleFromJWT();
      await _loadUserData();
      await _loadUserPermissionsFromDB();
      await _persistOfflineAuthCache(password: password);

      _isLoading = false;
      notifyListeners();

      return {
        'success': true,
        'message': 'tr_local_3bff18'.tr(),
        'company_id': result['company_id'],
        'owner_id': result['owner_id'],
        'settings_saved': settingsSaved,
        if (!settingsSaved) 'warning': settingsWarning,
      };
    } catch (e) {
      _error = _getErrorMessage(e.toString());
      _isLoading = false;
      notifyListeners();
      return {
        'success': false,
        'message': _error,
      };
    }
  }

  // ============================================================
  // 🛠️ دوال مساعدة
  // ============================================================

  String? _getRedirectUrl() =>
      kIsWeb ? '${Uri.base.origin}/' : 'io.supabase.flutter://login-callback';

  String _getErrorMessage(String error) {
    if (error.contains('Invalid login credentials')) {
      return 'tr_local_417506'.tr();
    }
    if (error.contains('Email not confirmed')) {
      return 'emailNotConfirmed'.tr();
    }
    if (error.contains('User already registered')) {
      return 'tr_local_4b408b'.tr();
    }
    if (error.contains('Password should be at least 6 characters')) {
      return 'password_min_length'.tr();
    }
    if (error.contains('Invalid email')) {
      return 'tr_local_445e75'.tr();
    }
    return 'tr_local_201cac'.tr();
  }

  // ============================================================
  // 📧 تأكيد البريد الإلكتروني
  // ============================================================

  Future<bool> resendConfirmationEmail(String email) async {
    try {
      await _supabase.auth.resend(
          type: OtpType.signup,
          email: email.trim(),
          emailRedirectTo: _getRedirectUrl());
      return true;
    } catch (e) {
      return false;
    }
  }

  Future<bool> checkEmailConfirmation() async {
    if (_currentUser == null) return false;
    try {
      await _supabase.auth.refreshSession();
      _currentUser = _supabase.auth.currentUser;
      _loadUserRoleFromJWT();
      final isConfirmed = _currentUser?.emailConfirmedAt != null;
      if (isConfirmed) {
        final existingProfile = await _supabase
            .from(SupabaseConfig.tableUserProfiles)
            .select('id')
            .eq('id', _currentUser!.id)
            .maybeSingle();
        if (existingProfile == null && !_isSettingUpUser) {
          final planId = _currentUser?.userMetadata?['plan_id'] as String?;
          await _setupUserIfFirstTime(_currentUser!, planId: planId);
        }
        await _loadUserData();
        await _loadUserPermissionsFromDB();
      }
      notifyListeners();
      return isConfirmed;
    } catch (e) {
      return false;
    }
  }

  // ============================================================
  // 🔐 تسجيل الخروج
  // ============================================================

  Future<void> signOut() async {
    _isLoading = true;
    notifyListeners();
    try {
      // Supabase sign-out clears its local session; the local unlock cache is
      // cleared even if the SDK has no online session (offline-only login).
      await _supabase.auth.signOut();
    } catch (e) {
      debugPrint('Supabase sign-out completed with a local/offline error: $e');
    }
    await OfflineAuthCache.instance.clear();
    _currentUser = null;
    _offlineSession = false;
    _userProfile = null;
    _cachedCompanyId = null;
    _currentBranch = null;
    _userBranches = [];
    _userRole = null;
    _userPermissions = null;
    _isInitialized = false;
    _isSettingUpUser = false;
    _isRefreshingJWT = false;
    await _preferences?.remove(_keyCurrentBranch);
    await _preferences?.remove(_keyCurrentBranchId);
    await LocalStorageService.clearLastCompanyId();
    _isLoading = false;
    notifyListeners();
  }

  // ============================================================
  // 👤 إدارة الملف الشخصي
  // ============================================================

  Future<Map<String, dynamic>?> getUserProfile() async {
    if (_userProfile != null) return _userProfile;
    await _loadUserData();
    return _userProfile;
  }

  Future<bool> updateUserProfile({
    required String fullName,
    String? phone,
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return false;
    try {
      await _supabase.from(SupabaseConfig.tableUserProfiles).update({
        'full_name': fullName,
        'phone': phone,
        'updated_at': DateTime.now().toIso8601String()
      }).eq('id', user.id);
      await _loadUserData();
      return true;
    } catch (e) {
      return false;
    }
  }

  /// ✅ تحديث ملف المستخدم
  Future<void> refreshUserProfile() async {
    await _loadUserData();
    notifyListeners();
  }

  // ============================================================
  // 🔐 كلمة المرور
  // ============================================================

  Future<bool> changePassword({required String newPassword}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await _supabase.auth.updateUser(UserAttributes(password: newPassword));
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = _getErrorMessage(e.toString());
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> resetPassword(String email) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await _supabase.auth
          .resetPasswordForEmail(email.trim(), redirectTo: _getRedirectUrl());
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = _getErrorMessage(e.toString());
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ============================================================
  // 🔐 تسجيل الدخول عبر Google
  // ============================================================

  Future<bool> signInWithGoogle() async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await _supabase.auth
          .signInWithOAuth(OAuthProvider.google, redirectTo: _getRedirectUrl());
      return true;
    } catch (e) {
      _error = 'failed_google_login'.tr();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ============================================================
  // 🧹 التنظيف
  // ============================================================

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }
}
