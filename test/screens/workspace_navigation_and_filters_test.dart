import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:alqasemysoft/screens/dashboard/workspace_tab_indexes.dart';
import 'package:alqasemysoft/screens/dashboard/workspace_navigation_scope.dart';

String source(String path) => File(path).readAsStringSync();


class _WorkspaceTab {
  final String id;
  final String title;
  final Widget screen;
  final VoidCallback? onClosed;

  const _WorkspaceTab({
    required this.id,
    required this.title,
    required this.screen,
    this.onClosed,
  });
}

class _WorkspaceHarness extends StatefulWidget {
  final bool withSampleTabs;

  const _WorkspaceHarness({this.withSampleTabs = false});

  @override
  State<_WorkspaceHarness> createState() => _WorkspaceHarnessState();
}

class _WorkspaceHarnessState extends State<_WorkspaceHarness> {
  late final List<_WorkspaceTab> _tabs;
  int _selectedIndex = 0;
  int _nextId = 0;
  final ValueNotifier<int> _listRefreshCount = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _tabs = widget.withSampleTabs
        ? [
            const _WorkspaceTab(
              id: 'home',
              title: 'Home',
              screen: Text('home content'),
            ),
            const _WorkspaceTab(
              id: 'sales',
              title: 'Sales',
              screen: Text('sales content'),
            ),
            const _WorkspaceTab(
              id: 'purchases',
              title: 'Purchases',
              screen: Text('purchases content'),
            ),
            const _WorkspaceTab(
              id: 'accounts',
              title: 'Accounts',
              screen: Text('accounts content'),
            ),
          ]
        : [
            _WorkspaceTab(
              id: 'list',
              title: 'List',
              screen: _WorkspaceListPage(refreshCount: _listRefreshCount),
            ),
          ];
    if (widget.withSampleTabs) _selectedIndex = _tabs.length - 1;
  }

  void _openPage(Widget screen, String title, {VoidCallback? onClosed}) {
    setState(() {
      _tabs.add(
        _WorkspaceTab(
          id: 'tab-${_nextId++}',
          title: title,
          screen: screen,
          onClosed: onClosed,
        ),
      );
      _selectedIndex = _tabs.length - 1;
    });
  }

  void _closeTab(int index) {
    if (index <= 0 || index >= _tabs.length) return;
    final tab = _tabs[index];
    final next = WorkspaceTabIndexes.close(
      openedIndexes: List<int>.generate(_tabs.length, (i) => i),
      selectedIndex: _selectedIndex,
      closedIndex: index,
    );
    setState(() {
      _tabs.removeAt(index);
      _selectedIndex = next.selectedIndex;
    });
    tab.onClosed?.call();
  }

  @override
  void dispose() {
    _listRefreshCount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Wrap(
            children: _tabs.asMap().entries.map((entry) {
              final index = entry.key;
              final tab = entry.value;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(
                    key: ValueKey('select-${tab.id}'),
                    onPressed: () => setState(() => _selectedIndex = index),
                    child: Text('${tab.title} tab'),
                  ),
                  if (index > 0)
                    IconButton(
                      key: ValueKey('close-${tab.id}'),
                      onPressed: () => _closeTab(index),
                      icon: const Icon(Icons.close),
                    ),
                ],
              );
            }).toList(),
          ),
          Expanded(
            child: IndexedStack(
              index: _selectedIndex,
              children: _tabs.asMap().entries.map((entry) {
                final tab = entry.value;
                final index = entry.key;
                return KeyedSubtree(
                  key: ValueKey(tab.id),
                  child: WorkspaceNavigationScope(
                    openPage: _openPage,
                    closeCurrentPage: () => _closeTab(index),
                    child: tab.screen,
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceListPage extends StatelessWidget {
  final ValueNotifier<int> refreshCount;

  const _WorkspaceListPage({required this.refreshCount});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        ValueListenableBuilder<int>(
          valueListenable: refreshCount,
          builder: (context, count, _) => Text('list refresh $count'),
        ),
        ElevatedButton(
          key: const ValueKey('open-details'),
          onPressed: () {
            WorkspaceNavigationScope.maybeOf(context)!.openPage(
              const _WorkspaceDetailPage(),
              'Details',
              onClosed: () => refreshCount.value++,
            );
          },
          child: const Text('Open details'),
        ),
      ],
    );
  }
}

class _WorkspaceDetailPage extends StatefulWidget {
  const _WorkspaceDetailPage();

  @override
  State<_WorkspaceDetailPage> createState() => _WorkspaceDetailPageState();
}

class _WorkspaceDetailPageState extends State<_WorkspaceDetailPage> {
  bool _refreshed = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(_refreshed ? 'detail refreshed' : 'detail loaded'),
        ElevatedButton(
          key: const ValueKey('open-edit'),
          onPressed: () {
            WorkspaceNavigationScope.maybeOf(context)!.openPage(
              const _WorkspaceEditPage(),
              'Edit',
              onClosed: () => setState(() => _refreshed = true),
            );
          },
          child: const Text('Edit'),
        ),
      ],
    );
  }
}

