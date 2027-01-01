import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/auth_service.dart';
import '../../services/global_search_service.dart';
import '../employees/employee_details_screen.dart';
import '../employees/employee_advances_screen.dart';
import '../accounts/account_details_screen.dart';
import '../cash_boxes/cash_box_details_screen.dart';
import '../cost_centers/cost_center_details_screen.dart';
import '../sales_returns/sales_return_details_screen.dart';
import '../purchase_returns/purchase_return_details_screen.dart';
import '../stock_movements/stock_movement_details_screen.dart';
import '../warehouses/warehouse_details_screen.dart';
import '../dashboard/workspace_navigation_scope.dart';
import '../products/product_details_screen.dart';
import '../customers/customer_details_screen.dart';
import '../suppliers/supplier_details_screen.dart';
import '../sales/sales_invoice_details_screen.dart';
import '../purchases/purchase_details_screen.dart';
import '../vouchers/voucher_details_screen.dart';
import '../journal/journal_entry_details_screen.dart';
import '../reports/trial_balance_screen.dart';
import '../reports/general_ledger_screen.dart';
import '../reports/account_statement_screen.dart';
import '../reports/balance_sheet_screen.dart';
import '../reports/income_statement_screen.dart';
import '../reports/cash_flow_screen.dart';
import '../reports/retained_earnings_screen.dart';
import '../reports/sales_report_screen.dart';
import '../reports/purchase_report_screen.dart';
import '../reports/sales_return_report_screen.dart';
import '../reports/statement_reports_screen.dart';
import '../reports/warehouse_inventory_screen.dart';
import '../reports/warehouse_stock_card_screen.dart';
import '../reports/warehouse_valuation_screen.dart';
import '../pos/pos_sessions_report_screen.dart';
import '../pos/pos_receipt_screen.dart';
import '../company/branches_screen.dart';
import '../accounts/period_management_screen.dart';
import '../notifications/notifications_screen.dart';
import '../settings/audit_logs_screen.dart';
import '../settings/user_management_screen.dart';
import '../users/roles_list_screen.dart';

class GlobalSearchScreen extends StatefulWidget {
  const GlobalSearchScreen({super.key});
  @override
  State<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends State<GlobalSearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  List<GlobalSearchResult> _results = const [];
  bool _loading = false;
  String? _error;
  late GlobalSearchService _service;

