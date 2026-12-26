// lib/providers/branch_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/auth_service.dart';
import '../services/branch_service.dart';
import '../models/branch_model.dart';

import 'package:easy_localization/easy_localization.dart';
class BranchProvider extends ChangeNotifier {
  final AuthService _authService;
  final BranchService _branchService;

  // الحالة الداخلية
  List<BranchModel> _userBranches = [];
  BranchModel? _currentBranch;
  bool _isLoading = false;
  String? _error;

  // Getters
  List<BranchModel> get userBranches => _userBranches;
  BranchModel? get currentBranch => _currentBranch;
  bool get isLoading => _isLoading;
  String? get error => _error;

  // دوال مساعدة
  bool get hasMultipleBranches => _userBranches.length > 1;
  bool get hasSingleBranch => _userBranches.length == 1;
  bool get hasAnyBranch => _userBranches.isNotEmpty;
  String get currentBranchName => _currentBranch?.displayName ?? 'not_specified'.tr();
  String? get currentBranchId => _currentBranch?.id;

  // الحصول على الفرع الافتراضي (المقر الرئيسي أو الأول)
  BranchModel? get defaultBranch {
    if (_userBranches.isEmpty) return null;
    //優先 اختيار المقر الرئيسي
    final headquarters = _userBranches.firstWhere(
      (b) => b.isHeadquarters,
      orElse: () => _userBranches.first,
    );
    return headquarters;
  }

  BranchProvider({
    required AuthService authService,
    required BranchService branchService,
  })  : _authService = authService,
        _branchService = branchService {
    _loadInitialData();
  }

  // تحميل البيانات الأولية
  Future<void> _loadInitialData() async {
    await loadUserBranches();
  }

  // تحميل فروع المستخدم من قاعدة البيانات
  Future<void> loadUserBranches() async {
    final user = _authService.currentUser;
    if (user == null) {
      _userBranches = [];
      _currentBranch = null;
      notifyListeners();
      return;
    }

    _setLoading(true);
    _clearError();

    try {
      _userBranches = await _branchService.getUserBranches(user.id);

      // إذا كان المستخدم لديه فرع واحد فقط، اختره تلقائياً
      if (_userBranches.length == 1 && _currentBranch == null) {
        await setCurrentBranch(_userBranches.first);
      }

      notifyListeners();
    } catch (e) {
      _setError('خطأ في تحميل الفروع: $e');
    } finally {
      _setLoading(false);
    }
  }

  // تعيين الفرع الحالي
  Future<bool> setCurrentBranch(BranchModel branch) async {
    final user = _authService.currentUser;
    if (user == null) return false;

    _setLoading(true);
    _clearError();

    try {
      // تحديث الفرع الحالي في قاعدة البيانات
      final success = await _branchService.updateUserCurrentBranch(
        userId: user.id,
        branchId: branch.id!,
      );

      if (success) {
        _currentBranch = branch;
        notifyListeners();
        return true;
      } else {
        _setError('tr_local_1d3e7d'.tr());
        return false;
      }
    } catch (e) {
      _setError('خطأ في تعيين الفرع: $e');
      return false;
    } finally {
      _setLoading(false);
    }
  }

  // تبديل الفرع (اختصار لـ setCurrentBranch)
  Future<bool> switchToBranch(String branchId) async {
    final branch = _userBranches.firstWhere(
      (b) => b.id == branchId,
      orElse: () => throw Exception('tr_local_b058c6'.tr()),
    );
    return await setCurrentBranch(branch);
  }

  // التحقق مما إذا كان المستخدم لديه صلاحية لفرع معين
  bool hasAccessToBranch(String branchId) {
    return _userBranches.any((b) => b.id == branchId);
  }

  // الحصول على فرع بالمعرف
  BranchModel? getBranchById(String branchId) {
    try {
      return _userBranches.firstWhere((b) => b.id == branchId);
    } catch (e) {
      return null;
    }
  }

  // تحديث قائمة الفروع (مثلاً بعد إضافة فرع جديد للمستخدم)
  Future<void> refreshBranches() async {
    await loadUserBranches();
  }

  // إعادة تعيين الحالة (عند تسجيل الخروج)
  void reset() {
    _userBranches = [];
    _currentBranch = null;
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  // دوال مساعدة داخلية
  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  void _setError(String error) {
    _error = error;
    notifyListeners();
  }

  void _clearError() {
    _error = null;
  }
}