class _WorkspaceEditPage extends StatelessWidget {
  const _WorkspaceEditPage();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ElevatedButton(
        key: const ValueKey('save-edit'),
        onPressed: () =>
            WorkspaceNavigationScope.maybeOf(context)!.closeCurrentPage(),
        child: const Text('Save'),
      ),
    );
  }
}

void main() {
  testWidgets('list to detail to edit and save returns to refreshed detail and list',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: _WorkspaceHarness()),
    );

    await tester.tap(find.byKey(const ValueKey('open-details')));
    await tester.pumpAndSettle();
    expect(find.text('detail loaded'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('open-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-edit')));
    await tester.pumpAndSettle();

    expect(find.text('detail refreshed'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('close-tab-0')));
    await tester.pumpAndSettle();
    expect(find.text('list refresh 1'), findsOneWidget);
  });

  testWidgets('closing a middle workspace tab preserves neighboring tabs',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: _WorkspaceHarness(withSampleTabs: true)),
    );

    expect(find.text('accounts content'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('close-purchases')));
    await tester.pumpAndSettle();

    expect(find.text('Home tab'), findsOneWidget);
    expect(find.text('Sales tab'), findsOneWidget);
    expect(find.text('Purchases tab'), findsNothing);
    expect(find.text('Accounts tab'), findsOneWidget);
    expect(find.text('accounts content'), findsOneWidget);
  });

  group('workspace tab index transitions', () {
    test('closing a middle inactive tab preserves the selected tab identity', () {
      final result = WorkspaceTabIndexes.close(
        openedIndexes: [0, 1, 2, 3],
        selectedIndex: 3,
        closedIndex: 1,
      );

      expect(result.openedIndexes, [0, 1, 2]);
      expect(result.selectedIndex, 2);
    });

    test('closing the selected middle tab selects the remaining last tab', () {
      final result = WorkspaceTabIndexes.close(
        openedIndexes: [0, 1, 2, 3],
        selectedIndex: 2,
        closedIndex: 2,
      );

      expect(result.openedIndexes, [0, 1, 2]);
      expect(result.selectedIndex, 2);
    });

    test('home tab cannot be removed', () {
      final result = WorkspaceTabIndexes.close(
        openedIndexes: [0, 1, 2],
        selectedIndex: 2,
        closedIndex: 0,
      );

      expect(result.openedIndexes, [0, 1, 2]);
      expect(result.selectedIndex, 2);
    });
  });

  group('workspace navigation integration contracts', () {
    test('dashboard binds each mounted tab to its stable module key', () {
      final dashboard = source('lib/screens/dashboard/dashboard_screen.dart');

      expect(dashboard, contains('ValueKey<String>(_navigationItems[originalIndex].module)'));
      expect(dashboard, contains('closeCurrentPage: () => _closeWorkspaceTab(originalIndex)'));
      expect(dashboard, contains('WorkspaceTabIndexes.close('));
      expect(dashboard, contains('onClosed?.call()'));
    });

    test('sales, account, and employee edit forms close their workspace tab after save', () {
      for (final path in [
        'lib/screens/sales/edit_sales_invoice_screen.dart',
        'lib/screens/accounts/edit_account_screen.dart',
        'lib/screens/employees/edit_employee_screen.dart',
        'lib/screens/purchases/edit_purchase_screen.dart',
        'lib/screens/journal/edit_journal_entry_screen.dart',
        'lib/screens/payments/edit_payment_screen.dart',
        'lib/screens/vouchers/edit_voucher_screen.dart',
        'lib/screens/products/edit_product_screen.dart',
        'lib/screens/warehouses/edit_warehouse_screen.dart',
        'lib/screens/parties/edit_party_screen.dart',
      ]) {
        final form = source(path);
        expect(form, contains('WorkspaceNavigationScope.maybeOf(context)'), reason: path);
        expect(form, contains('workspace.closeCurrentPage()'), reason: path);
        expect(form, contains('Navigator.pop(context, true)'), reason: path);
      }
    });

    test('detail screens refresh their record after the edit tab closes', () {
      final sales = source('lib/screens/sales/sales_invoice_details_screen.dart');
      final account = source('lib/screens/accounts/account_details_screen.dart');
      final employee = source('lib/screens/employees/employee_details_screen.dart');
      final purchase = source('lib/screens/purchases/purchase_details_screen.dart');
      final journal = source('lib/screens/journal/journal_entry_details_screen.dart');
      final payment = source('lib/screens/payments/payment_details_screen.dart');
      final voucher = source('lib/screens/vouchers/voucher_details_screen.dart');
      final product = source('lib/screens/products/product_details_screen.dart');
      final warehouse = source('lib/screens/warehouses/warehouse_details_screen.dart');
      final party = source('lib/screens/parties/party_details_screen.dart');

      expect(sales, contains('onClosed: ()'));
      expect(sales, contains('_loadData()'));
      expect(account, contains('onClosed: _loadBalance'));
      expect(employee, contains('onClosed: ()'));
      expect(employee, contains('_refreshEmployeeAfterEdit()'));
      expect(purchase, contains('onClosed: ()'));
      expect(purchase, contains('_loadData()'));
      expect(journal, contains('onClosed: ()'));
      expect(journal, contains('_loadEntry()'));
      expect(payment, contains('onClosed: ()'));
      expect(payment, contains('_loadData()'));
      expect(voucher, contains('onClosed: ()'));
      expect(voucher, contains('_loadVoucher()'));
      expect(product, contains('onClosed: ()'));
      expect(product, contains('_loadProductStock()'));
      expect(warehouse, contains('onClosed: ()'));
      expect(warehouse, contains('_loadStockData()'));
      expect(party, contains('onClosed: _refreshData'));
    });
  });

  group('zero-result and filter recovery contracts', () {
    test('accounts distinguish an empty dataset from an empty filtered result', () {
      final accounts = source('lib/screens/accounts/accounts_list_screen.dart');
      expect(accounts, contains('_filteredAccounts.isEmpty'));
      expect(accounts, contains('_clearAccountFilters'));
      expect(accounts, contains('_clearAccountSearch'));
      expect(accounts, contains('no_results_found'));
    });

    test('employees apply draft filters only on explicit Apply', () {
      final employees = source('lib/screens/employees/employees_list_screen.dart');
      expect(employees, contains('draftDepartment'));
      expect(employees, contains('draftEmploymentType'));
      expect(employees, contains('draftBranch'));
      expect(employees, contains('draftActive'));
      expect(employees, contains('no_results_found'));
    });

    test('sales and purchases distinguish no records from no filtered matches', () {
      final sales = source('lib/screens/sales/sales_invoices_list_screen.dart');
      final purchases = source('lib/screens/purchases/purchases_list_screen.dart');

      expect(sales, contains('_invoices.isEmpty'));
      expect(sales, contains('_filteredInvoices.isEmpty'));
      expect(sales, contains('no_results_found'));
      expect(purchases, contains('_purchases.isEmpty'));
      expect(purchases, contains('_filteredPurchases.isEmpty'));
      expect(purchases, contains('no_results_found'));
    });

    test('products and warehouses expose a clear action when search has no matches', () {
      final products = source('lib/screens/products/products_list_screen.dart');
      final warehouses = source('lib/screens/warehouses/warehouses_list_screen.dart');

      expect(products, contains('no_products_match'));
      expect(products, contains("setState(() => _searchQuery = '')"));
      expect(warehouses, contains('_filteredWarehouses.isEmpty'));
      expect(warehouses, contains('_buildNoResultsWidget'));
      expect(warehouses, contains("setState(() => _searchQuery = '')"));
      expect(warehouses, contains('setState(() => _searchQuery = value)'));
    });

    test('journal and payment no-match states can restore the full list', () {
      final journal = source('lib/screens/journal/journal_entries_list_screen.dart');
      final payments = source('lib/screens/payments/payments_list_screen.dart');

      expect(journal, contains('_buildNoResultsWidget'));
      expect(journal, contains("setState(() => _searchQuery = '')"));
      expect(payments, contains('_clearPaymentFilters'));
      expect(payments, contains('_selectedType = \'all\''));
      expect(payments, contains('_selectedBranchId = null'));
    });

    test('voucher filters show a no-match state and reset search and status', () {
      final vouchers = source('lib/screens/vouchers/vouchers_list_screen.dart');

      expect(vouchers, contains('_buildNoResultsState'));
      expect(vouchers, contains('_searchQuery = \'\''));
      expect(vouchers, contains("_statusFilter = 'all'"));
      expect(vouchers, contains('_searchController.clear()'));
      expect(vouchers, contains('inWorkspace ? null : _buildAppBar()'));
    });

    test('parties distinguish no matches from no party records', () {
      final parties = source('lib/screens/parties/parties_list_screen.dart');

      expect(parties, contains('_parties.isEmpty'));
      expect(parties, contains('_filteredParties.isEmpty'));
      expect(parties, contains('_buildNoResults'));
      expect(parties, contains("setState(() => _searchQuery = '')"));
    });

    test('customers and suppliers provide a separate no-match state', () {
      final customers = source('lib/screens/customers/customers_list_screen.dart');
      final suppliers = source('lib/screens/suppliers/suppliers_list_screen.dart');

      expect(customers, contains('_customers.isEmpty'));
      expect(customers, contains('_filteredCustomers.isEmpty'));
      expect(customers, contains('no_results_found'));
      expect(suppliers, contains('_suppliers.isEmpty'));
      expect(suppliers, contains('_filteredSuppliers.isEmpty'));
      expect(suppliers, contains('no_results_found'));
    });
  });
}
