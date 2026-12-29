// lib/screens/vouchers/vouchers_list_screen.dart

import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../providers/filter_provider.dart';

import '../../services/auth_service.dart';
import '../../services/voucher_service.dart';
import '../../services/party_service.dart';

import '../../models/receipt_voucher_model.dart';
import '../../models/payment_voucher_model.dart';

import '../../utils/theme_helper.dart';
import '../dashboard/workspace_navigation_scope.dart';
import '../../widgets/filters/filter_bar_widget.dart';

import 'add_receipt_voucher_screen.dart';
import 'add_payment_voucher_screen.dart';
import 'voucher_details_screen.dart';

import 'package:easy_localization/easy_localization.dart';
class VouchersListScreen extends StatefulWidget {
  const VouchersListScreen({super.key});

  @override
  State<VouchersListScreen> createState() => _VouchersListScreenState();
}

class _VouchersListScreenState extends State<VouchersListScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  // ============================================================
  // State
  // ============================================================

  List<ReceiptVoucherModel> _receiptVouchers = [];
  List<PaymentVoucherModel> _paymentVouchers = [];

  bool _isLoading = true;
  bool _isFetching = false;

  String? _error;

  int _selectedTab = 0;

  late TabController _tabController;

  final TextEditingController _searchController = TextEditingController();

  String _searchQuery = '';
  String _statusFilter = 'all';

  String? _lastFilterSignature;

  // ============================================================
  // Services
  // ============================================================

  final VoucherService _voucherService = VoucherService();
  final PartyService _partyService = PartyService();

  final Map<String, String> _partyNames = {};

  // ============================================================
  // ✅ Dynamic Theme (من ThemeHelper)
  // ============================================================

  Color get _primaryColor => ThemeHelper.primaryColor;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  Color get _surfaceColor =>
      _isDark ? ThemeHelper.darkCard : ThemeHelper.lightCard;

  Color get _borderColor =>
      _isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

  Color get _primaryTextColor =>
      _isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);

  Color get _secondaryTextColor =>
      _isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

  bool get _isInitialLoading =>
      _isLoading && _receiptVouchers.isEmpty && _paymentVouchers.isEmpty;

  // ============================================================
  // Lifecycle
  // ============================================================

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _tabController = TabController(
      length: 2,
      vsync: this,
    );

    _tabController.addListener(
      _handleTabChanged,
    );

    WidgetsBinding.instance.addPostFrameCallback(
      (_) {
        if (!mounted) return;

        _initializeFilterSignature();
        _loadData();
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _tabController.removeListener(
      _handleTabChanged,
    );

    _tabController.dispose();
    _searchController.dispose();

    super.dispose();
  }

  @override
  void didChangeLocales(
    List<Locale>? locales,
  ) {
    if (mounted) {
      setState(() {});
    }
  }

  // ============================================================
  // Tab
  // ============================================================

  void _handleTabChanged() {
    if (!mounted) return;

    if (_selectedTab == _tabController.index) {
      return;
    }

    setState(() {
      _selectedTab = _tabController.index;
    });
  }

  // ============================================================
  // Filter Signature
  // ============================================================

  String _getCurrentFilterSignature() {
    final filterProvider = context.read<FilterProvider>();

    return [
      filterProvider.selectedPeriod?.id ?? '',
      filterProvider.selectedCashBox?.id ?? '',
      filterProvider.selectedBranch?.id ?? '',
      filterProvider.selectedCostCenter?.id ?? '',
    ].join('|');
  }

  void _initializeFilterSignature() {
    _lastFilterSignature = _getCurrentFilterSignature();
  }

  void _onFiltersChanged() {
    if (!mounted) return;

    final signature = _getCurrentFilterSignature();

    if (_lastFilterSignature == signature) {
      return;
    }

    _lastFilterSignature = signature;

    _loadData();
  }

  // ============================================================
  // Helpers
  // ============================================================

  String _formatDate(DateTime date) {
    return '${date.year}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  String _getStatusText(
    bool posted,
  ) {
    return posted ? 'approved'.tr() : '_pdf_dynamic_label_0327'.tr();
  }

  String _getCustomerName(
    ReceiptVoucherModel voucher,
  ) {
    if (voucher.partyId != null &&
        _partyNames.containsKey(
          voucher.partyId,
        )) {
      return _partyNames[voucher.partyId!]!;
    }

    return voucher.partyName ?? 'not_specified'.tr();
  }

  String _getSupplierName(
    PaymentVoucherModel voucher,
  ) {
    if (voucher.partyId != null &&
        _partyNames.containsKey(
          voucher.partyId,
        )) {
      return _partyNames[voucher.partyId!]!;
    }

    return voucher.partyName ?? 'not_specified'.tr();
  }

  // ============================================================
  // Load Data
  // ============================================================

  Future<void> _loadData() async {
    if (_isFetching) {
      return;
    }

    _isFetching = true;

    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      final authService = context.read<AuthService>();

      final filterProvider = context.read<FilterProvider>();

      final companyId = await authService.getCurrentCompanyId();

      if (companyId == null) {
        if (!mounted) return;

        setState(() {
          _error = 'tr_local_c316ec'.tr();
        });

        return;
      }

      final periodId = filterProvider.selectedPeriod?.id;

      final cashBoxId = filterProvider.selectedCashBox?.id;

      final voucherRegisters = await Future.wait<dynamic>([
        _voucherService.getReceiptVouchers(
          companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
        ),
        _voucherService.getPaymentVouchers(
          companyId,
          periodId: periodId,
          cashBoxId: cashBoxId,
        ),
      ]);
      final receipts = voucherRegisters[0] as List<ReceiptVoucherModel>;
      final payments = voucherRegisters[1] as List<PaymentVoucherModel>;

      final allPartyIds = <String>{};

      for (final receipt in receipts) {
        final id = receipt.partyId;

        if (id != null && id.isNotEmpty &&
            (receipt.partyName == null || receipt.partyName!.trim().isEmpty)) {
          allPartyIds.add(id);
        }
      }

      for (final payment in payments) {
        final id = payment.partyId;

        if (id != null && id.isNotEmpty &&
            (payment.partyName == null || payment.partyName!.trim().isEmpty)) {
          allPartyIds.add(id);
        }
      }

      for (final partyId in allPartyIds) {
        if (_partyNames.containsKey(
          partyId,
        )) {
          continue;
        }

        try {
          final party = await _partyService.getPartyById(
            partyId,
          );

          if (party != null) {
            _partyNames[partyId] = party.displayName;
          }
        } catch (e) {
          debugPrint(
            'Error loading party '
            '$partyId: $e',
          );
        }
      }

      if (!mounted) return;

      setState(() {
        _receiptVouchers = receipts;
        _paymentVouchers = payments;
      });
    } catch (e) {
      debugPrint(
        'Error loading vouchers: $e',
      );

      if (!mounted) return;

      setState(() {
        _error = ThemeHelper.getErrorMessage(
          e,
        );
      });
    } finally {
      _isFetching = false;

      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // ============================================================
  // Filters / Search
  // ============================================================

  List<ReceiptVoucherModel> get _filteredReceipts {
    var list = _receiptVouchers;

    if (_statusFilter == 'posted') {
      list = list
          .where(
            (voucher) => voucher.status == 'posted',
          )
          .toList();
    } else if (_statusFilter == 'draft') {
      list = list
          .where(
            (voucher) => voucher.status == 'draft',
          )
          .toList();
    }

    if (_searchQuery.trim().isNotEmpty) {
      final query = _searchQuery.trim().toLowerCase();

      list = list.where(
        (voucher) {
          return voucher.voucherNumber.toLowerCase().contains(query) ||
              _getCustomerName(voucher).toLowerCase().contains(query);
        },
      ).toList();
    }

    return list;
  }

  List<PaymentVoucherModel> get _filteredPayments {
    var list = _paymentVouchers;

    if (_statusFilter == 'posted') {
      list = list
          .where(
            (voucher) => voucher.status == 'posted',
          )
          .toList();
    } else if (_statusFilter == 'draft') {
      list = list
          .where(
            (voucher) => voucher.status == 'draft',
          )
          .toList();
    }

    if (_searchQuery.trim().isNotEmpty) {
      final query = _searchQuery.trim().toLowerCase();

      list = list.where(
        (voucher) {
          return voucher.voucherNumber.toLowerCase().contains(query) ||
              _getSupplierName(voucher).toLowerCase().contains(query);
        },
      ).toList();
    }

    return list;
  }

  // ============================================================
  // Statistics
  // ============================================================

  Map<String, double> _calcStats() {
    // Cancelled vouchers remain visible for audit, but must not contribute to
    // operational receipt/payment totals or counts.
    final activeReceipts =
        _receiptVouchers.where((voucher) => voucher.status != 'cancelled');
    final activePayments =
        _paymentVouchers.where((voucher) => voucher.status != 'cancelled');
    return {
      'totalReceipts': activeReceipts.fold(
        0.0,
        (sum, voucher) => sum + voucher.amount,
      ),
      'totalPayments': activePayments.fold(
        0.0,
        (sum, voucher) => sum + voucher.amount,
      ),
      'countReceipts': activeReceipts.length.toDouble(),
      'countPayments': activePayments.length.toDouble(),
    };
  }

  // ============================================================
  // Navigation
  // ============================================================

  void _navigateToAddVoucher() {
    final permissionProvider = context.read<PermissionProvider>();
    final permissionKey = _selectedTab == 0
        ? 'receipt_vouchers.create'
        : 'payment_vouchers.create';
    if (!permissionProvider.hasPermission(permissionKey) &&
        !permissionProvider.isAdmin) {
      _showSnackBar(
        'tr_local_b7d4f0'.tr() + 'tr_local_9c58ca'.tr(),
        ThemeHelper.errorColor,
      );
      return;
    }

    final screen = _selectedTab == 0
        ? const AddReceiptVoucherScreen()
        : const AddPaymentVoucherScreen();
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(
        screen,
        _selectedTab == 0 ? 'receipt_vouchers'.tr() : 'payment_vouchers'.tr(),
        onClosed: () {
          if (mounted) _loadData();
        },
      );
      return;
    }
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => screen))
        .then((result) {
      if (mounted && result == true) _loadData();
    });
  }

  void _navigateToVoucherDetails(
    String id,
    bool isReceipt,
  ) {
    final permissionProvider = context.read<PermissionProvider>();
    final permissionKey =
        isReceipt ? 'receipt_vouchers.view' : 'payment_vouchers.view';
    if (!permissionProvider.hasPermission(permissionKey) &&
        !permissionProvider.isAdmin) {
      _showSnackBar('tr_local_bc3164'.tr(), ThemeHelper.errorColor);
      return;
    }

    final screen = VoucherDetailsScreen(voucherId: id, isReceipt: isReceipt);
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    if (workspace != null) {
      workspace.openPage(
        screen,
        isReceipt ? 'receipt_vouchers'.tr() : 'payment_vouchers'.tr(),
        onClosed: () {
          if (mounted) _loadData();
        },
      );
      return;
    }
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => screen))
        .then((_) {
      if (mounted) _loadData();
    });
  }

  // =
  // Search
  // ============================================================

  void _showSearchDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (
            sheetContext,
            setSheetState,
          ) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(
                  sheetContext,
                ).viewInsets.bottom,
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  24,
                ),
                decoration: BoxDecoration(
                  color: isDark ? ThemeHelper.darkCard : ThemeHelper.lightCard,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(
                                    0xFF475569,
                                  )
                                : const Color(
                                    0xFFCBD5E1,
                                  ),
                            borderRadius: BorderRadius.circular(
                              10,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(
                        height: 20,
                      ),
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: _primaryColor.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(
                                12,
                              ),
                            ),
                            child: Icon(
                              Icons.manage_search_rounded,
                              color: _primaryColor,
                            ),
                          ),
                          const SizedBox(
                            width: 12,
                          ),
                          Expanded(
                            child: Text(
                              'tr_local_002d98'.tr(),
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(
                        height: 20,
                      ),
                      TextField(
                        controller: _searchController,
                        autofocus: true,
                        decoration: InputDecoration(
                          hintText: 'lbl_ابحث_برقم_السند_أو_اسم_الجهة'.tr(),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                          ),
                        ),
                        onChanged: (value) {
                          setState(() {
                            _searchQuery = value;
                          });
                        },
                      ),
                      const SizedBox(
                        height: 20,
                      ),
                      Text(
                        'tr_local_fc8cc7'.tr(),
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _secondaryTextColor,
                        ),
                      ),
                      const SizedBox(
                        height: 10,
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _buildFilterChip(
                            'allNotifications'.tr(),
                            'all',
                            setSheetState,
                          ),
                          _buildFilterChip(
                            'tr_local_9c16ac'.tr(),
                            'posted',
                            setSheetState,
                          ),
                          _buildFilterChip(
                            'tr_local_e66db1'.tr(),
                            'draft',
                            setSheetState,
                          ),
                        ],
                      ),
                      const SizedBox(
                        height: 24,
                      ),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.pop(
                              sheetContext,
                            );
                          },
                          icon: const Icon(
                            Icons.check_rounded,
                          ),
                          label: Text(
                            'tr_local_2df88b'.tr(),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primaryColor,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildFilterChip(
    String label,
    String value,
    StateSetter setSheetState,
  ) {
    final selected = _statusFilter == value;

    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: _primaryColor,
      backgroundColor:
          _isDark ? ThemeHelper.darkBackground : const Color(0xFFF1F5F9),
      side: BorderSide(
        color: selected ? _primaryColor : _borderColor,
      ),
      labelStyle: TextStyle(
        color: selected ? Colors.white : _primaryTextColor,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      onSelected: (_) {
        setState(() {
          _statusFilter = value;
        });

        setSheetState(() {});
      },
    );
  }

  // ============================================================
  // Actions
  // ============================================================

  void _printList() {
    _showSnackBar(
      'tr_local_fbd9f3'.tr(),
      ThemeHelper.infoColor,
    );
  }

  void _shareList() {
    _showSnackBar(
      'tr_local_750dd8'.tr(),
      ThemeHelper.successColor,
    );
  }

  void _showSnackBar(
    String message,
    Color color,
  ) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: color,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ============================================================
  // Build
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();

    final permissionProvider = context.watch<PermissionProvider>();

    final stats = _calcStats();
    final inWorkspace = WorkspaceNavigationScope.maybeOf(context) != null;

    final canViewReceipts = permissionProvider.hasPermission(
          'receipt_vouchers.view',
        ) ||
        permissionProvider.isAdmin;

    final canViewPayments = permissionProvider.hasPermission(
          'payment_vouchers.view',
        ) ||
        permissionProvider.isAdmin;

    final canViewAny = canViewReceipts || canViewPayments;

    if (!canViewAny && !_isInitialLoading) {
      return Scaffold(
        appBar: inWorkspace ? null : AppBar(
          title: Text(
            'tr_local_247f30'.tr(),
          ),
          backgroundColor: _primaryColor,
          foregroundColor: Colors.white,
        ),
        body: _buildNoPermissionView(),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: inWorkspace ? null : _buildAppBar(),
      body: ResponsivePageContent(child: _isInitialLoading
          ? Center(
              child: CircularProgressIndicator(
                color: _primaryColor,
              ),
            )
          : _error != null &&
                  _receiptVouchers.isEmpty &&
                  _paymentVouchers.isEmpty
              ? _buildErrorView()
              : Column(
                  children: [
                    if (inWorkspace)
                      Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 16, 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'tr_local_247f30'.tr(),
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                            IconButton(
                              onPressed: _loadData,
                              tooltip: 'refresh'.tr(),
                              icon: const Icon(Icons.refresh),
                            ),
                            FilledButton.icon(
                              onPressed: _navigateToAddVoucher,
                              icon: const Icon(Icons.add, size: 18),
                              label: Text('add'.tr()),
                            ),
                          ],
                        ),
                      ),
                    if (_isLoading)
                      LinearProgressIndicator(
                        minHeight: 2,
                        color: _primaryColor,
                        backgroundColor: _primaryColor.withValues(
                          alpha: 0.08,
                        ),
                      ),
                    _buildFiltersSection(),
                    _buildStatsBanner(
                      stats,
                      settings,
                    ),
                    if (_searchQuery.isNotEmpty || _statusFilter != 'all')
                      _buildActiveFiltersBar(),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          canViewReceipts
                              ? _buildVouchersView(
                                  true,
                                  settings,
                                )
                              : _buildNoPermissionView(),
                          canViewPayments
                              ? _buildVouchersView(
                                  false,
                                  settings,
                                )
                              : _buildNoPermissionView(),
                        ],
                      ),
                    ),
                  ],
                )),
      floatingActionButton: inWorkspace ? null : FloatingActionButton.extended(
        onPressed: _navigateToAddVoucher,
        backgroundColor: _primaryColor,
        foregroundColor: Colors.white,
        icon: const Icon(
          Icons.add_rounded,
        ),
        label: Text(
          _selectedTab == 0 ? 'new_receipt_voucher'.tr() : 'new_payment_voucher'.tr(),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  // ============================================================
  // AppBar
  // ============================================================

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: Text(
        'tr_local_247f30'.tr(),
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 17,
        ),
      ),
      centerTitle: false,
      backgroundColor: _primaryColor,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      flexibleSpace: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [
              _primaryColor,
              Color.lerp(
                    _primaryColor,
                    Colors.black,
                    0.12,
                  ) ??
                  _primaryColor,
            ],
          ),
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(
            Icons.search_rounded,
          ),
          tooltip: 'tr_local_002d98'.tr(),
          onPressed: _showSearchDialog,
        ),
        IconButton(
          icon: const Icon(
            Icons.print_rounded,
          ),
          tooltip: 'tr_local_565aef'.tr(),
          onPressed: _printList,
        ),
        IconButton(
          icon: const Icon(
            Icons.share_rounded,
          ),
          tooltip: 'share'.tr(),
          onPressed: _shareList,
        ),
        IconButton(
          icon: const Icon(
            Icons.refresh_rounded,
          ),
          tooltip: 'update'.tr(),
          onPressed: _isFetching ? null : _loadData,
        ),
        const SizedBox(width: 4),
      ],
      bottom: TabBar(
        controller: _tabController,
        indicator: const UnderlineTabIndicator(
          borderSide: BorderSide(
            color: Colors.white,
            width: 3,
          ),
        ),
        indicatorSize: TabBarIndicatorSize.label,
        labelColor: Colors.white,
        unselectedLabelColor: Colors.white70,
        dividerColor: Colors.transparent,
        tabs: [
          Tab(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.arrow_downward_rounded,
                  size: 18,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${'tr_local_9ec742'.tr()}(${_receiptVouchers.length})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          Tab(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.arrow_upward_rounded,
                  size: 18,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${'tr_local_537ec1'.tr()}(${_paymentVouchers.length})',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Filters
  // ============================================================

  Widget _buildFiltersSection() {
    return Container(
      decoration: BoxDecoration(
        color: _surfaceColor,
        border: Border(
          bottom: BorderSide(
            color: _borderColor,
            width: 0.7,
          ),
        ),
      ),
      child: FilterBarWidget(
        showClearButton: true,
        isCollapsible: false,
        onPeriodChanged: (_) {
          _onFiltersChanged();
        },
        onCashBoxChanged: (_) {
          _onFiltersChanged();
        },
        onBranchChanged: (_) {
          _onFiltersChanged();
        },
        onCostCenterChanged: (_) {
          _onFiltersChanged();
        },
      ),
    );
  }

  // ============================================================
  // Active Filters
  // ============================================================

  Widget _buildActiveFiltersBar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 8,
      ),
      decoration: BoxDecoration(
        color: _primaryColor.withValues(
          alpha: _isDark ? 0.12 : 0.07,
        ),
        border: Border(
          bottom: BorderSide(
            color: _primaryColor.withValues(
              alpha: 0.12,
            ),
          ),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.filter_alt_rounded,
            color: _primaryColor,
            size: 17,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (_searchQuery.isNotEmpty)
                  _buildActiveTag(
                    'search_filter'.tr(args: [_searchQuery]),
                    () {
                      setState(() {
                        _searchQuery = '';
                        _searchController.clear();
                      });
                    },
                  ),
                if (_statusFilter != 'all')
                  _buildActiveTag(
                    "${'tr_local_3f3f7d'.tr()}: ${_statusFilter == 'posted' ? 'approved'.tr() : 'draft'.tr()}",
                    () {
                      setState(() {
                        _statusFilter = 'all';
                      });
                    },
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: () {
              setState(() {
                _searchQuery = '';
                _statusFilter = 'all';
                _searchController.clear();
              });
            },
            child: Text(
              'clearAll'.tr(),
              style: const TextStyle(
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveTag(
    String label,
    VoidCallback onRemove,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 9,
        vertical: 5,
      ),
      decoration: BoxDecoration(
        color: _primaryColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: _primaryColor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 5),
          InkWell(
            onTap: onRemove,
            child: Icon(
              Icons.close_rounded,
              size: 14,
              color: _primaryColor,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Stats
  // ============================================================

  Widget _buildStatsBanner(
    Map<String, double> stats,
    SettingsProvider settings,
  ) {
    final net = stats['totalReceipts']! - stats['totalPayments']!;

    return Container(
      padding: const EdgeInsets.all(12),
      color: Theme.of(context).scaffoldBackgroundColor,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cards = [
            _buildStatCard(
              'tr_local_9f0641'.tr(),
              settings.formatMoney(
                stats['totalReceipts']!,
              ),
              'voucher_count'.tr(args: [stats['countReceipts']!.toInt().toString()]),
              Icons.south_west_rounded,
              ThemeHelper.successColor,
            ),
            _buildStatCard(
              'paymentNotifications'.tr(),
              settings.formatMoney(
                stats['totalPayments']!,
              ),
              'voucher_count'.tr(args: [stats['countPayments']!.toInt().toString()]),
              Icons.north_east_rounded,
              ThemeHelper.errorColor,
            ),
            _buildStatCard(
              '_pdf_dynamic_label_0092'.tr(),
              settings.formatMoney(net),
              net >= 0 ? 'positive_balance'.tr() : 'tr_local_27ef71'.tr(),
              net >= 0
                  ? Icons.trending_up_rounded
                  : Icons.trending_down_rounded,
              net >= 0 ? _primaryColor : ThemeHelper.errorColor,
              highlighted: true,
            ),
          ];

          if (constraints.maxWidth < 500) {
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: cards[0],
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: cards[1],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                cards[2],
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: cards[0]),
              const SizedBox(width: 8),
              Expanded(child: cards[1]),
              const SizedBox(width: 8),
              Expanded(child: cards[2]),
            ],
          );
        },
      ),
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    String subtitle,
    IconData icon,
    Color color, {
    bool highlighted = false,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: highlighted
            ? color.withValues(
                alpha: 0.08,
              )
            : _surfaceColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: highlighted
              ? color.withValues(
                  alpha: 0.30,
                )
              : _borderColor,
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: color.withValues(
                    alpha: 0.12,
                  ),
                  borderRadius: BorderRadius.circular(
                    8,
                  ),
                ),
                child: Icon(
                  icon,
                  color: color,
                  size: 14,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _secondaryTextColor,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: TextStyle(
              color: _secondaryTextColor,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // Vouchers
  // ============================================================

  Widget _buildVouchersView(
    bool isReceipt,
    SettingsProvider settings,
  ) {
    final vouchers = isReceipt ? _filteredReceipts : _filteredPayments;

    if (vouchers.isEmpty) {
      final sourceVouchers = isReceipt ? _receiptVouchers : _paymentVouchers;
      if (sourceVouchers.isNotEmpty &&
          (_searchQuery.trim().isNotEmpty || _statusFilter != 'all')) {
        return _buildNoResultsState();
      }
      return _buildEmptyState(isReceipt);
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth > 850) {
          final count = constraints.maxWidth > 1200 ? 3 : 2;

          return GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: count,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 2.7,
            ),
            itemCount: vouchers.length,
            itemBuilder: (context, index) {
              return _buildVoucherCard(
                vouchers[index],
                isReceipt,
                settings,
              );
            },
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(
            16,
            16,
            16,
            100,
          ),
          itemCount: vouchers.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            return _buildVoucherCard(
              vouchers[index],
              isReceipt,
              settings,
            );
          },
        );
      },
    );
  }

  // ============================================================
  // Voucher Card
  // ============================================================

  Widget _buildVoucherCard(
    dynamic voucher,
    bool isReceipt,
    SettingsProvider settings,
  ) {
    // ✅ استخدام _primaryColor للتأكيد بدلاً من ألوان ثابتة
    final semanticColor = _primaryColor;

    final String number = voucher.voucherNumber;

    final String partyName =
        isReceipt ? _getCustomerName(voucher) : _getSupplierName(voucher);

    final double amount = voucher.amount;

    final DateTime date = voucher.date;

    final bool posted = voucher.status == 'posted';

    final String? method = voucher.paymentMethod;

    final String? id = voucher.id;

    final statusColor =
        posted ? ThemeHelper.successColor : ThemeHelper.warningColor;

    final methodInfo = _getMethodInfo(method);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: id == null
            ? null
            : () {
                _navigateToVoucherDetails(
                  id,
                  isReceipt,
                );
              },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            color: _surfaceColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _borderColor,
              width: 0.8,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              children: [
                Container(
                  width: 4,
                  color: semanticColor,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(
                      14,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: semanticColor.withValues(
                              alpha: 0.12,
                            ),
                            borderRadius: BorderRadius.circular(
                              14,
                            ),
                          ),
                          child: Icon(
                            isReceipt
                                ? Icons.arrow_downward_rounded
                                : Icons.arrow_upward_rounded,
                            color: semanticColor,
                            size: 22,
                          ),
                        ),
                        const SizedBox(
                          width: 12,
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                partyName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: _primaryTextColor,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(
                                height: 5,
                              ),
                              Text(
                                '$number • ${_formatDate(date)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: _secondaryTextColor,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(
                                height: 6,
                              ),
                              Row(
                                children: [
                                  Icon(
                                    methodInfo['icon'] as IconData,
                                    size: 13,
                                    color: _secondaryTextColor,
                                  ),
                                  const SizedBox(
                                    width: 5,
                                  ),
                                  Flexible(
                                    child: Text(
                                      methodInfo['name'] as String,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: _secondaryTextColor,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              settings.formatMoney(
                                amount,
                              ),
                              maxLines: 1,
                              style: TextStyle(
                                color: semanticColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(
                              height: 8,
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(
                                  alpha: 0.12,
                                ),
                                borderRadius: BorderRadius.circular(
                                  20,
                                ),
                              ),
                              child: Text(
                                _getStatusText(
                                  posted,
                                ),
                                style: TextStyle(
                                  color: statusColor,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // Empty
  // ============================================================

  Widget _buildNoResultsState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.filter_list_off, size: 52, color: _secondaryTextColor),
            const SizedBox(height: 16),
            Text(
              'no_results_found'.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _primaryTextColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                setState(() {
                  _searchQuery = '';
                  _statusFilter = 'all';
                  _searchController.clear();
                });
              },
              icon: const Icon(Icons.clear),
              label: Text('clearAll'.tr()),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    bool isReceipt,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: _primaryColor.withValues(
                  alpha: 0.10,
                ),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isReceipt
                    ? Icons.arrow_downward_rounded
                    : Icons.arrow_upward_rounded,
                color: _primaryColor,
                size: 42,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              isReceipt
                  ? 'tr_local_d58789'.tr()
                  : 'tr_local_6f9b57'.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _primaryTextColor,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'tr_local_860fa4'.tr(),
              style: TextStyle(
                color: _secondaryTextColor,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: 220,
              child: ElevatedButton.icon(
                onPressed: _navigateToAddVoucher,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryColor,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(
                  Icons.add_rounded,
                ),
                label: Text(
                  isReceipt ? 'add_receipt_voucher'.tr() : 'tr_local_7e7bf8'.tr(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // Error
  // ============================================================

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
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
              _error ?? 'tr_local_201cac'.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _primaryTextColor,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: 210,
              child: ElevatedButton.icon(
                onPressed: _isFetching ? null : _loadData,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryColor,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(
                  Icons.refresh_rounded,
                ),
                label: Text(
                  'retry'.tr(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // No Permission
  // ============================================================

  Widget _buildNoPermissionView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: ThemeHelper.errorColor.withValues(
                  alpha: 0.10,
                ),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.lock_outline_rounded,
                color: ThemeHelper.errorColor,
                size: 34,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'tr_local_74c97d'.tr(),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: _primaryTextColor,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // Method Info
  // ============================================================

  Map<String, dynamic> _getMethodInfo(
    String? method,
  ) {
    switch (method) {
      case 'cash':
        return {
          'name': 'cash'.tr(),
          'icon': Icons.payments_rounded,
        };

      case 'bank':
      case 'bank_transfer':
        return {
          'name': '_pdf_dynamic_label_0172'.tr(),
          'icon': Icons.account_balance_rounded,
        };

      case 'check':
        return {
          'name': '_pdf_dynamic_label_0254'.tr(),
          'icon': Icons.receipt_long_rounded,
        };

      default:
        return {
          'name': method ?? 'not_specified'.tr(),
          'icon': Icons.payment_rounded,
        };
    }
  }
}
