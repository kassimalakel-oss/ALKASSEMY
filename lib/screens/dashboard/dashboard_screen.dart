// lib/screens/dashboard/dashboard_screen.dart

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/company_provider.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../providers/subscription_provider.dart';
import '../../providers/currency_provider.dart';
import '../../providers/filter_provider.dart';
import '../../services/auth_service.dart';
import '../../services/notification_service.dart';
import '../../utils/theme_helper.dart';
import '../../screens/settings/appearance_screen.dart';
import 'tabs/home_tab.dart';
import 'tabs/profile_tab.dart';
import '../../screens/reports/reports_hub_screen.dart';
import 'widgets/dashboard_drawer.dart';
import 'workspace_navigation_scope.dart';
import '../accounts/accounts_list_screen.dart';
import '../journal/journal_entries_list_screen.dart';
import '../customers/customers_list_screen.dart';
import '../suppliers/suppliers_list_screen.dart';
import '../products/products_list_screen.dart';
import '../warehouses/warehouses_list_screen.dart';
import '../employees/employees_list_screen.dart';
import '../purchases/purchases_list_screen.dart';
import '../sales/sales_invoices_list_screen.dart';
import '../payments/payments_list_screen.dart';
import '../pos/pos_screen.dart';
import '../pos/open_session_screen.dart';
import '../settings/settings_screen.dart';
import '../notifications/notifications_screen.dart';
// ✅ إضافة import للـ FilterDialog
import '../../widgets/filters/filter_dialog.dart';

// 🤖 استيراد شاشة الذكاء الاصطناعي
import '../ai_chat/ai_chat_screen.dart';

class NavigationItem {
  final String title;
  final IconData icon;
  final IconData activeIcon;
  final Widget screen;
  final String module;
  final String action;
  final VoidCallback? onClosed;

  NavigationItem({
    required this.title,
    required this.icon,
    required this.activeIcon,
    required this.screen,
    required this.module,
    required this.action,
    this.onClosed,
  });
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;
  final List<int> _openedWorkspaceIndexes = [0];
  int _workspaceInstanceCounter = 0;
  String _workspaceSearchQuery = '';
  late NotificationService _notificationService;
  late PermissionProvider _permissionProvider;
  late CurrencyProvider _currencyProvider;

  late List<NavigationItem> _navigationItems;

  String? _currentBranchName;
  bool _dashboardFiltersApplied = false;

  // ✅ مفتاح للوصول إلى HomeTab
  final GlobalKey<HomeTabState> _homeTabKey = GlobalKey<HomeTabState>();

  // 🔥 نظام الشريط الجانبي الاحترافي
  double _drawerWidth = 280;
  double _lastExpandedWidth = 280;

  static const double _collapsedWidth = 60;
  static const double _minDrawerWidth = 60;

  double get _maxDrawerWidth =>
      (MediaQuery.of(context).size.width * 0.32)
          .clamp(220.0, 360.0)
          .toDouble();

