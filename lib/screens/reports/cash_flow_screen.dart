// lib/screens/reports/cash_flow_screen.dart
import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:printing/printing.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../services/auth_service.dart';
import '../../services/financial_report_service.dart';
import '../../services/pdf/cash_flow_pdf_generator.dart';
import '../../models/financial_report_model.dart';
import '../../utils/responsive_helper.dart';
import '../../utils/theme_helper.dart';
import 'period_selection_screen.dart';

class CashFlowScreen extends StatefulWidget {
  const CashFlowScreen({super.key});

  @override
  State<CashFlowScreen> createState() => _CashFlowScreenState();
}

class _CashFlowScreenState extends State<CashFlowScreen>
    with WidgetsBindingObserver {
  CashFlowStatement? _cashFlow;
  bool _isLoading = true;
  bool _isPrinting = false;
  String? _error;
  DateTime _startDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _endDate = DateTime.now();
  Uint8List? _pdfBytes;
  final FinancialReportService _reportService = FinancialReportService();
  final CashFlowPdfGenerator _pdfGenerator = CashFlowPdfGenerator();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadCashFlow();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) {
      setState(() {});
    }
  }

  // ✅ تنسيق التاريخ حسب اللغة
  String _formatDate(DateTime date) {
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

  String _formatFileName(DateTime date) {
    return '${date.year}${date.month.toString().padLeft(2, '0')}${date.day.toString().padLeft(2, '0')}';
  }

  Future<void> _loadCashFlow() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
      _pdfBytes = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();
      if (companyId == null || companyId.isEmpty) {
        throw StateError('لم يتم تحديد الشركة الحالية');
      }

      if (companyId.isNotEmpty) {
        final cf = await _reportService.getCashFlowStatement(
          companyId: companyId,
          startDate: _startDate,
          endDate: _endDate,
          branchId: authService.currentBranchId,
        );
        if (mounted) {
          setState(() {
            _cashFlow = cf;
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

  Future<void> _selectPeriod() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PeriodSelectionScreen(
          initialStartDate: _startDate,
          initialEndDate: _endDate,
        ),
      ),
    );

    if (result != null && result is Map<String, DateTime>) {
      setState(() {
        _startDate = result['startDate']!;
        _endDate = result['endDate']!;
      });
      _loadCashFlow();
    }
  }

  // دالة مساعدة لتوليد PDF
  Future<Uint8List> _generatePdf() async {
    // This method is called from print/share event handlers. Read the provider
    // without subscribing this event context to rebuild notifications.
    final sp = Provider.of<SettingsProvider>(context, listen: false);
    final authService = Provider.of<AuthService>(context, listen: false);

    _pdfGenerator.initContext(
      userId: authService.currentUser?.id,
      companyId: await authService.getCurrentCompanyId(),
      branchId: authService.currentBranchId,
    );

    return await _pdfGenerator.generateCashFlowStatement(
      cashFlow: _cashFlow!,
      startDate: _startDate,
      endDate: _endDate,
      settingsProvider: sp,
    );
  }

  // عرض معاينة الطباعة
  Future<void> _showPrintPreview() async {
    if (_cashFlow == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('no_data_to_print'.tr()),
            backgroundColor: Colors.orange,
          ),
        );
      }
      return;
    }

    setState(() => _isPrinting = true);

    try {
      _pdfBytes ??= await _generatePdf();

      if (!mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => _PrintPreviewScreen(
            pdfBytes: _pdfBytes!,
            fileName:
                '${'cash_flow_statement'.tr()}_${_formatFileName(_startDate)}_${_formatFileName(_endDate)}.pdf',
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
                filename:
                    '${'cash_flow_statement'.tr()}_${_formatFileName(_startDate)}_${_formatFileName(_endDate)}.pdf',
              );
            },
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'print_error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPrinting = false);
      }
    }
  }

  // طباعة مباشرة
  Future<void> _printDirectly() async {
    if (_cashFlow == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('no_data_to_print'.tr())),
        );
      }
      return;
    }

    setState(() => _isPrinting = true);

    try {
      final pdfBytes = await _generatePdf();

      if (!mounted) return;

      await Printing.layoutPdf(
        onLayout: (format) async => pdfBytes,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'print_error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPrinting = false);
      }
    }
  }

  // مشاركة PDF
  Future<void> _sharePdf() async {
    if (_cashFlow == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('no_data_to_print'.tr())),
        );
      }
      return;
    }

    setState(() => _isPrinting = true);

    try {
      final pdfBytes = await _generatePdf();

      if (!mounted) return;

      await Printing.sharePdf(
        bytes: pdfBytes,
        filename:
            '${'cash_flow_statement'.tr()}_${_formatFileName(_startDate)}_${_formatFileName(_endDate)}.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'print_error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPrinting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Subscribe only while building the screen; print callbacks use listen:false.
    final settings = context.watch<SettingsProvider>();
    final isDesktop = ResponsiveHelper.isDesktop(context);
    final sp = ResponsiveHelper.getScreenPadding(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('cash_flow_statement'.tr()),
        centerTitle: true,
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          // ✅ عرض العملة في AppBar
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
                style: const TextStyle(fontSize: 12, color: Colors.white),
              ),
            ),
          IconButton(
            icon: const Icon(Icons.calendar_today, color: Colors.white),
            onPressed: _selectPeriod,
            tooltip: 'select_period'.tr(),
          ),
          if (_cashFlow != null)
            PopupMenuButton<String>(
              icon: _isPrinting
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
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
            onPressed: _loadCashFlow,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildErrorWidget(pc)
              : _cashFlow == null
                  ? _buildEmptyWidget(isDark)
                  : SingleChildScrollView(
                      padding: sp,
                      child: Column(
                        children: [
                          const SizedBox(height: 16),
                          _buildHeader(isDark, pc),
                          const SizedBox(height: 24),
                          _buildActivityCard(
                            title: 'operating_activities'.tr(),
                            items: _cashFlow!.operatingActivities,
                            netAmount: _cashFlow!.netOperatingCashFlow,
                            icon: Icons.business_center,
                            color: Colors.blue,
                            isDesktop: isDesktop,
                            settings: settings,
                            isDark: isDark,
                          ),
                          const SizedBox(height: 16),
                          _buildActivityCard(
                            title: 'investing_activities'.tr(),
                            items: _cashFlow!.investingActivities,
                            netAmount: _cashFlow!.netInvestingCashFlow,
                            icon: Icons.trending_up,
                            color: Colors.green,
                            isDesktop: isDesktop,
                            settings: settings,
                            isDark: isDark,
                          ),
                          const SizedBox(height: 16),
                          _buildActivityCard(
                            title: 'financing_activities'.tr(),
                            items: _cashFlow!.financingActivities,
                            netAmount: _cashFlow!.netFinancingCashFlow,
                            icon: Icons.account_balance,
                            color: Colors.purple,
                            isDesktop: isDesktop,
                            settings: settings,
                            isDark: isDark,
                          ),
                          const SizedBox(height: 24),
                          _buildSummary(settings, isDark),
                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
    );
  }

  Widget _buildErrorWidget(Color pc) {

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              _error!,
              style: const TextStyle(color: Colors.red),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _loadCashFlow,
              icon: const Icon(Icons.refresh),
              label: Text('retry'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: pc,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyWidget(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.account_balance_wallet,
              size: 64,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'no_data'.tr(),
              style: TextStyle(
                fontSize: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(bool isDark, Color pc) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [
                  pc.withValues(alpha: 0.9),
                  ThemeHelper.secondaryColor.withValues(alpha: 0.9)
                ]
              : [pc, ThemeHelper.secondaryColor],
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: pc.withValues(alpha: isDark ? 0.3 : 0.2),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            'cash_flow_statement'.tr(),
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          // ✅ استخدام _formatDate
          Text(
            '${'period_from'.tr()}: ${_formatDate(_startDate)} ${'to'.tr()} ${_formatDate(_endDate)}',
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 14,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildActivityCard({
    required String title,
    required List<CashFlowItem> items,
    required double netAmount,
    required IconData icon,
    required Color color,
    required bool isDesktop,
    required SettingsProvider settings,
    required bool isDark,
  }) {
    return Card(
      elevation: isDark ? 3 : 4,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ExpansionTile(
        initiallyExpanded: true,
        tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        childrenPadding: EdgeInsets.zero,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: isDark ? 0.3 : 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            // ✅ استخدام formatMoney مع إشارة +/-
            Text(
              '${netAmount >= 0 ? '+' : ''}${settings.formatMoney(netAmount)}',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: netAmount >= 0 ? Colors.green : Colors.red,
              ),
            ),
          ],
        ),
        children: [
          Divider(color: Theme.of(context).colorScheme.outlineVariant),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Text(
                  'no_transactions'.tr(),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else if (isDesktop)
            _buildDesktopTable(items, settings, isDark, color)
          else
            _buildMobileList(items, settings, isDark, color),
        ],
      ),
    );
  }

  Widget _buildDesktopTable(
    List<CashFlowItem> items,
    SettingsProvider settings,
    bool isDark,
    Color color,
  ) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 20,
        headingRowColor: WidgetStateProperty.all(
          Theme.of(context).colorScheme.surfaceContainerHighest,
        ),
        headingTextStyle: TextStyle(
          fontWeight: FontWeight.bold,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        dataTextStyle: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        columns: [
          DataColumn(label: Text('description'.tr())),
          DataColumn(label: Text('amount'.tr()), numeric: true),
        ],
        rows: items.map((item) {
          return DataRow(
            cells: [
              DataCell(Text(item.description)),
              DataCell(
                // ✅ استخدام formatMoney مع إشارة +/-
                Text(
                  '${item.amount >= 0 ? '+' : ''}${settings.formatMoney(item.amount)}',
                  style: TextStyle(
                    color: item.amount >= 0 ? Colors.green : Colors.red,
                  ),
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildMobileList(
    List<CashFlowItem> items,
    SettingsProvider settings,
    bool isDark,
    Color color,
  ) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: items.length,
      itemBuilder: (_, index) {
        final item = items[index];
        final isPositive = item.amount >= 0;

        return ListTile(
          leading: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.3 : 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              isPositive ? Icons.arrow_upward : Icons.arrow_downward,
              size: 16,
              color: isPositive ? Colors.green : Colors.red,
            ),
          ),
          title: Text(
            item.description,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          trailing: Text(
            // ✅ استخدام formatMoney مع إشارة +/-
            '${isPositive ? '+' : ''}${settings.formatMoney(item.amount)}',
            style: TextStyle(
              color: isPositive ? Colors.green : Colors.red,
              fontWeight: FontWeight.w500,
            ),
          ),
        );
      },
    );
  }

  Widget _buildSummary(SettingsProvider settings, bool isDark) {
    final netCashFlow = _cashFlow!.netCashFlow;
    final isPositive = netCashFlow >= 0;

    return Card(
      elevation: isDark ? 3 : 4,
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // صافي التدفق النقدي
            _buildSummaryRow(
              label: 'net_cash_flow'.tr(),
              value:
                  '${isPositive ? '+' : ''}${settings.formatMoney(netCashFlow)}',
              isDark: isDark,
              isBold: true,
              valueColor: isPositive ? Colors.green : Colors.red,
              valueSize: 18,
            ),
            Divider(color: Theme.of(context).colorScheme.outlineVariant),
            const SizedBox(height: 8),
            // الرصيد النقدي أول الفترة
            _buildSummaryRow(
              label: 'beginning_cash_balance'.tr(),
              value: settings.formatMoney(_cashFlow!.beginningCashBalance),
              isDark: isDark,
            ),
            const SizedBox(height: 12),
            // صافي التدفق النقدي (مكرر للملخص)
            _buildSummaryRow(
              label: 'net_cash_flow'.tr(),
              value:
                  '${isPositive ? '+' : ''}${settings.formatMoney(netCashFlow)}',
              isDark: isDark,
              valueColor: isPositive ? Colors.green : Colors.red,
            ),
            const SizedBox(height: 12),
            // الرصيد النقدي آخر الفترة
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: _buildSummaryRow(
                label: 'ending_cash_balance'.tr(),
                value: settings.formatMoney(_cashFlow!.endingCashBalance),
                isDark: isDark,
                isBold: true,
                valueSize: 18,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow({
    required String label,
    required String value,
    required bool isDark,
    bool isBold = false,
    Color? valueColor,
    double valueSize = 14,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: valueSize,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            color: valueColor ?? (Theme.of(context).colorScheme.onSurface),
          ),
        ),
      ],
    );
  }
}

// شاشة معاينة الطباعة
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
    final pc = ThemeHelper.primaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('print_preview'.tr()),
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.share, color: Colors.white),
            onPressed: onShare,
            tooltip: 'share_pdf'.tr(),
          ),
          IconButton(
            icon: const Icon(Icons.print, color: Colors.white),
            onPressed: onPrint,
            tooltip: 'print'.tr(),
          ),
        ],
      ),
      body: PdfPreview(
        build: (format) => pdfBytes,
        pdfFileName: fileName,
        canChangeOrientation: true,
        canChangePageFormat: true,
        canDebug: false,
        pdfPreviewPageDecoration: BoxDecoration(
          color: isDark ? Colors.grey[900] : Colors.grey[300],
        ),
      ),
    );
  }
}