  @override
  void initState() {
    super.initState();
    _service = GlobalSearchService(context.read<AuthService>());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    if (value.trim().length < 2) {
      setState(() { _results = const []; _loading = false; _error = null; });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), _runSearch);
  }

  Future<void> _runSearch() async {
    final query = _controller.text.trim();
    if (query.length < 2 || !mounted) return;
    setState(() { _loading = true; _error = null; });
    try {
      final found = await _service.search(query, localeCode: context.locale.languageCode);
      if (!mounted || query != _controller.text.trim()) return;
      setState(() { _results = found; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _loading = false; _error = e.toString(); });
    }
  }

  String _kindLabel(GlobalSearchKind kind) {
    switch (kind) {
      case GlobalSearchKind.product: return 'products'.tr();
      case GlobalSearchKind.customer: return 'customers'.tr();
      case GlobalSearchKind.supplier: return 'suppliers'.tr();
      case GlobalSearchKind.employee: return 'employees'.tr();
      case GlobalSearchKind.account: return 'accounts'.tr();
      case GlobalSearchKind.cashBox: return 'cashBoxes'.tr();
      case GlobalSearchKind.costCenter: return 'costCenters'.tr();
      case GlobalSearchKind.warehouse: return 'warehouses'.tr();
      case GlobalSearchKind.stockMovement: return 'stock_movements'.tr();
      case GlobalSearchKind.salesReturn: return 'sales_returns'.tr();
      case GlobalSearchKind.purchaseReturn: return 'purchase_returns'.tr();
      case GlobalSearchKind.salesInvoice: return 'sales_invoices'.tr();
      case GlobalSearchKind.purchase: return 'purchases'.tr();
      case GlobalSearchKind.receiptVoucher: return 'receipt_vouchers'.tr();
      case GlobalSearchKind.paymentVoucher: return 'payment_vouchers'.tr();
      case GlobalSearchKind.journal: return 'journal_entries'.tr();
      case GlobalSearchKind.posSession: return 'pos_sessions'.tr();
      case GlobalSearchKind.posTransaction: return 'pos_transactions'.tr();
      case GlobalSearchKind.cashBoxTransaction: return 'cash_box_transactions'.tr();
      case GlobalSearchKind.branch: return 'branches'.tr();
      case GlobalSearchKind.fiscalPeriod: return 'fiscal_periods'.tr();
      case GlobalSearchKind.notification: return 'notifications'.tr();
      case GlobalSearchKind.auditLog: return 'audit_logs'.tr();
      case GlobalSearchKind.user: return 'users'.tr();
      case GlobalSearchKind.role: return 'roles'.tr();
      case GlobalSearchKind.employeeAdvance: return 'employee_advances'.tr();
      case GlobalSearchKind.report: return 'reports_hub'.tr();
    }
  }

  IconData _kindIcon(GlobalSearchKind kind) {
    switch (kind) {
      case GlobalSearchKind.product: return Icons.inventory_2_outlined;
      case GlobalSearchKind.customer: return Icons.person_outline;
      case GlobalSearchKind.supplier: return Icons.business_outlined;
      case GlobalSearchKind.employee: return Icons.badge_outlined;
      case GlobalSearchKind.account: return Icons.account_balance_outlined;
      case GlobalSearchKind.cashBox: return Icons.point_of_sale_outlined;
      case GlobalSearchKind.costCenter: return Icons.account_tree_outlined;
      case GlobalSearchKind.warehouse: return Icons.warehouse_outlined;
      case GlobalSearchKind.stockMovement: return Icons.swap_horiz;
      case GlobalSearchKind.salesReturn: return Icons.assignment_return_outlined;
      case GlobalSearchKind.purchaseReturn: return Icons.keyboard_return_outlined;
      case GlobalSearchKind.salesInvoice: return Icons.receipt_long_outlined;
      case GlobalSearchKind.purchase: return Icons.shopping_cart_outlined;
      case GlobalSearchKind.receiptVoucher: return Icons.call_received_outlined;
      case GlobalSearchKind.paymentVoucher: return Icons.call_made_outlined;
      case GlobalSearchKind.journal: return Icons.menu_book_outlined;
      case GlobalSearchKind.posSession: return Icons.point_of_sale_outlined;
      case GlobalSearchKind.posTransaction: return Icons.receipt_long_outlined;
      case GlobalSearchKind.cashBoxTransaction: return Icons.swap_horiz;
      case GlobalSearchKind.branch: return Icons.account_tree_outlined;
      case GlobalSearchKind.fiscalPeriod: return Icons.calendar_month_outlined;
      case GlobalSearchKind.notification: return Icons.notifications_outlined;
      case GlobalSearchKind.auditLog: return Icons.history;
      case GlobalSearchKind.user: return Icons.manage_accounts_outlined;
      case GlobalSearchKind.role: return Icons.admin_panel_settings_outlined;
      case GlobalSearchKind.employeeAdvance: return Icons.payments_outlined;
      case GlobalSearchKind.report: return Icons.assessment_outlined;
    }
  }

  Future<void> _openResult(GlobalSearchResult result) async {
    final scope = WorkspaceNavigationScope.maybeOf(context);
    final navigator = Navigator.of(context);
    late Widget screen;
    switch (result.kind) {
      case GlobalSearchKind.product:
        screen = ProductDetailsScreen(product: result.value as dynamic);
        break;
      case GlobalSearchKind.customer:
        screen = CustomerDetailsScreen(customer: result.value as dynamic);
        break;
      case GlobalSearchKind.supplier:
        screen = SupplierDetailsScreen(supplier: result.value as dynamic);
        break;
      case GlobalSearchKind.employee:
        screen = EmployeeDetailsScreen(employee: result.value as dynamic);
        break;
      case GlobalSearchKind.account:
        screen = AccountDetailsScreen(account: result.value as dynamic);
        break;
      case GlobalSearchKind.cashBox:
        screen = CashBoxDetailsScreen(cashBoxId: result.id);
        break;
      case GlobalSearchKind.costCenter:
        screen = CostCenterDetailsScreen(costCenter: result.value as dynamic);
        break;
      case GlobalSearchKind.warehouse:
        screen = WarehouseDetailsScreen(warehouse: result.value as dynamic);
        break;
      case GlobalSearchKind.stockMovement:
        screen = StockMovementDetailsScreen(movement: result.value as dynamic);
        break;
      case GlobalSearchKind.salesReturn:
        screen = SalesReturnDetailsScreen(returnId: result.id);
        break;
      case GlobalSearchKind.purchaseReturn:
        screen = PurchaseReturnDetailsScreen(returnId: result.id);
        break;
      case GlobalSearchKind.salesInvoice:
        screen = SalesInvoiceDetailsScreen(invoiceId: result.id);
        break;
      case GlobalSearchKind.purchase:
        screen = PurchaseDetailsScreen(purchaseId: result.id);
        break;
      case GlobalSearchKind.receiptVoucher:
        screen = VoucherDetailsScreen(voucherId: result.id, isReceipt: true);
        break;
      case GlobalSearchKind.paymentVoucher:
        screen = VoucherDetailsScreen(voucherId: result.id, isReceipt: false);
        break;
      case GlobalSearchKind.journal:
        screen = JournalEntryDetailsScreen(entryId: result.id);
        break;
      case GlobalSearchKind.posSession:
        screen = const PosSessionsReportScreen();
        break;
      case GlobalSearchKind.posTransaction:
        screen = PosReceiptScreen(transactionId: result.id);
        break;
      case GlobalSearchKind.cashBoxTransaction:
        screen = CashBoxDetailsScreen(cashBoxId: (result.value as dynamic).cashBoxId);
        break;
      case GlobalSearchKind.branch:
        screen = const BranchesScreen();
        break;
      case GlobalSearchKind.fiscalPeriod:
        final auth = context.read<AuthService>();
        final companyId = await auth.getCurrentCompanyId();
        if (companyId == null || !mounted) return;
        screen = PeriodManagementScreen(companyId: companyId, userId: auth.currentUserId);
        break;
      case GlobalSearchKind.notification:
        screen = const NotificationsScreen();
        break;
      case GlobalSearchKind.auditLog:
        screen = const AuditLogsScreen();
        break;
      case GlobalSearchKind.user:
        screen = const UserManagementScreen();
        break;
      case GlobalSearchKind.role:
        screen = const RolesListScreen();
        break;
      case GlobalSearchKind.employeeAdvance:
        screen = EmployeeAdvancesScreen(employee: result.value as dynamic);
        break;
      case GlobalSearchKind.report:
        switch (result.routeKey ?? result.id) {
          case 'trial_balance': screen = const TrialBalanceScreen(); break;
          case 'general_ledger': screen = const GeneralLedgerScreen(); break;
          case 'account_statement': screen = const AccountStatementScreen(); break;
          case 'balance_sheet': screen = const BalanceSheetScreen(); break;
          case 'income_statement': screen = const IncomeStatementScreen(); break;
          case 'cash_flow': screen = const CashFlowScreen(); break;
          case 'retained_earnings': screen = const RetainedEarningsScreen(); break;
          case 'sales_report': screen = const SalesReportScreen(); break;
          case 'purchase_report': screen = const PurchaseReportScreen(); break;
          case 'sales_returns': screen = const SalesReturnReportScreen(); break;
          case 'party_statements': screen = const StatementReportsScreen(); break;
          case 'warehouse_inventory': screen = const WarehouseInventoryScreen(); break;
          case 'stock_card': screen = const WarehouseStockCardScreen(); break;
          case 'warehouse_valuation': screen = const WarehouseValuationScreen(); break;
          default: return;
        }
        break;
    }
    if (!mounted) return;
    if (scope != null) {
      scope.openPage(screen, result.title);
    } else {
      navigator.push(MaterialPageRoute(builder: (_) => screen));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('search'.tr())),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _controller,
            autofocus: true,
            onChanged: _onQueryChanged,
            decoration: InputDecoration(
              hintText: 'search'.tr(),
              prefixIcon: Icon(Icons.search, color: Theme.of(context).colorScheme.onSurfaceVariant),
              suffixIcon: _loading
                  ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
                  : IconButton(icon: const Icon(Icons.clear), onPressed: () { _controller.clear(); _onQueryChanged(''); }),
              filled: true,
              fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
              focusedBorder: OutlineInputBorder(borderSide: BorderSide(color: Theme.of(context).colorScheme.primary)),
            ),
          ),
        ),
        if (_error != null)
          Padding(padding: const EdgeInsets.all(16), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
        Expanded(
          child: _controller.text.trim().length < 2
              ? const Center(child: Text('اكتب حرفين على الأقل لبدء البحث'))
              : _results.isEmpty && !_loading
                  ? Center(child: Text('no_results_found'.tr()))
                  : ListView.separated(
                      itemCount: _results.length,
                      separatorBuilder: (_, __) => Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
                      itemBuilder: (context, index) {
                        final result = _results[index];
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                            child: Icon(_kindIcon(result.kind), color: Theme.of(context).colorScheme.onSurfaceVariant),
                          ),
                          title: Text(result.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text('${_kindLabel(result.kind)} • ${result.subtitle}', maxLines: 2, overflow: TextOverflow.ellipsis),
                          trailing: Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.onSurfaceVariant),
                          onTap: () => _openResult(result),
                        );
                      },
                    ),
        ),
      ]),
    );
  }
}