  @override
  void initState() {
    super.initState();
    _notificationService =
        Provider.of<NotificationService>(context, listen: false);
    _permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    _currencyProvider = Provider.of<CurrencyProvider>(context, listen: false);

    _initializeNavigationItems();
    _initializeNotifications();
    _loadCurrentBranch();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadUserPermissions();
      _checkSubscription();
      _initializeCurrency();
      _initializeFilterProvider();
    });
  }

  Future<void> _initializeCurrency() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final settingsProvider =
        Provider.of<SettingsProvider>(context, listen: false);
    final companyId = await authService.getCurrentCompanyId();
    if (companyId != null && mounted) {
      await settingsProvider.loadSettings(companyId);
      if (!mounted) return;
      await _currencyProvider.initialize(companyId: companyId);
      if (!mounted) return;
      _homeTabKey.currentState?.refreshDisplayCurrency();
      setState(() {});
    }
  }

  // ✅ تهيئة FilterProvider
  Future<void> _initializeFilterProvider() async {
    try {
      final filterProvider =
          Provider.of<FilterProvider>(context, listen: false);
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId != null) {
        await filterProvider.initialize(companyId: companyId);
        if (mounted) {
          _updateHomeTabWithFilters();
          setState(() {});
        }
      }
    } catch (e) {
      debugPrint('❌ Error initializing FilterProvider: $e');
    }
  }

  // ✅ تحديث HomeTab مع الفلاتر الحالية
  void _updateHomeTabWithFilters() {
    final filterProvider = Provider.of<FilterProvider>(context, listen: false);
    final homeIndex =
        _navigationItems.indexWhere((item) => item.module == 'dashboard');

    if (homeIndex != -1) {
      _navigationItems[homeIndex] = NavigationItem(
        title: 'home'.tr(),
        icon: Icons.dashboard_outlined,
        activeIcon: Icons.dashboard,
        screen: HomeTab(
          key: _homeTabKey, // ✅ تمرير المفتاح
          period: _dashboardFiltersApplied ? filterProvider.selectedPeriod : null,
          cashBox: _dashboardFiltersApplied ? filterProvider.selectedCashBox : null,
          branch: _dashboardFiltersApplied ? filterProvider.selectedBranch : null,
          costCenter: _dashboardFiltersApplied ? filterProvider.selectedCostCenter : null,
        ),
        module: 'dashboard',
        action: 'view',
      );
    }
  }

  // ✅ دالة لفتح نافذة الفلاتر
  void _openFilterDialog() {
    showDialog(
      context: context,
      builder: (_) => FilterDialog(
        onApply: () {
          setState(() {
            _dashboardFiltersApplied = true;
            // Update HomeTab with the explicitly applied filter selection.
            _updateHomeTabWithFilters();
          });
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _homeTabKey.currentState?.refreshData();
          });
        },
      ),
    );
  }

  void _loadCurrentBranch() {
    final authService = Provider.of<AuthService>(context, listen: false);
    setState(() {
      _currentBranchName = authService.currentBranchName;
    });
  }

  Future<void> _loadUserPermissions() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final userId = authService.currentUser?.id;
    if (userId != null) {
      await _permissionProvider.loadUserPermissions(userId);
      if (!mounted) return;
      setState(() {
        final visible = _visibleNavigationIndexes;
        if (!visible.contains(_selectedIndex) && visible.isNotEmpty) {
          _selectedIndex = visible.first;
        }
        _openedWorkspaceIndexes.removeWhere((index) => !visible.contains(index));
        if (visible.isNotEmpty && !_openedWorkspaceIndexes.contains(_selectedIndex)) {
          _openedWorkspaceIndexes.add(_selectedIndex);
        }
      });
    }
  }

  Future<void> _checkSubscription() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final companyId = await authService.getCurrentCompanyId();
    if (companyId != null && mounted) {
      Provider.of<SubscriptionProvider>(context, listen: false)
          .checkSubscriptionAndLimits(companyId);
    }
  }

  void _initializeNavigationItems() {
    // ✅ استخدام Consumer للحصول على الفلاتر
    final filterProvider = context.read<FilterProvider>();

    _navigationItems = [
      NavigationItem(
          title: 'home'.tr(),
          icon: Icons.dashboard_outlined,
          activeIcon: Icons.dashboard,
          screen: HomeTab(
            key: _homeTabKey, // ✅ تمرير المفتاح
            period: _dashboardFiltersApplied ? filterProvider.selectedPeriod : null,
            cashBox: _dashboardFiltersApplied ? filterProvider.selectedCashBox : null,
            branch: _dashboardFiltersApplied ? filterProvider.selectedBranch : null,
            costCenter: _dashboardFiltersApplied ? filterProvider.selectedCostCenter : null,
          ),
          module: 'dashboard',
          action: 'view'),
      NavigationItem(
          title: 'accounts'.tr(),
          icon: Icons.account_balance_outlined,
          activeIcon: Icons.account_balance,
          screen: const AccountsListScreen(),
          module: 'accounts',
          action: 'view'),
      NavigationItem(
          title: 'journal_entries'.tr(),
          icon: Icons.receipt_outlined,
          activeIcon: Icons.receipt,
          screen: const JournalEntriesListScreen(),
          module: 'journals',
          action: 'view'),
      NavigationItem(
          title: 'customers'.tr(),
          icon: Icons.people_outline,
          activeIcon: Icons.people,
          screen: const CustomersListScreen(),
          module: 'customers',
          action: 'view'),
      NavigationItem(
          title: 'suppliers'.tr(),
          icon: Icons.business_outlined,
          activeIcon: Icons.business,
          screen: const SuppliersListScreen(),
          module: 'suppliers',
          action: 'view'),
      NavigationItem(
          title: 'products'.tr(),
          icon: Icons.inventory_outlined,
          activeIcon: Icons.inventory,
          screen: const ProductsListScreen(),
          module: 'products',
          action: 'view'),
      NavigationItem(
          title: 'warehouses'.tr(),
          icon: Icons.warehouse_outlined,
          activeIcon: Icons.warehouse,
          screen: const WarehousesListScreen(),
          module: 'inventory',
          action: 'view'),
      NavigationItem(
          title: 'employees'.tr(),
          icon: Icons.badge_outlined,
          activeIcon: Icons.badge,
          screen: const EmployeesListScreen(),
          module: 'employees',
          action: 'view'),
      NavigationItem(
          title: 'purchases'.tr(),
          icon: Icons.shopping_cart_outlined,
          activeIcon: Icons.shopping_cart,
          screen: const PurchasesListScreen(),
          module: 'purchases',
          action: 'view'),
      NavigationItem(
          title: 'sales'.tr(),
          icon: Icons.sell_outlined,
          activeIcon: Icons.sell,
          screen: const SalesInvoicesListScreen(),
          module: 'sales',
          action: 'view'),
      NavigationItem(
          title: 'payments'.tr(),
          icon: Icons.payment_outlined,
          activeIcon: Icons.payment,
          screen: const PaymentsListScreen(),
          module: 'payments',
          action: 'view'),
      NavigationItem(
          title: 'reports'.tr(),
          icon: Icons.assessment_outlined,
          activeIcon: Icons.assessment,
          screen: const ReportsHubScreen(),
          module: 'reports',
          action: 'view'),
      // 🤖 الذكاء الاصطناعي
      NavigationItem(
          title: 'smart_assistant'.tr(),
          icon: Icons.auto_awesome_outlined,
          activeIcon: Icons.auto_awesome,
          screen: const AIChatScreen(),
          module: 'ai',
          action: 'view'),
      NavigationItem(
          title: 'settings'.tr(),
          icon: Icons.settings_outlined,
          activeIcon: Icons.settings,
          screen: const SettingsScreen(),
          module: 'settings',
          action: 'view'),
      NavigationItem(
          title: 'profile'.tr(),
          icon: Icons.person_outline,
          activeIcon: Icons.person,
          screen: const ProfileTab(),
          module: 'profile',
          action: 'view'),
    ];
  }

  void _initializeNotifications() {
    _notificationService.subscribeToNotifications();
    _notificationService.getUnreadCount();
  }

  bool _canAccessNavigationItem(NavigationItem item) {
    // Extra destinations are exposed only by the permission-guarded drawer
    // actions that create them; standard modules still use PermissionProvider.
    if (item.module.startsWith('workspace.extra.')) return true;
    return _permissionProvider.hasPermission('${item.module}.${item.action}');
  }

  List<Widget> get _filteredScreens => _navigationItems
      .where(_canAccessNavigationItem)
      .map((item) => item.screen)
      .toList();

  List<String> get _filteredTitles => _navigationItems
      .where(_canAccessNavigationItem)
      .map((item) => item.title)
      .toList();

  List<IconData> get _filteredIcons => _navigationItems
      .where(_canAccessNavigationItem)
      .map((item) => item.icon)
      .toList();

  List<IconData> get _filteredActiveIcons => _navigationItems
      .where(_canAccessNavigationItem)
      .map((item) => item.activeIcon)
      .toList();

  void _onItemSelected(int index) {
    if (index < 0 || index >= _navigationItems.length) return;
    if (!_canAccessNavigationItem(_navigationItems[index])) {
      return;
    }
    setState(() {
      _selectedIndex = index;
      if (!_openedWorkspaceIndexes.contains(index)) {
        _openedWorkspaceIndexes.add(index);
      }
    });
  }

  void _openWorkspacePage(Widget screen, String title, {VoidCallback? onClosed}) {
    // Each invocation gets its own workspace identity. Detail/edit screens may
    // carry different record IDs even when their runtimeType is identical.
    final key =
        'workspace.extra.${screen.runtimeType}.${_workspaceInstanceCounter++}';
    setState(() {
      _navigationItems.add(NavigationItem(
        title: title,
        icon: Icons.dashboard_customize_outlined,
        activeIcon: Icons.dashboard_customize,
        screen: screen,
        module: key,
        action: 'view',
        onClosed: onClosed,
      ));
      final index = _navigationItems.length - 1;
      _selectedIndex = index;
      _openedWorkspaceIndexes.add(index);
    });
  }

  void _closeWorkspaceTab(int index) {
    if (index <= 0 || index >= _navigationItems.length) return;
    final onClosed = _navigationItems[index].onClosed;
    setState(() {
      _openedWorkspaceIndexes.remove(index);
      _navigationItems.removeAt(index);
      for (var i = 0; i < _openedWorkspaceIndexes.length; i++) {
        if (_openedWorkspaceIndexes[i] > index) {
          _openedWorkspaceIndexes[i]--;
        }
      }
      if (_selectedIndex == index) {
        _selectedIndex = _openedWorkspaceIndexes.isNotEmpty
            ? _openedWorkspaceIndexes.last
            : 0;
      } else if (_selectedIndex > index) {
        _selectedIndex--;
      }
    });
    onClosed?.call();
  }

  List<int> get _visibleNavigationIndexes => List<int>.generate(
        _navigationItems.length,
        (index) => index,
      ).where((index) => _canAccessNavigationItem(_navigationItems[index])).toList();

  Widget _buildWorkspaceTabBar(bool isDark) {
    final visible = _visibleNavigationIndexes;
    final tabs = _openedWorkspaceIndexes
        .where((index) => visible.contains(index))
        .toList();
    if (tabs.isEmpty) return const SizedBox.shrink();
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white12 : const Color(0xFFE7E7E7),
          ),
        ),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: tabs.map((index) {
          final item = _navigationItems[index];
          final selected = index == _selectedIndex;
          return Padding(
            padding: const EdgeInsetsDirectional.only(end: 6, top: 6, bottom: 6),
            child: Material(
              color: selected
                  ? ThemeHelper.primaryColor.withValues(alpha: 0.10)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(5),
              child: InkWell(
                borderRadius: BorderRadius.circular(5),
                onTap: () => _onItemSelected(index),
                child: Container(
                  padding: const EdgeInsetsDirectional.only(start: 12, end: 6),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: selected
                            ? ThemeHelper.primaryColor
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(item.icon,
                        size: 16,
                        color: selected
                            ? ThemeHelper.primaryColor
                            : (isDark ? Colors.white70 : Colors.black54)),
                    const SizedBox(width: 7),
                    Text(item.title,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w400,
                          color: selected
                              ? ThemeHelper.primaryColor
                              : (isDark ? Colors.white70 : Colors.black87),
                        )),
                    if (index != 0) ...[
                      const SizedBox(width: 5),
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _closeWorkspaceTab(index),
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: Icon(Icons.close,
                              size: 13,
                              color: isDark ? Colors.white54 : Colors.black45),
                        ),
                      ),
                    ],
                  ]),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildWorkspaceContent(
      List<Widget> screens, bool isDark, bool isMobile) {
    final visibleIndexes = _visibleNavigationIndexes;
    final safeSelected = visibleIndexes.contains(_selectedIndex)
        ? _selectedIndex
        : (visibleIndexes.isNotEmpty ? visibleIndexes.first : -1);
    if (safeSelected == -1 || screens.isEmpty) {
      return Center(child: Text('no_permission_access'.tr()));
    }
    final opened = _openedWorkspaceIndexes
        .where((index) => visibleIndexes.contains(index))
        .toList();
    if (!opened.contains(safeSelected)) opened.add(safeSelected);
    final activeTabIndex = opened.indexOf(safeSelected);
    final children = opened.map((originalIndex) {
      final screenIndex = visibleIndexes.indexOf(originalIndex);
      if (screenIndex < 0 || screenIndex >= screens.length) {
        return const SizedBox.shrink();
      }

      // Bind closeCurrentPage to this tab's stable navigation index. A screen
      // may remain mounted in the IndexedStack while another tab is selected;
      // resolving _selectedIndex at callback time could otherwise close the
      // wrong tab when a nested form is saved.
      return KeyedSubtree(
        // Keep each workspace instance's element/state attached to its own
        // navigation item when a tab in the middle is closed or reordered.
        key: ValueKey<String>(_navigationItems[originalIndex].module),
        child: WorkspaceNavigationScope(
          openPage: _openWorkspacePage,
          closeCurrentPage: () => _closeWorkspaceTab(originalIndex),
          child: screens[screenIndex],
        ),
      );
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildWorkspaceTabBar(isDark),
        if (!isMobile)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
            child: Row(children: [
              Icon(Icons.apps_rounded,
                  size: 17,
                  color: isDark ? Colors.white54 : Colors.black45),
              const SizedBox(width: 8),
              Text('applications'.tr(),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: isDark ? Colors.white54 : Colors.black45,
                      )),
              const SizedBox(width: 7),
              Icon(Icons.chevron_right,
                  size: 16,
                  color: isDark ? Colors.white38 : Colors.black38),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  _navigationItems[safeSelected].title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ]),
          ),
        Expanded(
          child: WorkspaceNavigationScope(
            openPage: _openWorkspacePage,
            closeCurrentPage: () => _closeWorkspaceTab(safeSelected),
            child: PopScope<void>(
              canPop: false,
              onPopInvoked: (didPop) {
                if (!didPop && safeSelected > 0) {
                  _closeWorkspaceTab(safeSelected);
                }
              },
              child: IndexedStack(
                index: activeTabIndex,
                children: children,
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _toggleDrawer() {
    setState(() {
      if (_drawerWidth <= _collapsedWidth + 5) {
        _drawerWidth = _lastExpandedWidth;
      } else {
        _lastExpandedWidth = _drawerWidth;
        _drawerWidth = _collapsedWidth;
      }
    });
  }

  void _onDragUpdate(DragUpdateDetails details) {
    setState(() {
      _drawerWidth = (_drawerWidth + details.delta.dx)
          .clamp(_minDrawerWidth, _maxDrawerWidth);
    });
  }

  void _onDragEnd(DragEndDetails details) {
    setState(() {
      if (_drawerWidth < 120) {
        _drawerWidth = _collapsedWidth;
      } else {
        _lastExpandedWidth = _drawerWidth;
      }
    });
  }

  bool get _isCompact => _drawerWidth < 180;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 1200;
    final isTablet = screenWidth >= 600 && screenWidth < 1200;
    final isMobile = screenWidth < 600;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (_permissionProvider.isLoading) {
      return Scaffold(
          backgroundColor: theme.scaffoldBackgroundColor,
          body: Center(
              child:
                  CircularProgressIndicator(color: ThemeHelper.primaryColor)));
    }

    final filteredScreens = _filteredScreens;
    final filteredTitles = _filteredTitles;

    if (filteredScreens.isEmpty) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
            title: const Text('ALQASEMYSOFT'),
            centerTitle: true,
            backgroundColor: ThemeHelper.primaryColor,
            foregroundColor: Colors.white,
            elevation: 0,
            actions: [
              _buildLanguageSwitcher(isDark),
              IconButton(
                  icon: Icon(isDark ? Icons.light_mode : Icons.dark_mode,
                      color: Colors.white),
                  onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const AppearanceScreen())),
                  tooltip: isDark ? 'light_mode'.tr() : 'dark_mode'.tr()),
              IconButton(
                  icon: const Icon(Icons.logout, color: Colors.white),
                  onPressed: () => _showLogoutDialog(context),
                  tooltip: 'logout'.tr()),
            ]),
        body: Center(
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.lock_outline,
              size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
          const SizedBox(height: 16),
          Text('no_permission_access'.tr(),
              style: theme.textTheme.titleMedium
                  ?.copyWith(color: isDark ? Colors.white : Colors.black87)),
          const SizedBox(height: 8),
          Text('contact_admin'.tr(),
              style: theme.textTheme.bodyMedium?.copyWith(
                  color: isDark ? Colors.grey[400] : Colors.grey[600]))
        ])),
      );
    }

    return PopScope(
      canPop: _selectedIndex == 0 && Navigator.of(context).canPop(),
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop || !mounted) return;
        if (_selectedIndex != 0) {
          setState(() => _selectedIndex = 0);
          return;
        }
        final shouldPop = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
            title: Text('exit_app'.tr()),
            content: Text('confirm_exit_app'.tr()),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text('cancel'.tr()),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text('exit'.tr(),
                    style: const TextStyle(color: Colors.red)),
              ),
            ],
          ),
        );
        if (shouldPop == true && mounted) await SystemNavigator.pop();
      },
      child: Consumer<CompanyProvider>(
        builder: (context, companyProvider, _) {
          return Consumer<FilterProvider>(
            builder: (context, filterProvider, _) {
              // ✅ تحديث HomeTab عند تغيير الفلاتر
              final homeIndex = _navigationItems
                  .indexWhere((item) => item.module == 'dashboard');

              if (homeIndex != -1) {
                _navigationItems[homeIndex] = NavigationItem(
                  title: 'home'.tr(),
                  icon: Icons.dashboard_outlined,
                  activeIcon: Icons.dashboard,
                  screen: HomeTab(
                    key: _homeTabKey,
                    period: _dashboardFiltersApplied ? filterProvider.selectedPeriod : null,
                    cashBox: _dashboardFiltersApplied ? filterProvider.selectedCashBox : null,
                    branch: _dashboardFiltersApplied ? filterProvider.selectedBranch : null,
                    costCenter: _dashboardFiltersApplied ? filterProvider.selectedCostCenter : null,
                  ),
                  module: 'dashboard',
                  action: 'view',
                );
              }

              return Scaffold(
                backgroundColor: theme.scaffoldBackgroundColor,
                appBar: _buildAppBar(
                  context,
                  isDesktop,
                  isMobile,
                  companyProvider,
                  filteredTitles,
                  isDark,
                  isTablet,
                ),
                drawer: isMobile ? _buildDrawer(isDark) : null,
                body: _buildBody(
                  isDesktop,
                  isMobile,
                  isTablet,
                  _filteredScreens,
                  isDark,
                  _permissionProvider.hasPermission('dashboard.view')
                      ? _navigationItems
                          .firstWhere((item) => item.module == 'dashboard')
                          .screen
                      : null,
                ),
                floatingActionButton: (!isDesktop && _selectedIndex == 0)
                    ? FloatingActionButton.extended(
                        onPressed: () => _navigateToPos(context),
                        backgroundColor: ThemeHelper.successColor,
                        icon: const Icon(Icons.point_of_sale,
                            color: Colors.white),
                        label: Text('pos'.tr(),
                            style: const TextStyle(color: Colors.white)))
                    : null,
                bottomNavigationBar: _buildBottomNavigationBar(
                  isMobile,
                  isTablet,
                  isDesktop,
                  filteredTitles,
                  _filteredIcons,
                  _filteredActiveIcons,
                  isDark,
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildDrawer(bool isDark) => DashboardDrawer(
        selectedIndex: _selectedIndex,
        onItemSelected: _onItemSelected,
        drawerWidth: _drawerWidth,
        isCompact: false,
        onOpenWorkspace: _openWorkspacePage,
      );

  Widget _buildDesktopNavigationRail() {
    return Row(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          width: _drawerWidth,
          child: DashboardDrawer(
            selectedIndex: _selectedIndex,
            onItemSelected: _onItemSelected,
            drawerWidth: _drawerWidth,
            isCompact: _isCompact,
            onOpenWorkspace: _openWorkspacePage,
          ).buildAsPermanentPanel(context),
        ),
        _buildDragHandle(),
      ],
    );
  }

  Widget _buildTabletNavigationRail() {
    return Row(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          width: _drawerWidth,
          child: DashboardDrawer(
            selectedIndex: _selectedIndex,
            onItemSelected: _onItemSelected,
            drawerWidth: _drawerWidth,
            isCompact: _isCompact,
            onOpenWorkspace: _openWorkspacePage,
          ).buildAsPermanentPanel(context),
        ),
        _buildDragHandle(),
      ],
    );
  }

  Widget _buildDragHandle() {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        onHorizontalDragUpdate: _onDragUpdate,
        onHorizontalDragEnd: _onDragEnd,
        child: Container(
          width: 8,
          color: Colors.transparent,
          child: Center(
            child: Container(
              width: 3,
              height: double.infinity,
              color: Colors.grey.shade300,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    bool isDesktop,
    bool isMobile,
    bool isTablet,
    List<Widget> screens,
    bool isDark,
    Widget? homeScreen,
  ) {
    final content = _buildWorkspaceContent(screens, isDark, isMobile);
    if (isDesktop || isTablet) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildDesktopNavigationRail(),
          Container(
            width: 1,
            color: isDark ? Colors.white10 : const Color(0xFFE8E8E8),
          ),
          Expanded(
            child: Container(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: content,
            ),
          ),
        ],
      );
    }
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: content,
    );
  }

  void _navigateToPos(BuildContext context) => Navigator.push(
      context, MaterialPageRoute(builder: (_) => const PosScreen()));

  void _navigateToOpenSession() => Navigator.push(
      context, MaterialPageRoute(builder: (_) => const OpenSessionScreen()));

  Widget _buildDisplayCurrencySwitcher() {
    return Consumer<SettingsProvider>(
      builder: (context, settings, _) {
        final currencies = settings.getAvailableDisplayCurrencies();
        final selectedCode = settings.displayCurrencyCode.isNotEmpty
            ? settings.displayCurrencyCode
            : settings.currencyCode;

        return PopupMenuButton<String>(
          tooltip: 'display_currency'.tr(),
          onSelected: (code) async {
            final messenger = ScaffoldMessenger.of(context);
            final changed = await settings.changeDisplayCurrency(code);
            if (!mounted) return;
            if (changed) {
              _homeTabKey.currentState?.refreshData();
            } else {
              messenger.showSnackBar(
                SnackBar(
                  content: Text('no_exchange_rate_found'.tr()),
                  backgroundColor: Colors.orange,
                ),
              );
            }
          },
          itemBuilder: (context) => currencies
              .where((currency) => currency.isActive)
              .map(
                (currency) => PopupMenuItem<String>(
                  value: currency.code,
                  child: Row(
                    children: [
                      if (currency.code == selectedCode)
                        const Icon(Icons.check, size: 18)
                      else
                        const SizedBox(width: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text(currency.displayName)),
                      const SizedBox(width: 8),
                      Text(
                        currency.code,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFF2F2F2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.currency_exchange,
                    color: Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF333333), size: 18),
                const SizedBox(width: 5),
                Text(
                  selectedCode,
                  style: TextStyle(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white
                        : const Color(0xFF333333),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Icon(Icons.arrow_drop_down,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white
                        : const Color(0xFF333333), size: 18),
              ],
            ),
          ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(
      BuildContext context,
      bool isDesktop,
      bool isMobile,
      CompanyProvider companyProvider,
      List<String> titles,
      bool isDark,
      bool isTablet) {
    final foreground = isDark ? Colors.white : const Color(0xFF292929);
    final companyName = companyProvider.companyName.isNotEmpty
        ? companyProvider.companyName
        : 'ALQASEMYSOFT';
    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: 62,
      backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
      foregroundColor: foreground,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      titleSpacing: 8,
      leadingWidth: isMobile ? 52 : 58,
      leading: isMobile
          ? Builder(
              builder: (drawerContext) => IconButton(
                tooltip: 'menu'.tr(),
                icon: const Icon(Icons.menu_rounded),
                onPressed: () => Scaffold.of(drawerContext).openDrawer(),
              ),
            )
          : PopupMenuButton<int>(
              tooltip: 'applications'.tr(),
              icon: const Icon(Icons.apps_rounded, size: 25),
              onSelected: _onItemSelected,
              itemBuilder: (context) => _visibleNavigationIndexes
                  .where((index) => !_navigationItems[index].module.startsWith('workspace.extra.'))
                  .where((index) => _workspaceSearchQuery.isEmpty ||
                      _navigationItems[index]
                          .title
                          .toLowerCase()
                          .contains(_workspaceSearchQuery.toLowerCase()))
                  .map((index) => PopupMenuItem<int>(
                        value: index,
                        child: Row(children: [
                          Icon(_navigationItems[index].icon, size: 19),
                          const SizedBox(width: 10),
                          Text(_navigationItems[index].title),
                        ]),
                      ))
                  .toList(),
            ),
      title: Row(
        children: [
          Expanded(
            flex: isDesktop ? 2 : 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(companyName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700)),
                if (_currentBranchName != null &&
                    _currentBranchName!.isNotEmpty)
                  Text(_currentBranchName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 10,
                          color: isDark ? Colors.white54 : Colors.black54)),
              ],
            ),
          ),
          if (isDesktop)
            Expanded(
              flex: 3,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 24, end: 18),
                child: SizedBox(
                  height: 38,
                  child: TextField(
                    onChanged: (value) =>
                        setState(() => _workspaceSearchQuery = value),
                    decoration: InputDecoration(
                      hintText: 'search'.tr(),
                      prefixIcon: const Icon(Icons.search, size: 19),
                      filled: true,
                      fillColor:
                          isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF5F5F5),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(5),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      actions: [
        if (isDesktop)
          IconButton(
            tooltip: 'filters'.tr(),
            onPressed: _openFilterDialog,
            icon: const Icon(Icons.filter_alt_outlined),
          ),
        if (isDesktop)
          IconButton(
            tooltip: 'pos'.tr(),
            onPressed: () => _navigateToPos(context),
            icon: const Icon(Icons.point_of_sale_outlined),
          ),
        _buildDisplayCurrencySwitcher(),
        _buildNotificationIcon(),
        _buildLanguageSwitcher(isDark),
        IconButton(
          tooltip: 'appearance'.tr(),
          onPressed: () =>
              _openWorkspacePage(const AppearanceScreen(), 'appearance'.tr()),
          icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
        ),
        if (isDesktop) _buildUserAvatar(isDark),
        if (isMobile)
          PopupMenuButton<String>(
            tooltip: 'more'.tr(),
            onSelected: (value) {
              if (value == 'filters') _openFilterDialog();
              if (value == 'assistant') {
                final index = _navigationItems.indexWhere((item) => item.module == 'ai');
                if (index >= 0) _onItemSelected(index);
              }
              if (value == 'logout') _showLogoutDialog(context);
            },
            itemBuilder: (context) => [
              PopupMenuItem(value: 'filters', child: Text('filters'.tr())),
              PopupMenuItem(value: 'assistant', child: Text('smart_assistant'.tr())),
              PopupMenuItem(value: 'logout', child: Text('logout'.tr())),
            ],
          ),
        const SizedBox(width: 6),
      ],
    );
  }

  Widget _buildLanguageSwitcher(bool isDark) => PopupMenuButton<String>(
        icon: Icon(Icons.language, color: Theme.of(context).brightness == Brightness.dark ? Colors.white : const Color(0xFF333333)),
        offset: const Offset(0, 45),
        color: isDark ? ThemeHelper.darkCard : Colors.white,
        tooltip: 'change_language'.tr(),
        onSelected: (value) => context.setLocale(Locale(value)),
        itemBuilder: (context) => [
          PopupMenuItem<String>(
              value: 'ar',
              child: ListTile(
                  leading: const Text('🇸🇦'),
                  title: Text('arabic'.tr()),
                  trailing: context.locale.languageCode == 'ar'
                      ? const Icon(Icons.check, size: 18, color: Colors.green)
                      : null)),
          PopupMenuItem<String>(
              value: 'en',
              child: ListTile(
                  leading: const Text('🇬🇧'),
                  title: Text('english'.tr()),
                  trailing: context.locale.languageCode == 'en'
                      ? const Icon(Icons.check, size: 18, color: Colors.green)
                      : null)),
          PopupMenuItem<String>(
              value: 'fr',
              child: ListTile(
                  leading: const Text('🇫🇷'),
                  title: Text('french'.tr()),
                  trailing: context.locale.languageCode == 'fr'
                      ? const Icon(Icons.check, size: 18, color: Colors.green)
                      : null)),
          PopupMenuItem<String>(
              value: 'es',
              child: ListTile(
                  leading: const Text('🇪🇸'),
                  title: Text('spanish'.tr()),
                  trailing: context.locale.languageCode == 'es'
                      ? const Icon(Icons.check, size: 18, color: Colors.green)
                      : null)),
        ],
      );

  Widget _buildUserAvatar(bool isDark) {
    final authService = Provider.of<AuthService>(context, listen: false);
    final user = authService.currentUser;
    final email = user?.email ?? 'user';
    final firstLetter = email.isNotEmpty ? email[0].toUpperCase() : 'U';
    return PopupMenuButton<String>(
      offset: const Offset(0, 45),
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      child: CircleAvatar(
          radius: 16,
          backgroundColor: Colors.white24,
          child: Text(firstLetter,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold))),
      onSelected: (value) {
        if (value == 'logout') {
          _showLogoutDialog(context);
        } else if (value == 'notifications') {
          _openWorkspacePage(
              const NotificationsScreen(), 'notifications'.tr());
        } else if (value == 'profile') {
          final index =
              _navigationItems.indexWhere((item) => item.module == 'profile');
          if (index >= 0) _onItemSelected(index);
        } else if (value == 'settings') {
          final index =
              _navigationItems.indexWhere((item) => item.module == 'settings');
          if (index >= 0) _onItemSelected(index);
        } else if (value == 'appearance') {
          _openWorkspacePage(
              const AppearanceScreen(), 'appearance'.tr());
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem<String>(
            value: 'profile',
            child: ListTile(
                leading: const Icon(Icons.person, size: 20), title: Text('profile'.tr()))),
        PopupMenuItem<String>(
            value: 'notifications',
            child: ListTile(
                leading: const Icon(Icons.notifications, size: 20),
                title: Text('notifications'.tr()))),
        PopupMenuItem<String>(
            value: 'settings',
            child: ListTile(
                leading: const Icon(Icons.settings, size: 20),
                title: Text('settings'.tr()))),
        PopupMenuItem<String>(
            value: 'appearance',
            child: ListTile(
                leading:
                    Icon(isDark ? Icons.light_mode : Icons.dark_mode, size: 20),
                title: Text('appearance'.tr()))),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
            value: 'logout',
            child: ListTile(
                leading: const Icon(Icons.logout, size: 20, color: Colors.red),
                title: Text('logout'.tr(), style: const TextStyle(color: Colors.red)))),
      ],
    );
  }

  Widget _buildNotificationIcon() {
    return Consumer<NotificationService>(builder: (context, ns, _) {
      final unreadCount = ns.unreadCount;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      return Stack(children: [
        IconButton(
          icon: Icon(
              unreadCount > 0
                  ? Icons.notifications_active
                  : Icons.notifications_outlined,
              color: unreadCount > 0
                  ? Colors.yellow
                  : (isDark ? Colors.white70 : Colors.white)),
          onPressed: () {
            _openWorkspacePage(
                const NotificationsScreen(), 'notifications'.tr());
            ns.getUnreadCount();
          },
          tooltip: unreadCount > 0
              ? 'unread_notifications'.tr(args: [unreadCount.toString()])
              : 'notifications'.tr(),
        ),
        if (unreadCount > 0)
          Positioned(
              right: 6,
              top: 6,
              child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                      color: Colors.red, shape: BoxShape.circle),
                  constraints:
                      const BoxConstraints(minWidth: 18, minHeight: 18),
                  child: Text(unreadCount > 99 ? '99+' : unreadCount.toString(),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center))),
      ]);
    });
  }

  void _showLogoutDialog(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('logout'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Text('confirm_logout'.tr(),
            style: TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('cancel'.tr(),
                  style: TextStyle(
                      color: isDark ? Colors.white70 : Colors.black54))),
          TextButton(
            onPressed: () async {
              final authService =
                  Provider.of<AuthService>(context, listen: false);
              await authService.signOut();
              if (context.mounted) {
                Navigator.pushNamedAndRemoveUntil(
                    context, '/login', (route) => false);
              }
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text('logout'.tr()),
          ),
        ],
      ),
    );
  }

  Widget? _buildBottomNavigationBar(
    bool isMobile,
    bool isTablet,
    bool isDesktop,
    List<String> titles,
    List<IconData> icons,
    List<IconData> activeIcons,
    bool isDark,
  ) {
    // Navigation now lives in the Odoo-style workspace and mobile drawer.
    return null;
  }

  int _getVisibleIndex(List<int> visibleIndices) {
    final index = visibleIndices.indexOf(_selectedIndex);
    return index >= 0 ? index : 0;
  }
}
