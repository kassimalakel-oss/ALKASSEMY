// lib/screens/company/branches_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/branch_service.dart';
import '../../models/branch_model.dart';
import '../../utils/theme_helper.dart';
import 'branch_form_screen.dart';
import 'branch_selection_screen.dart';

class BranchesScreen extends StatefulWidget {
  const BranchesScreen({super.key});

  @override
  State<BranchesScreen> createState() => _BranchesScreenState();
}

class _BranchesScreenState extends State<BranchesScreen> {
  List<BranchModel> _branches = [];
  bool _isLoading = true;
  String? _error;
  String? _companyId;
  BranchModel? _currentBranch;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final branchService = Provider.of<BranchService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;
      _currentBranch = authService.currentBranch;

      if (_companyId != null) {
        final branches = await branchService.getBranches(_companyId!);
        if (mounted) setState(() => _branches = branches);
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _switchBranch() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const BranchSelectionScreen()),
    );
    if (result == true && mounted) _loadData();
  }

  void _addBranch() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const BranchFormScreen()),
    );
    if (result == true && mounted) {
      _loadData();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('branch_added_successfully'.tr()),
          backgroundColor: ThemeHelper.successColor,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    }
  }

  void _editBranch(BranchModel branch) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => BranchFormScreen(branch: branch)),
    );
    if (result == true && mounted) _loadData();
  }

  Future<void> _deleteBranch(BranchModel branch) async {
    if (branch.isHeadquarters) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('cannot_delete_headquarters'.tr()),
          backgroundColor: ThemeHelper.warningColor,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        title: Row(
          children: [
            const Icon(Icons.warning_rounded,
                color: ThemeHelper.errorColor, size: 28),
            const SizedBox(width: 12),
            Text(
              'confirm_delete'.tr(),
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        content: Text(
          'delete_branch_confirmation'.tr(args: [branch.displayName]),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 16,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            child: Text('cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: ThemeHelper.errorColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text('delete'.tr()),
          ),
        ],
      ),
    );

    if (confirm == true && branch.id != null && mounted) {
      final branchService = Provider.of<BranchService>(context, listen: false);
      final success = await branchService.deleteBranch(branch.id!);
      if (success && mounted) {
        _loadData();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('branch_deleted_successfully'.tr()),
            backgroundColor: ThemeHelper.successColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    }
  }

  // ============================================================
  // ✅ بناء بطاقة الفرع
  // ============================================================
  Widget _buildBranchCard(
      BranchModel branch, int index, bool isCurrent, bool isDark) {
    final pc = Theme.of(context).colorScheme.onSurfaceVariant;
    final serial = branch.serialNumber ?? (index + 1);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
        color: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isCurrent
            ? BorderSide(color: pc, width: 2.5)
            : isDark
                ? const BorderSide(color: Color(0xFF334155), width: 0.5)
                : BorderSide.none,
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: branch.isHeadquarters
                ? ThemeHelper.successColor.withValues(alpha: 0.15)
                : pc.withValues(alpha: 0.12),
            border: Border.all(
              color: branch.isHeadquarters
                  ? ThemeHelper.successColor.withValues(alpha: 0.3)
                  : pc.withValues(alpha: 0.2),
            ),
          ),
          child: Center(
            child: Text(
              '$serial',
              style: TextStyle(
                color: branch.isHeadquarters ? ThemeHelper.successColor : pc,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                branch.displayName,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
            ),
            const SizedBox(width: 6),
            if (branch.isHeadquarters)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: ThemeHelper.successColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'headquarters'.tr(),
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: ThemeHelper.successColor,
                  ),
                ),
              ),
            if (isCurrent)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: pc.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'current'.tr(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: pc,
                  ),
                ),
              ),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            Text(
              '${'code'.tr()}: ${branch.code} | ${'serial_number'.tr()}: $serial',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            if (branch.address != null && branch.address!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  children: [
                    Icon(Icons.location_on_rounded,
                        size: 14,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        branch.address!,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            if (branch.phone != null && branch.phone!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Row(
                  children: [
                    Icon(Icons.phone_rounded,
                        size: 14,
                        color: isDark ? Colors.grey[500] : Colors.grey[400]),
                    const SizedBox(width: 4),
                    Text(
                      branch.phone!,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey[400] : Colors.grey[600],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(Icons.edit_rounded, color: pc),
              onPressed: () => _editBranch(branch),
              tooltip: 'edit'.tr(),
              style: IconButton.styleFrom(
                backgroundColor: pc.withValues(alpha: 0.08),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(width: 4),
            if (!branch.isHeadquarters)
              IconButton(
                icon: const Icon(Icons.delete_rounded, color: ThemeHelper.errorColor),
                onPressed: () => _deleteBranch(branch),
                tooltip: 'delete'.tr(),
                style: IconButton.styleFrom(
                  backgroundColor:
                      ThemeHelper.errorColor.withValues(alpha: 0.08),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = Theme.of(context).colorScheme.onSurfaceVariant;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('company_branches'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.swap_horiz_rounded, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _switchBranch,
            tooltip: 'switch_branch'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(color: pc),
                  const SizedBox(height: 16),
                  Text(
                    'loading_branches'.tr(),
                    style: TextStyle(
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ],
              ),
            )
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 64,
                          color: ThemeHelper.errorColor,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          _error!,
                          textAlign: TextAlign.center, // ✅ تم التصحيح هنا
                          style: const TextStyle(
                            color: ThemeHelper.errorColor,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton.icon(
                          onPressed: _loadData,
                          icon: const Icon(Icons.refresh_rounded),
                          label: Text('retry'.tr()),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: pc,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : _branches.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.business_rounded,
                              size: 72,
                              color:
                                  isDark ? Colors.grey[600] : Colors.grey[400],
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'no_branches'.tr(),
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.grey[300]
                                    : Colors.grey[700],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'add_first_branch'.tr(),
                              style: TextStyle(
                                fontSize: 14,
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[500],
                              ),
                            ),
                            const SizedBox(height: 24),
                            ElevatedButton.icon(
                              onPressed: _addBranch,
                              icon: const Icon(Icons.add_rounded),
                              label: Text('add_branch'.tr()),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: pc,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        // ✅ عداد الفروع
                        Container(
                          margin: const EdgeInsets.all(16),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Theme.of(context).colorScheme.outlineVariant,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.store_rounded,
                                color: pc,
                                size: 20,
                              ),
                              const SizedBox(width: 12),
                              Text(
                                '${'total_branches'.tr()}: ${_branches.length}',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              const Spacer(),
                              if (_currentBranch != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.green.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${'active_branch'.tr()}: ${_currentBranch!.displayName}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: ThemeHelper.successColor,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        // ✅ قائمة الفروع
                        Expanded(
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: _branches.length,
                            itemBuilder: (context, index) {
                              final branch = _branches[index];
                              final isCurrent = _currentBranch?.id == branch.id;
                              return _buildBranchCard(
                                  branch, index, isCurrent, isDark);
                            },
                          ),
                        ),
                      ],
                    ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addBranch,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        tooltip: 'add_branch'.tr(),
        child: const Icon(Icons.add_rounded),
      ),
    );
  }
}
