// lib/screens/reports/party_statement_screen.dart
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:printing/printing.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/reports_service.dart';
import '../../services/party_service.dart';
import '../../services/pdf/party_statement_pdf_generator.dart';
import '../../models/party_model.dart';
import '../../utils/theme_helper.dart';

enum StatementType {
  customer,
  supplier,
}

extension StatementTypeExtension on StatementType {
  String get label {
    switch (this) {
      case StatementType.customer:
        return 'customer_statement';
      case StatementType.supplier:
        return 'supplier_statement';
    }
  }

  String get role {
    switch (this) {
      case StatementType.customer:
        return 'customer';
      case StatementType.supplier:
        return 'supplier';
    }
  }
}

class PartyStatementScreen extends StatefulWidget {
  final StatementType initialType;
  final String? initialPartyId;

  const PartyStatementScreen({
    super.key,
    this.initialType = StatementType.customer,
    this.initialPartyId,
  });

  @override
  State<PartyStatementScreen> createState() => _PartyStatementScreenState();
}

class _PartyStatementScreenState extends State<PartyStatementScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late TabController _tabController;

  final ReportsService _reportsService = ReportsService();
  final PartyService _partyService = PartyService();
  final PartyStatementPdfGenerator _pdfGenerator = PartyStatementPdfGenerator();

  List<PartyModel> _parties = [];
  String? _selectedPartyId;
  Map<String, dynamic>? _statement;
  bool _isLoading = true;
  bool _isLoadingStatement = false;
  bool _isPrinting = false;
  String? _error;
  Uint8List? _pdfBytes;

  DateTimeRange? _dateRange;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: _getTabIndex(widget.initialType),
    );
    _loadParties();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController.dispose();
    _reportsService.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  SettingsProvider get _settings => context.read<SettingsProvider>();

  String _formatDate(DateTime? date) {
    if (date == null) return '';
    final locale = context.locale;
    if (locale.languageCode == 'ar') {
      final months = [
        'tr_local_268db6'.tr(),
        'tr_local_00c75a'.tr(),
        'tr_local_1b4c6e'.tr(),
        'tr_local_be5752'.tr(),
        'tr_local_12b6fc'.tr(),
        'tr_local_168bed'.tr(),
        'tr_local_081d25'.tr(),
        'tr_local_ad5310'.tr(),
        'tr_local_827210'.tr(),
        'tr_local_be1964'.tr(),
        'tr_local_4f4173'.tr(),
        'tr_local_fcbc1f'.tr()
      ];
      return '${date.day} ${months[date.month - 1]} ${date.year}';
    }
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  int _getTabIndex(StatementType type) {
    switch (type) {
      case StatementType.customer:
        return 0;
      case StatementType.supplier:
        return 1;
    }
  }

  StatementType _getTypeFromTab(int index) {
    switch (index) {
      case 0:
        return StatementType.customer;
      case 1:
        return StatementType.supplier;
      default:
        return StatementType.customer;
    }
  }

  Future<void> _loadParties() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        List<PartyModel> parties = [];

        switch (_getTypeFromTab(_tabController.index)) {
          case StatementType.customer:
            parties = await _partyService.getCustomers(companyId);
            break;
          case StatementType.supplier:
            parties = await _partyService.getSuppliers(companyId);
            break;
        }

        if (widget.initialPartyId != null &&
            parties.any((p) => p.id == widget.initialPartyId)) {
          _selectedPartyId = widget.initialPartyId;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _loadStatement();
          });
        }

        if (mounted) {
          setState(() {
            _parties = parties;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  // ✅ الدالة بعد التعديل وحساب الرصيد التراكمي والمتبقي محلياً
  Future<void> _loadStatement() async {
    if (_selectedPartyId == null) return;
    setState(() {
      _isLoadingStatement = true;
      _pdfBytes = null;
    });
    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId != null) {
        final startDate = _dateRange?.start;
        final endDate = _dateRange?.end;

        final partyType = _getTypeFromTab(_tabController.index).role;

        final entries = await _reportsService.getPartyLedger(
          partyId: _selectedPartyId!,
          partyType: partyType,
          startDate: startDate,
          endDate: endDate,
        );

        final partyModel = await _partyService.getPartyById(_selectedPartyId!);

        double totalDebit = 0.0;
        double totalCredit = 0.0;
        double runningBalance = 0.0; // المتغير الجديد لحساب الرصيد التراكمي
        List<Map<String, dynamic>> processedTransactions = [];

        for (final entry in entries) {
          if (!entry.isOpening) {
            totalDebit += entry.debit;
            totalCredit += entry.credit;
          }

          // إضافة الرصيد التراكمي برمجياً بناءً على طبيعة الحساب
          if (partyType == 'customer') {
            runningBalance +=
                (entry.debit - entry.credit); // العميل: مدين يزيد، دائن ينقص
          } else {
            runningBalance +=
                (entry.credit - entry.debit); // المورد: دائن يزيد، مدين ينقص
          }

          processedTransactions.add({
            'date': entry.date,
            'type': entry.entryType ?? 'transaction',
            'type_name': entry.entryType ?? 'tr_local_6e112c'.tr(),
            'reference': entry.reference ?? '',
            'description': entry.description,
            'debit': entry.debit,
            'credit': entry.credit,
            'balance':
                runningBalance, // استخدام الرصيد المحسوب بدلاً من e.balance
          });
        }

        final closingBalance = runningBalance; // الرصيد المتبقي النهائي

        double totalSalesOrPurchases =
            partyType == 'customer' ? totalDebit : totalCredit;
        double totalPaidOrCollected =
            partyType == 'customer' ? totalCredit : totalDebit;

        final statementData = {
          'party': partyModel != null
              ? {
                  'name': partyModel.displayName,
                  'code': partyModel.code,
                  'current_balance': closingBalance,
                }
              : {},
          'party_roles': [partyType],
          'transactions': processedTransactions, // تمرير القائمة المعالجة
          'summary': {
            'total_sales': totalSalesOrPurchases,
            'total_paid': totalPaidOrCollected,
            'total_remaining': closingBalance, // تعيين الرصيد المتبقي الصحيح
          }
        };

        if (mounted) {
          setState(() {
            _statement = statementData;
            _isLoadingStatement = false;
          });
        }
      }
    } catch (e) {
      debugPrint('❌ Error loading party statement: $e');
      if (mounted) setState(() => _isLoadingStatement = false);
    }
  }

  Future<Uint8List> _generatePdf() async {
    final settings = _settings;
    final authService = Provider.of<AuthService>(context, listen: false);

    _pdfGenerator.initContext(
      userId: authService.currentUser?.id,
      companyId: await authService.getCurrentCompanyId(),
      branchId: authService.currentBranchId,
    );

    return await _pdfGenerator.generatePartyStatement(
      statement: _statement!,
      settingsProvider: settings,
    );
  }

  String get _fileName {
    final party = _statement?['party'] as Map<String, dynamic>?;
    final code = party?['code'] ?? 'party';
    final type = _getTypeFromTab(_tabController.index).label.tr();
    final now = DateTime.now();
    final dateStr =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    return '${type}_${code}_$dateStr.pdf';
  }

  Future<void> _showPrintPreview() async {
    if (_statement == null) return _showEmptyDataWarning();
    setState(() => _isPrinting = true);
    try {
      _pdfBytes ??= await _generatePdf();
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => _PrintPreviewScreen(
            pdfBytes: _pdfBytes!,
            fileName: _fileName,
            onPrint: () async {
              final freshPdf = await _generatePdf();
              await Printing.layoutPdf(
                onLayout: (format) async => freshPdf,
              );
            },
            onShare: () async {
              final freshPdf = await _generatePdf();
              await Printing.sharePdf(
                bytes: freshPdf,
                filename: _fileName,
              );
            },
          ),
        ),
      );
    } catch (e) {
      _showErrorSnackBar(e);
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _printDirectly() async {
    if (_statement == null) return _showEmptyDataWarning();
    setState(() => _isPrinting = true);
    try {
      final pdfBytes = await _generatePdf();
      if (!mounted) return;
      await Printing.layoutPdf(
        onLayout: (format) async => pdfBytes,
      );
    } catch (e) {
      _showErrorSnackBar(e);
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  Future<void> _sharePdf() async {
    if (_statement == null) return _showEmptyDataWarning();
    setState(() => _isPrinting = true);
    try {
      final pdfBytes = await _generatePdf();
      if (!mounted) return;
      await Printing.sharePdf(
        bytes: pdfBytes,
        filename: _fileName,
      );
    } catch (e) {
      _showErrorSnackBar(e);
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  void _showEmptyDataWarning() {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('no_data_to_print'.tr()),
            backgroundColor: Colors.orange),
      );
    }
  }

  void _showErrorSnackBar(dynamic error) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('${'print_error'.tr()}: $error'),
            backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _selectDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: _dateRange,
      locale: context.locale,
    );
    if (picked != null) {
      setState(() => _dateRange = picked);
      await _loadStatement();
    }
  }

  void _clearDateFilter() {
    setState(() {
      _dateRange = null;
    });
    _loadStatement();
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final party = _statement?['party'] as Map<String, dynamic>?;
    final transactions =
        (_statement?['transactions'] as List?)?.cast<Map<String, dynamic>>() ??
            [];
    final summary = _statement?['summary'] as Map<String, dynamic>? ?? {};
    final partyRoles = _statement?['party_roles'] as List? ?? [];

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(_getTypeFromTab(_tabController.index).label.tr()),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        actions: [
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${settings.currencyCode} (${settings.currencySymbol})',
                style: const TextStyle(fontSize: 11, color: Colors.white),
              ),
            ),
          if (_statement != null)
            PopupMenuButton<String>(
              icon: _isPrinting
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.print, color: Colors.white),
              tooltip: 'print'.tr(),
              onSelected: (value) {
                switch (value) {
                  case 'preview':
                    _showPrintPreview();
                    break;
                  case 'direct_print':
                    _printDirectly();
                    break;
                  case 'share':
                    _sharePdf();
                    break;
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'preview',
                  child: ListTile(
                    leading: const Icon(Icons.preview),
                    title: Text('print_preview'.tr()),
                    subtitle: Text('preview_before_print'.tr()),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'direct_print',
                  child: ListTile(
                    leading: const Icon(Icons.print),
                    title: Text('direct_print'.tr()),
                    subtitle: Text('print_directly'.tr()),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
                PopupMenuItem(
                  value: 'share',
                  child: ListTile(
                    leading: const Icon(Icons.share),
                    title: Text('share_pdf'.tr()),
                    subtitle: Text('share_as_pdf'.tr()),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          IconButton(
            icon: const Icon(Icons.refresh, color: Colors.white),
            onPressed: _loadParties,
            tooltip: 'refresh'.tr(),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          onTap: (index) {
            setState(() {
              _selectedPartyId = null;
              _statement = null;
              _pdfBytes = null;
              _parties = [];
            });
            _loadParties();
          },
          tabs: [
            Tab(
                icon: const Icon(Icons.person, size: 18),
                text: 'customers'.tr()),
            Tab(
                icon: const Icon(Icons.business, size: 18),
                text: 'suppliers'.tr()),
          ],
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(_error!, style: const TextStyle(color: Colors.red)),
                    ),
                  Card(
                    elevation: isDark ? 2 : 3,
                    color: isDark ? ThemeHelper.darkCard : Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(children: [
                        DropdownButtonFormField<String>(
                          initialValue: _selectedPartyId,
                          decoration: InputDecoration(
                            labelText: 'select_party'.tr(),
                            prefixIcon: const Icon(Icons.people),
                            border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12)),
                            filled: true,
                            fillColor: isDark
                                ? const Color(0xFF2C2C2C)
                                : Colors.grey.shade50,
                          ),
                          items: _parties
                              .map((p) => DropdownMenuItem(
                                    value: p.id,
                                    child: Text('${p.code} - ${p.displayName}',
                                        style: TextStyle(
                                            color: isDark
                                                ? Colors.white
                                                : Colors.black87)),
                                  ))
                              .toList(),
                          onChanged: (v) => setState(() {
                            _selectedPartyId = v;
                            _statement = null;
                            _pdfBytes = null;
                          }),
                        ),
                        const SizedBox(height: 16),
                        Row(children: [
                          Expanded(
                            child: InkWell(
                              onTap: _selectDateRange,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 16),
                                decoration: BoxDecoration(
                                  border: Border.all(
                                      color: isDark
                                          ? Colors.grey[700]!
                                          : Colors.grey[300]!),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(children: [
                                  Icon(Icons.calendar_today,
                                      size: 18,
                                      color: isDark
                                          ? Colors.grey[400]
                                          : Colors.grey[600]),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      _dateRange != null
                                          ? '${_formatDate(_dateRange!.start)} - ${_formatDate(_dateRange!.end)}'
                                          : 'select_date_range'.tr(),
                                      style: TextStyle(
                                          color: isDark
                                              ? Colors.white70
                                              : Colors.black87),
                                    ),
                                  ),
                                ]),
                              ),
                            ),
                          ),
                          if (_dateRange != null)
                            IconButton(
                                icon: const Icon(Icons.clear),
                                onPressed: _clearDateFilter,
                                tooltip: 'clear'.tr()),
                        ]),
                        const SizedBox(height: 16),
                        Row(children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _selectedPartyId != null && !_isLoading
                                  ? _loadStatement
                                  : null,
                              icon: const Icon(Icons.search, size: 22),
                              label: Text('show_statement'.tr(),
                                  style: const TextStyle(fontSize: 16)),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: pc,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: pc.withValues(alpha: 0.5),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 16),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14)),
                              ),
                            ),
                          ),
                        ]),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_isLoadingStatement)
                    const Center(
                        child: Padding(
                            padding: EdgeInsets.all(32),
                            child: CircularProgressIndicator()))
                  else if (_statement != null) ...[
                    if (party != null)
                      Card(
                        elevation: isDark ? 2 : 3,
                        color: isDark ? ThemeHelper.darkCard : Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                          colors: [pc, pc.withValues(alpha: 0.7)]),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: const Icon(Icons.person,
                                        color: Colors.white, size: 22),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(party['name'] ?? '',
                                              style: TextStyle(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.bold,
                                                  color: isDark
                                                      ? Colors.white
                                                      : const Color(
                                                          0xFF1A237E))),
                                          Text(
                                              '${'code'.tr()}: ${party['code'] ?? ''}',
                                              style: TextStyle(
                                                  fontSize: 13,
                                                  color: isDark
                                                      ? Colors.grey[400]
                                                      : Colors.grey.shade600)),
                                          if (partyRoles.isNotEmpty)
                                            Wrap(
                                                spacing: 4,
                                                runSpacing: 4,
                                                children:
                                                    partyRoles.map((role) {
                                                  return Container(
                                                    padding: const EdgeInsets
                                                            .symmetric(
                                                        horizontal: 6,
                                                        vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: _getRoleColor(role)
                                                          .withValues(alpha: 0.1),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              4),
                                                    ),
                                                    child: Text(
                                                        _getRoleLabel(role),
                                                        style: TextStyle(
                                                            fontSize: 9,
                                                            color:
                                                                _getRoleColor(
                                                                    role),
                                                            fontWeight:
                                                                FontWeight
                                                                    .bold)),
                                                  );
                                                }).toList()),
                                        ]),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 10),
                                    decoration: BoxDecoration(
                                      color: Colors.blue.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Column(children: [
                                      Text(
                                        settings.formatMoney(
                                            (party['current_balance'] as num?)
                                                    ?.toDouble() ??
                                                0),
                                        style: TextStyle(
                                          fontSize: 20,
                                          fontWeight: FontWeight.bold,
                                          color: ((party['current_balance']
                                                              as num?)
                                                          ?.toDouble() ??
                                                      0) <
                                                  0
                                              ? Colors.red
                                              : Colors
                                                  .green, // تعديل لوني اختياري لمنطق الرصيد
                                        ),
                                      ),
                                      Text('balance'.tr(),
                                          style: TextStyle(
                                              fontSize: 10,
                                              color: Colors.blue.shade700)),
                                    ]),
                                  ),
                                ]),
                                const SizedBox(height: 16),
                                Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceAround,
                                    children: [
                                      _buildMiniStat(
                                          'total_sales'.tr(),
                                          settings.formatMoney(
                                              (summary['total_sales'] as num?)
                                                      ?.toDouble() ??
                                                  0),
                                          Icons.trending_up,
                                          Colors.blue),
                                      _buildMiniStat(
                                          'total_paid'.tr(),
                                          settings.formatMoney(
                                              (summary['total_paid'] as num?)
                                                      ?.toDouble() ??
                                                  0),
                                          Icons.payments,
                                          Colors.green),
                                      _buildMiniStat(
                                          'total_remaining'.tr(),
                                          settings.formatMoney(
                                              (summary['total_remaining']
                                                          as num?)
                                                      ?.toDouble() ??
                                                  0),
                                          Icons.pending,
                                          Colors.red),
                                    ]),
                              ]),
                        ),
                      ),
                    const SizedBox(height: 16),
                    Card(
                      elevation: isDark ? 2 : 3,
                      color: isDark ? ThemeHelper.darkCard : Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(children: [
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                      color: Colors.blue.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(8)),
                                  child: const Icon(Icons.list_alt,
                                      color: Colors.blue, size: 20),
                                ),
                                const SizedBox(width: 12),
                                Text('transactions'.tr(),
                                    style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87)),
                                const Spacer(),
                                Text(
                                    '${transactions.length} ${'transactions'.tr()}',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? Colors.grey[400]
                                            : Colors.grey[600])),
                              ]),
                            ),
                            const Divider(height: 1),
                            if (transactions.isEmpty)
                              Padding(
                                padding: const EdgeInsets.all(32),
                                child: Center(
                                  child: Column(children: [
                                    Icon(Icons.info_outline,
                                        size: 48,
                                        color: isDark
                                            ? Colors.grey[600]
                                            : Colors.grey[400]),
                                    const SizedBox(height: 8),
                                    Text('no_transactions'.tr(),
                                        style: TextStyle(
                                            color: isDark
                                                ? Colors.grey[400]
                                                : Colors.grey[600])),
                                  ]),
                                ),
                              )
                            else
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: DataTable(
                                  columnSpacing: 16,
                                  headingRowColor: WidgetStateProperty.all(
                                      isDark
                                          ? const Color(0xFF2C2C2C)
                                          : Colors.grey.shade50),
                                  headingTextStyle: TextStyle(
                                      color: isDark
                                          ? Colors.white70
                                          : Colors.black87,
                                      fontWeight: FontWeight.bold),
                                  columns: [
                                    DataColumn(label: Text('date'.tr())),
                                    DataColumn(label: Text('type'.tr())),
                                    DataColumn(label: Text('reference'.tr())),
                                    DataColumn(label: Text('description'.tr())),
                                    DataColumn(
                                        label: Text('debit'.tr()),
                                        numeric: true),
                                    DataColumn(
                                        label: Text('credit'.tr()),
                                        numeric: true),
                                    DataColumn(
                                        label: Text('balance'.tr()),
                                        numeric: true),
                                  ],
                                  rows: transactions.map((t) {
                                    final isDebit = (t['debit'] as double) > 0;
                                    return DataRow(
                                      color: WidgetStateProperty.all(isDark
                                          ? Colors.transparent
                                          : Colors.white),
                                      cells: [
                                        DataCell(Text(
                                          _formatDate(t['date'] as DateTime?),
                                          style: TextStyle(
                                              fontSize: 12,
                                              color: isDark
                                                  ? Colors.white70
                                                  : Colors.black87),
                                        )),
                                        DataCell(Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: _getTransactionTypeColor(
                                                    t['type'] as String?)
                                                .withValues(alpha: 0.1),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(t['type_name'] ?? '',
                                              style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w500,
                                                  color:
                                                      _getTransactionTypeColor(
                                                          t['type']
                                                              as String?))),
                                        )),
                                        DataCell(Text(t['reference'] ?? '',
                                            style: TextStyle(
                                                fontSize: 11,
                                                color: isDark
                                                    ? Colors.white70
                                                    : Colors.black87))),
                                        DataCell(Text(t['description'] ?? '',
                                            style: TextStyle(
                                                fontSize: 11,
                                                color: isDark
                                                    ? Colors.white70
                                                    : Colors.black87),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis)),
                                        DataCell(Text(
                                            isDebit
                                                ? (t['debit'] as double)
                                                    .toStringAsFixed(2)
                                                : '-',
                                            style: TextStyle(
                                                color: Colors.red.shade700))),
                                        DataCell(Text(
                                            !isDebit
                                                ? (t['credit'] as double)
                                                    .toStringAsFixed(2)
                                                : '-',
                                            style: TextStyle(
                                                color: Colors.green.shade700))),
                                        DataCell(Text(
                                            (t['balance'] as double)
                                                .toStringAsFixed(2),
                                            style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color:
                                                    (t['balance'] as double) < 0
                                                        ? Colors.red
                                                        : Colors.green))),
                                      ],
                                    );
                                  }).toList(),
                                ),
                              ),
                          ]),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _buildMiniStat(
      String label, String value, IconData icon, Color color) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Column(children: [
      Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8)),
        child: Icon(icon, color: color, size: 18),
      ),
      const SizedBox(height: 6),
      Text(value,
          style: TextStyle(
              fontWeight: FontWeight.bold, color: color, fontSize: 14)),
      const SizedBox(height: 2),
      Text(label,
          style: TextStyle(
              fontSize: 10,
              color: isDark ? Colors.grey[400] : Colors.grey.shade600)),
    ]);
  }

  Color _getRoleColor(String role) {
    switch (role) {
      case 'customer':
        return Colors.blue;
      case 'supplier':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  String _getRoleLabel(String role) {
    switch (role) {
      case 'customer':
        return 'customer'.tr();
      case 'supplier':
        return 'supplier'.tr();
      default:
        return role;
    }
  }

  Color _getTransactionTypeColor(String? type) {
    switch (type) {
      case 'sales_invoice':
      case 'purchase_invoice':
      case 'sales_return':
      case 'purchase_return':
      case 'salary':
      case 'advance':
        return Colors.blue;
      case 'balance':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }
}

class _PrintPreviewScreen extends StatelessWidget {
  final Uint8List pdfBytes;
  final String fileName;
  final VoidCallback onPrint;
  final VoidCallback onShare;

  const _PrintPreviewScreen({
    required this.pdfBytes,
    required this.fileName,
    required this.onPrint,
    required this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final parseColor = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('print_preview'.tr()),
        backgroundColor: parseColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
              icon: const Icon(Icons.share, color: Colors.white),
              onPressed: onShare,
              tooltip: 'share_pdf'.tr()),
          IconButton(
              icon: const Icon(Icons.print, color: Colors.white),
              onPressed: onPrint,
              tooltip: 'print'.tr()),
        ],
      ),
      body: PdfPreview(
        build: (format) => pdfBytes,
        pdfFileName: fileName,
        canChangeOrientation: true,
        canChangePageFormat: true,
        canDebug: false,
        pdfPreviewPageDecoration:
            BoxDecoration(color: isDark ? Colors.grey[900] : Colors.grey[300]),
      ),
    );
  }
}
