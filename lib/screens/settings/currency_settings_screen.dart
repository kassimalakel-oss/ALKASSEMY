// lib/screens/settings/currency_settings_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../services/currency_service.dart';
import '../../services/exchange_rate_service.dart';
import '../../services/auth_service.dart';
import '../../providers/settings_provider.dart';
import '../../models/currency_model.dart';
import '../../utils/theme_helper.dart';

class CurrencySettingsScreen extends StatefulWidget {
  const CurrencySettingsScreen({super.key});

  @override
  State<CurrencySettingsScreen> createState() => _CurrencySettingsScreenState();
}

class _CurrencySettingsScreenState extends State<CurrencySettingsScreen>
    with WidgetsBindingObserver {
  List<CurrencyModel> _currencies = [];
  final Map<String, double> _resolvedRates = {};
  bool _isLoading = true;
  String? _error;

  late CurrencyService _currencyService;
  late ExchangeRateService _exchangeRateService;
  late AuthService _authService;
  late SettingsProvider _settingsProvider;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    _currencyService = CurrencyService();
    _exchangeRateService = ExchangeRateService();
    _authService = Provider.of<AuthService>(context, listen: false);
    _settingsProvider = Provider.of<SettingsProvider>(context, listen: false);

    _loadData();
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

  // ============================================================
  // 📥 تحميل البيانات
  // ============================================================

  Future<void> _loadData() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // جلب العملات
      final currencies = await _currencyService.getAllCurrencies();

      // Resolve every displayed quote through the database-owned FX engine.
      // This preserves direct, inverse and base-currency cross-rate behavior.
      final companyId = await _authService.getCurrentCompanyId();
      final baseCode = _settingsProvider.currencyCode.trim().toUpperCase();
      final resolvedRates = <String, double>{};
      if (companyId != null && companyId.isNotEmpty && baseCode.isNotEmpty) {
        await Future.wait(currencies
            .where((currency) =>
                currency.isActive &&
                currency.code.trim().toUpperCase() != baseCode)
            .map((currency) async {
          final code = currency.code.trim().toUpperCase();
          final rate = await _exchangeRateService.getExchangeRateValue(
            fromCurrencyCode: baseCode,
            toCurrencyCode: code,
            companyId: companyId,
            rateType: 'SPOT',
          );
          if (rate != null && rate.isFinite && rate > 0) {
            resolvedRates[code] = rate;
          }
        }));
      }

      if (mounted) {
        setState(() {
          _currencies = currencies;
          _resolvedRates
            ..clear()
            ..addAll(resolvedRates);
          _isLoading = false;
        });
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

  Future<void> _refreshData() async {
    // ✅ تحديث SettingsProvider أولاً
    await _settingsProvider.refreshCurrencies();
    await _loadData();
  }

  // ============================================================
  // 🏷️ دوال مساعدة
  // ============================================================

  /// هل العملة هي العملة الأساسية للشركة؟
  bool _isBaseCurrency(CurrencyModel currency) {
    return _settingsProvider.currencyCode == currency.code;
  }

  /// Returns the database-resolved quote (target units per one base unit).
  double? _getExchangeRate(CurrencyModel currency) {
    final code = currency.code.trim().toUpperCase();
    final baseCode = _settingsProvider.currencyCode.trim().toUpperCase();
    if (code == baseCode) return 1.0;
    return _resolvedRates[code];
  }

  // ============================================================
  // 🔄 تفعيل/تعطيل العملة
  // ============================================================

  Future<void> _toggleCurrencyStatus(CurrencyModel currency) async {
    if (!mounted) return;

    if (_isBaseCurrency(currency)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('cannot_disable_base_currency'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final newStatus = !currency.isActive;
    final actionText = newStatus ? 'activate'.tr() : 'deactivate'.tr();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        title: Text(
          newStatus ? 'activate_currency'.tr() : 'deactivate_currency'.tr(),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        content: Text(
          newStatus
              ? 'confirm_activate_currency'.tr(args: [currency.displayName])
              : 'confirm_deactivate_currency'.tr(args: [currency.displayName]),
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'cancel'.tr(),
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: newStatus ? Colors.green : Colors.red,
            ),
            child: Text(actionText),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      final result = await _currencyService.updateCurrency(
        currency.id!,
        {'is_active': newStatus},
      );

      if (result != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              newStatus
                  ? 'currency_activated'.tr()
                  : 'currency_deactivated'.tr(),
            ),
            backgroundColor: Colors.green,
          ),
        );
        await _refreshData();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ============================================================
  // ✏️ تعديل سعر الصرف
  // ============================================================

  Future<void> _editExchangeRate(CurrencyModel currency) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = Theme.of(context).colorScheme.onSurfaceVariant;
    final currentRate = _getExchangeRate(currency);
    final controller = TextEditingController(
      text: currentRate?.toString() ?? '',
    );

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text(
          '${'edit_exchange_rate'.tr()} - ${currency.displayName}',
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${'current_rate'.tr()}: ${currentRate?.toString() ?? '—'}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
              decoration: InputDecoration(
                labelText: 'exchange_rate'.tr(),
                labelStyle: TextStyle(
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
                border: const OutlineInputBorder(),
                helperText: 'exchange_rate_helper'.tr(),
                helperStyle: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'cancel'.tr(),
              style: TextStyle(
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              final newRate = double.tryParse(controller.text);
              if (newRate != null && newRate > 0) {
                try {
                  final companyId = await _authService.getCurrentCompanyId();
                  if (companyId != null) {
                    await _exchangeRateService.updateExchangeRate(
                      companyId: companyId,
                      fromCurrencyCode: _settingsProvider.currencyCode,
                      toCurrencyCode: currency.code,
                      newRate: newRate,
                      source: 'MANUAL',
                      notes: 'tr_local_863578'.tr(),
                    );

                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('exchange_rate_updated'.tr()),
                          backgroundColor: Colors.green,
                        ),
                      );
                      await _refreshData();
                    }
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('${'error'.tr()}: $e'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                }
                if (context.mounted) Navigator.pop(context);
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('invalid_value'.tr()),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              foregroundColor: Theme.of(context).colorScheme.onSurface,
              elevation: 0,
            ),
            child: Text('save'.tr()),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 📡 جلب الأسعار الحية
  // ============================================================

  Future<void> _fetchLiveRates() async {
    _showLoadingOverlay('fetching_live_rates'.tr());

    try {
      final result = await _settingsProvider.fetchLiveExchangeRates();

      if (mounted) {
        Navigator.pop(context);

        if (result['success'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('live_rates_updated'.tr()),
              backgroundColor: Colors.green,
            ),
          );
          await _refreshData();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(result['message'] ?? 'error'.tr()),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${'error'.tr()}: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ============================================================
  // 🛠️ دوال مساعدة للـ UI
  // ============================================================

  void _showLoadingOverlay(String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(
                    color: ThemeHelper.primaryColor,
                  ),
                  const SizedBox(height: 16),
                  Text(message),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge({
    required String text,
    required Color color,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.2 : 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: color.withValues(alpha: 0.5),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  // ============================================================
  // 🏗️ بناء الـ UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = Theme.of(context).colorScheme.onSurfaceVariant;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('currency_settings'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(Icons.cloud_download, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _fetchLiveRates,
            tooltip: 'fetch_live_rates'.tr(),
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Theme.of(context).colorScheme.onSurfaceVariant),
            onPressed: _refreshData,
            tooltip: 'refresh'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : _error != null
              ? _buildErrorWidget(pc)
              : _currencies.isEmpty
                  ? _buildEmptyWidget(isDark)
                  : RefreshIndicator(
                      onRefresh: _refreshData,
                      color: pc,
                      backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                      child: _buildCurrenciesList(isDark, pc),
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
              onPressed: _loadData,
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
              Icons.currency_exchange,
              size: 64,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'no_currencies'.tr(),
              style: TextStyle(
                fontSize: 18,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrenciesList(bool isDark, Color pc) {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _currencies.length,
      itemBuilder: (context, index) {
        final currency = _currencies[index];
        final isBase = _isBaseCurrency(currency);
        final isActive = currency.isActive;
        final rate = _getExchangeRate(currency);

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 0,
          color: Theme.of(context).colorScheme.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isBase ? Theme.of(context).colorScheme.onSurfaceVariant : Theme.of(context).colorScheme.outlineVariant,
              width: isBase ? 2 : 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(
                        child: Text(
                          currency.symbol ?? currency.code,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                currency.displayName,
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              if (isBase) ...[
                                const SizedBox(width: 8),
                                _buildStatusBadge(
                                  text: 'base_currency'.tr(),
                                  color: Colors.green,
                                  isDark: isDark,
                                ),
                              ],
                              if (!isActive) ...[
                                const SizedBox(width: 8),
                                _buildStatusBadge(
                                  text: 'inactive'.tr(),
                                  color: Colors.red,
                                  isDark: isDark,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${'code'.tr()}: ${currency.code}',
                            style: TextStyle(
                              fontSize: 12,
                              color: isDark ? Colors.grey[400] : Colors.grey,
                            ),
                          ),
                          if (!isBase && rate != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              '${'exchange_rate'.tr()}: ${rate.toStringAsFixed(4)} (${_settingsProvider.currencyCode} → ${currency.code})',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark ? Colors.grey[400] : Colors.grey,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (!isBase && isActive)
                      PopupMenuButton<String>(
                        icon: Icon(
                          Icons.more_vert,
                          color: isDark ? Colors.grey[400] : Colors.grey,
                        ),
                        color: Theme.of(context).colorScheme.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        onSelected: (value) async {
                          switch (value) {
                            case 'edit_rate':
                              await _editExchangeRate(currency);
                              break;
                            case 'toggle':
                              await _toggleCurrencyStatus(currency);
                              break;
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'edit_rate',
                            child: Row(
                              children: [
                                const Icon(Icons.edit, size: 18),
                                const SizedBox(width: 8),
                                Text('edit_exchange_rate'.tr()),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'toggle',
                            child: Row(
                              children: [
                                Icon(
                                  isActive ? Icons.block : Icons.check_circle,
                                  size: 18,
                                  color: isActive ? Colors.red : Colors.green,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  isActive
                                      ? 'deactivate_currency'.tr()
                                      : 'activate_currency'.tr(),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    if (!isActive)
                      TextButton.icon(
                        onPressed: () => _toggleCurrencyStatus(currency),
                        icon: const Icon(Icons.check_circle, size: 18),
                        label: Text('activate'.tr()),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.green,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
