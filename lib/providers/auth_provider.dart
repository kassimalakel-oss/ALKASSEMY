// lib/providers/auth_provider.dart
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/auth_service.dart';
import '../models/user_model.dart';
import '../models/branch_model.dart';
import '../models/company_model.dart';

class AuthProvider extends ChangeNotifier {
  final AuthService _authService = AuthService();

  bool _isLoading = false;
  String? _error;

  AuthProvider() {
    _initialize();
  }

  // ============================================================
  // ✅ Getters الأساسية
  // ============================================================

  bool get isLoading => _isLoading || _authService.isLoading;
  String? get error => _error ?? _authService.error;
  bool get isAuthenticated => _authService.currentUser != null;

  // ✅ المستخدم الحالي
  User? get currentUser => _authService.currentUser;

  // ✅ userProfile - نحوله من Map إلى UserProfileModel
  UserProfileModel? get userProfile {
    final profile = _authService.userProfile;
    if (profile == null) return null;
    return UserProfileModel.fromJson(profile);
  }

  // ✅ currentCompany - نجلبه من _authService.companyId ثم نبحث عنه
  CompanyModel? get currentCompany {
    final companyId = _authService.companyId;
    if (companyId == null) return null;
    // يمكننا إضافة منطق لجلب الشركة من قاعدة البيانات أو من cache
    return null; // مؤقتاً، سيتم تحسينه لاحقاً
  }

  String? get companyId => _authService.companyId;
  String? get currentBranchId => _authService.currentBranchId;

  // ✅ نموذج المستخدم (للتوافق مع الكود القديم)
  UserProfileModel? get currentUserProfile {
    final profile = _authService.userProfile;
    if (profile == null) return null;
    return UserProfileModel.fromJson(profile);
  }

  // ✅ الصلاحيات والدور
  String? get userRole => _authService.userRole;
  List<String> get userPermissions => _authService.userPermissions ?? [];

  // ✅ ✅ ✅ تعريفات المستخدم الصحيحة (معدلة)
  bool get isSuperAdmin => _authService.isSuperAdmin;
  bool get isOwner => _authService.isOwner;      // فقط مالك النظام
  bool get isAdmin => _authService.isAdmin;      // مالك شركة أو مالك النظام
  bool get isUser => _authService.isUser;        // مستخدم عادي

  // ✅ الفروع
  List<BranchModel> get userBranches => _authService.userBranches;
  BranchModel? get currentBranch => _authService.currentBranch;
  bool get hasMultipleBranches => _authService.hasMultipleBranches;
  bool get hasAnyBranch => _authService.hasAnyBranch;
  String get currentBranchName => _authService.currentBranchName;

  // ============================================================
  // ✅ دوال التحقق من الصلاحيات
  // ============================================================

  bool hasPermission(String permission) =>
      _authService.hasPermission(permission);

  bool hasAnyPermission(List<String> permissions) =>
      _authService.hasAnyPermission(permissions);

  bool hasAllPermissions(List<String> permissions) =>
      _authService.hasAllPermissions(permissions);

  // ============================================================
  // 🚀 التهيئة
  // ============================================================

  Future<void> _initialize() async {
    _isLoading = true;
    notifyListeners();

    await _authService.initialize();

    _isLoading = false;
    notifyListeners();
  }

  // ============================================================
  // 🔐 المصادقة - التسجيل (NEW)
  // ============================================================

  /// ✅ تسجيل مالك جديد للشركة
  Future<Map<String, dynamic>> signUpOwner({
    required String email,
    required String password,
    required String fullName,
    required String companyName,
    required String currencyCode,
    required String language,
  }) async {
    _error = null;
    _isLoading = true;
    notifyListeners();

    final result = await _authService.signUpOwner(
      email: email,
      password: password,
      fullName: fullName,
      companyName: companyName,
      currencyCode: currencyCode,
      language: language,
    );

    _isLoading = false;
    if (result['success'] != true) {
      _error = result['message'];
    }
    notifyListeners();

    return result;
  }

  // ============================================================
  // 🔐 المصادقة - تسجيل الدخول
  // ============================================================

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    _error = null;
    _isLoading = true;
    notifyListeners();

    final success = await _authService.signIn(
      email: email,
      password: password,
    );

    _isLoading = false;
    if (!success) {
      _error = _authService.error;
    }
    notifyListeners();

    return success;
  }

  // ============================================================
  // 🔐 المصادقة - تسجيل الخروج
  // ============================================================

  Future<void> signOut() async {
    _isLoading = true;
    notifyListeners();

    await _authService.signOut();

    _error = null;
    _isLoading = false;
    notifyListeners();
  }

  // ============================================================
  // 📧 تأكيد البريد الإلكتروني
  // ============================================================

  /// ✅ إعادة إرسال رابط تأكيد البريد الإلكتروني
  Future<bool> resendConfirmationEmail(String email) async {
    try {
      await _authService.resendConfirmationEmail(email);
      return true;
    } catch (e) {
      return false;
    }
  }

  /// ✅ التحقق من تأكيد البريد الإلكتروني
  Future<bool> checkEmailConfirmation() async {
    try {
      await _authService.checkEmailConfirmation();
      return true;
    } catch (e) {
      return false;
    }
  }

  // ============================================================
  // 👤 إدارة الملف الشخصي
  // ============================================================

  Future<bool> updateProfile({
    required String fullName,
    String? phone,
  }) async {
    final success = await _authService.updateUserProfile(
      fullName: fullName,
      phone: phone,
    );
    if (success) {
      notifyListeners();
    }
    return success;
  }

  // ============================================================
  // 🔐 كلمة المرور
  // ============================================================

  Future<bool> changePassword({required String newPassword}) async {
    return await _authService.changePassword(newPassword: newPassword);
  }

  Future<bool> resetPassword(String email) async {
    return await _authService.resetPassword(email);
  }

  // ============================================================
  // 🏢 إدارة الفروع
  // ============================================================

  Future<void> loadUserBranches() async {
    await _authService.loadUserBranches();
    notifyListeners();
  }

  Future<bool> switchToBranch(String branchId) async {
    final success = await _authService.switchToBranch(branchId);
    if (success) {
      notifyListeners();
    }
    return success;
  }

  Future<bool> selectBranch(BranchModel branch) async {
    return await switchToBranch(branch.id!);
  }

  // ============================================================
  // 🔄 تحديث الصلاحيات
  // ============================================================

  Future<void> refreshPermissions() async {
    await _authService.refreshPermissions();
    notifyListeners();
  }

  Future<void> refreshUserProfile() async {
    await _authService.refreshUserProfile();
    notifyListeners();
  }

  // ============================================================
  // 🛠️ دوال مساعدة
  // ============================================================

  /// ✅ جلب معرف الشركة الحالي
  Future<String?> getCurrentCompanyId() async {
    return _authService.companyId;
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  // ============================================================
  // 🧹 التنظيف
  // ============================================================

  @override
  void dispose() {
    _authService.dispose();
    super.dispose();
  }
}