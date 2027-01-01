// lib/screens/pos/open_session_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/pos_service.dart';
import '../../services/auth_service.dart';
import '../../services/warehouse_service.dart';
import '../../services/branch_service.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../models/warehouse_model.dart';
import '../../models/branch_model.dart';
import '../../utils/theme_helper.dart';
import 'pos_screen.dart';

class OpenSessionScreen extends StatefulWidget {
  const OpenSessionScreen({super.key});

  @override
  State<OpenSessionScreen> createState() => _OpenSessionScreenState();
}

class _OpenSessionScreenState extends State<OpenSessionScreen>
    with WidgetsBindingObserver {
  final _balanceController = TextEditingController(text: '0');
  List<WarehouseModel> _warehouses = [];
  List<BranchModel> _branches = [];
  String? _selectedWarehouseId;
  String? _selectedBranchId;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadWarehouses();
    _loadBranches();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _balanceController.dispose();
    super.dispose();
  }

  // ✅ الاستماع لتغييرات اللغة
  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadWarehouses() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final warehouseService =
        Provider.of<WarehouseService>(context, listen: false);
    final companyId = await authService.getCurrentCompanyId();
    if (!mounted) return;
    if (companyId != null) {
      final warehouses = await warehouseService.getWarehouses(companyId);
      if (mounted) {
        setState(() {
          _warehouses = warehouses;
          if (warehouses.isNotEmpty) _selectedWarehouseId = warehouses.first.id;
        });
      }
    }
  }

  Future<void> _loadBranches() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final companyId = await authService.getCurrentCompanyId();
    if (companyId != null) {
      final branchService = BranchService();
      final branches = await branchService.getActiveBranches(companyId);
      if (mounted) {
        setState(() {
          _branches = branches;
          if (branches.isNotEmpty) _selectedBranchId = branches.first.id;
        });
      }
    }
  }

  Future<void> _openSession() async {
    if (_selectedBranchId == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('select_branch'.tr()), backgroundColor: Colors.orange));
      return;
    }
    if (_selectedWarehouseId == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('select_warehouse'.tr()),
          backgroundColor: Colors.orange));
      return;
    }
    setState(() => _isLoading = true);

    final authService = Provider.of<AuthService>(context, listen: false);
    final posService = Provider.of<PosService>(context, listen: false);
    final companyId = await authService.getCurrentCompanyId();
    final userId = authService.currentUser?.id;
    if (companyId == null || userId == null) return;

    final result = await posService.openSession(
      companyId: companyId,
      branchId: _selectedBranchId!,
      warehouseId: _selectedWarehouseId!,
      cashierId: userId,
      openingBalance: double.tryParse(_balanceController.text) ?? 0,
    );

    if (mounted) {
      if (result.isSuccess) {
        Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const PosScreen()));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(result.failureOrThrow.message),
            backgroundColor: Colors.red));
      }
      setState(() => _isLoading = false);
    }
  }

  // ✅ الحصول على SettingsProvider بسهولة
  SettingsProvider get _settings => context.settingsProvider;

  @override
  Widget build(BuildContext context) {
    // ✅ استخدام settingsProvider بدلاً من watch
    final settings = _settings;
    final permissionProvider = context.watch<PermissionProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;
    const secondaryColor = ThemeHelper.secondaryColor;

    final canOpenSession =
        permissionProvider.hasPermission('pos.open_session') ||
            permissionProvider.hasPermission('pos.create') ||
            permissionProvider.isAdmin;
    final canViewPos = permissionProvider.hasPermission('pos.view') ||
        permissionProvider.isAdmin;

    if (!canViewPos && !canOpenSession) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
            title: Text('open_session'.tr()),
            centerTitle: true,
            backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
            elevation: 0),
        body: Center(
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.lock_outline,
              size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
          const SizedBox(height: 16),
          Text('permission_denied_pos'.tr(),
              style:
                  TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
          const SizedBox(height: 8),
          Text('permission_denied_message'.tr(),
              style: TextStyle(
                  color: isDark ? Colors.grey[500] : Colors.grey[600])),
        ])),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('open_new_session'.tr()),
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        // ✅ عرض العملة في AppBar
        actions: [
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
      body: Center(
        child: Container(
          width: 400,
          padding: const EdgeInsets.all(24),
          child: Card(
            color: isDark ? ThemeHelper.darkCard : Colors.white,
            elevation: isDark ? 4 : 2,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.point_of_sale, size: 64, color: primaryColor),
                const SizedBox(height: 16),
                Text('open_session_title'.tr(),
                    style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87)),
                const SizedBox(height: 24),
                // ✅ بطاقة العملة الحالية
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                      gradient: LinearGradient(
                          colors: isDark
                              ? [
                                  primaryColor.withValues(alpha: 0.9),
                                  secondaryColor.withValues(alpha: 0.9)
                                ]
                              : [
                                  primaryColor.withValues(alpha: 0.8),
                                  secondaryColor.withValues(alpha: 0.8)
                                ]),
                      borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(8)),
                        child: const Icon(Icons.currency_exchange,
                            color: Colors.white, size: 20)),
                    const SizedBox(width: 12),
                    Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('base_currency'.tr(),
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 12)),
                          // ✅ عرض العملة الحالية
                          Text(
                              '${settings.currencyCode} (${settings.currencySymbol})',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold)),
                        ]),
                  ]),
                ),
                // ✅ اختيار الفرع
                DropdownButtonFormField<String>(
                  initialValue: _selectedBranchId,
                  decoration: InputDecoration(
                    labelText: 'branch'.tr(),
                    labelStyle:
                        TextStyle(color: isDark ? Colors.grey[400] : null),
                    prefixIcon: Icon(Icons.store,
                        color: isDark ? Colors.grey[400] : null),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                            color: isDark
                                ? Colors.grey[700]!
                                : Colors.grey[300]!)),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                  ),
                  dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87),
                  items: _branches
                      .map((b) => DropdownMenuItem(
                          value: b.id,
                          // ✅ استخدام displayName المترجم
                          child: Text(b.displayName)))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedBranchId = v),
                ),
                const SizedBox(height: 16),
                // ✅ اختيار المستودع
                DropdownButtonFormField<String>(
                  initialValue: _selectedWarehouseId,
                  decoration: InputDecoration(
                    labelText: 'warehouse'.tr(),
                    labelStyle:
                        TextStyle(color: isDark ? Colors.grey[400] : null),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                            color: isDark
                                ? Colors.grey[700]!
                                : Colors.grey[300]!)),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                  ),
                  dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87),
                  items: _warehouses
                      .map((w) =>
                          DropdownMenuItem(value: w.id, child: Text(w.name)))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedWarehouseId = v),
                ),
                const SizedBox(height: 16),
                // ✅ الرصيد الافتتاحي
                TextFormField(
                  controller: _balanceController,
                  style:
                      TextStyle(color: isDark ? Colors.white : Colors.black87),
                  decoration: InputDecoration(
                    labelText: 'opening_balance'.tr(),
                    labelStyle:
                        TextStyle(color: isDark ? Colors.grey[400] : null),
                    // ✅ عرض رمز العملة
                    suffixText: settings.currencySymbol,
                    suffixStyle: TextStyle(
                        color: isDark ? Colors.grey[400] : Colors.grey[600]),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(
                            color: isDark
                                ? Colors.grey[700]!
                                : Colors.grey[300]!)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: primaryColor, width: 2)),
                    filled: true,
                    fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 24),
                // ✅ زر فتح الجلسة
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed:
                        _isLoading || !canOpenSession ? null : _openSession,
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
                        disabledBackgroundColor:
                            primaryColor.withValues(alpha: 0.6),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        elevation: isDark ? 2 : 4),
                    child: _isLoading
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : Text('open_session_btn'.tr(),
                            style: const TextStyle(
                                fontSize: 18, color: Colors.white)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
