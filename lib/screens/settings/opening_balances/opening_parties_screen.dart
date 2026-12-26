// lib/screens/settings/opening_balances/opening_parties_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../services/auth_service.dart';
import '../../../services/party_service.dart';
import '../../../providers/settings_provider.dart';
import '../../../models/party_model.dart';
import '../../../utils/theme_helper.dart';

class OpeningPartiesScreen extends StatefulWidget {
  final String? initialRole; // 'customer', 'supplier', null = الكل

  const OpeningPartiesScreen({super.key, this.initialRole});

  @override
  State<OpeningPartiesScreen> createState() => _OpeningPartiesScreenState();
}

class _OpeningPartiesScreenState extends State<OpeningPartiesScreen>
    with WidgetsBindingObserver {
  List<PartyModel> _parties = [];
  final Map<String, TextEditingController> _balanceControllers = {};
  bool _isLoading = true;
  bool _isSaving = false;
  String? _companyId;
  String _searchQuery = '';
  String _filterRole = 'all'; // 'all', 'customer', 'supplier'

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.initialRole != null) {
      _filterRole = widget.initialRole!;
    }
    _loadData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (var c in _balanceControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    if (mounted) setState(() {});
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final partyService = Provider.of<PartyService>(context, listen: false);
      _companyId = await authService.getCurrentCompanyId();
      if (!mounted) return;

      if (_companyId != null) {

        // ✅ جلب الجهات حسب الفلتر
        List<PartyModel> parties;
        switch (_filterRole) {
          case 'customer':
            parties = await partyService.getCustomers(_companyId!);
            break;
          case 'supplier':
            parties = await partyService.getSuppliers(_companyId!);
            break;
          default:
            parties = await partyService.getPartiesForSales(_companyId!);
        }

        if (mounted) {
          for (var c in _balanceControllers.values) {
            c.dispose();
          }
          _balanceControllers.clear();

          setState(() {
            _parties = parties;
            for (var p in _parties) {
              _balanceControllers[p.id!] = TextEditingController(
                text: p.creditLimit != null && p.creditLimit! > 0
                    ? p.creditLimit.toString()
                    : '',
              );
            }
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('${'error'.tr()}: $e'),
              backgroundColor: Colors.red),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  String _getInitials(PartyModel party) {
    final name = party.displayName;
    if (name.isEmpty) return 'P';
    return name[0].toUpperCase();
  }

  Color _getPartyColor(PartyModel party) {
    if (party.isMultiRole) return Colors.purple;
    if (party.isCustomer) return Colors.blue;
    if (party.isSupplier) return Colors.orange;
    if (party.isEmployee) return Colors.teal;
    return Colors.grey;
  }

  String _getPartyTypeLabel(PartyModel party) {
    return party.rolesDisplayAr;
  }

  List<PartyModel> get _filteredParties {
    var result = _parties;
    if (_searchQuery.isNotEmpty) {
      result = result.where((p) {
        return p.code.toLowerCase().contains(_searchQuery.toLowerCase()) ||
            p.displayName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
            (p.phone?.contains(_searchQuery) ?? false);
      }).toList();
    }
    return result;
  }

  double get _totalBalance {
    double total = 0;
    for (var p in _parties) {
      final balance =
          double.tryParse(_balanceControllers[p.id!]?.text ?? '0') ?? 0;
      total += balance;
    }
    return total;
  }

  int get _partiesWithBalance {
    return _parties.where((p) {
      final balance =
          double.tryParse(_balanceControllers[p.id!]?.text ?? '0') ?? 0;
      return balance > 0;
    }).length;
  }

  Future<void> _saveAll() async {
    if (!mounted) return;
    if (_parties.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('no_parties_to_save'.tr()),
            backgroundColor: Colors.orange),
      );
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('confirm_save_balances'.tr(),
            style: TextStyle(color: isDark ? Colors.white : Colors.black87)),
        content: Text(
            'confirm_save_parties_balances'
                .tr(args: [_partiesWithBalance.toString()]),
            style: TextStyle(color: isDark ? Colors.white70 : Colors.black54)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text('cancel'.tr())),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              style: ElevatedButton.styleFrom(
                  backgroundColor: ThemeHelper.primaryColor),
              child: Text('save'.tr())),
        ],
      ),
    );

    if (confirm != true || !mounted) return;
    setState(() => _isSaving = true);

    try {
      final partyService = Provider.of<PartyService>(context, listen: false);
      int successCount = 0;

      for (var p in _parties) {
        final balance =
            double.tryParse(_balanceControllers[p.id!]?.text ?? '0') ?? 0;
        if (balance > 0) {
          try {
            await partyService.updateParty(p.id!, {'credit_limit': balance});
            successCount++;
          } catch (e) {
            debugPrint('Error updating party ${p.displayName}: $e');
          }
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  'saved_balances_count'.tr(args: [successCount.toString()])),
              backgroundColor: Colors.green),
        );
        if (successCount > 0) Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('${'error'.tr()}: $e'),
              backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _clearAll() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
        title: Text('clear_all_balances'.tr()),
        content: Text('confirm_clear_balances'.tr()),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('cancel'.tr())),
          TextButton(
              onPressed: () {
                setState(() {
                  for (var c in _balanceControllers.values) {
                    c.clear();
                  }
                });
                Navigator.pop(context);
              },
              child: Text('clear'.tr(),
                  style: const TextStyle(color: Colors.red))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final _ = context.locale;
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    const sc = ThemeHelper.secondaryColor;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('opening_parties_title'.tr()),
        backgroundColor: pc,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
              icon: const Icon(Icons.search, color: Colors.white),
              onPressed: () => _showSearchDialog(isDark)),
          IconButton(
              icon: const Icon(Icons.refresh, color: Colors.white),
              onPressed: _loadData),
          IconButton(
              icon: const Icon(Icons.clear_all, color: Colors.white),
              onPressed: _clearAll),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: pc))
          : Column(children: [
              _buildFilterChips(isDark, pc),
              _buildSummaryCard(settings, isDark, pc, sc),
              Expanded(
                child: _parties.isEmpty
                    ? _buildEmptyWidget(isDark)
                    : _filteredParties.isEmpty
                        ? _buildNoResultsWidget(isDark)
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            itemCount: _filteredParties.length,
                            itemBuilder: (_, i) => _buildPartyCard(
                                _filteredParties[i], settings, isDark, pc),
                          ),
              ),
              _buildBottomBar(isDark, pc),
            ]),
    );
  }

  Widget _buildFilterChips(bool isDark, Color pc) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Row(children: [
        _buildFilterChip('all'.tr(), 'all', pc, isDark),
        const SizedBox(width: 8),
        _buildFilterChip('customers'.tr(), 'customer', pc, isDark),
        const SizedBox(width: 8),
        _buildFilterChip('suppliers'.tr(), 'supplier', pc, isDark),
      ]),
    );
  }

  Widget _buildFilterChip(String label, String value, Color pc, bool isDark) {
    final isSelected = _filterRole == value;
    return FilterChip(
      label: Text(label,
          style: TextStyle(
              color: isSelected
                  ? Colors.white
                  : (isDark ? Colors.white70 : Colors.black87),
              fontSize: 12)),
      selected: isSelected,
      onSelected: (selected) {
        if (selected) {
          setState(() => _filterRole = value);
          _loadData();
        }
      },
      backgroundColor: isDark ? Colors.grey[800] : Colors.grey[100],
      selectedColor: pc,
      checkmarkColor: Colors.white,
    );
  }

  Widget _buildSummaryCard(
      SettingsProvider settings, bool isDark, Color pc, Color sc) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          gradient: LinearGradient(
              colors: isDark
                  ? [pc.withValues(alpha: 0.9), sc.withValues(alpha: 0.9)]
                  : [pc, sc]),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
                color: pc.withValues(alpha: isDark ? 0.3 : 0.2),
                blurRadius: 10,
                offset: const Offset(0, 5))
          ]),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        _buildSummaryItem(
            icon: Icons.people,
            label: 'total_parties'.tr(),
            value: _parties.length.toString()),
        _buildSummaryItem(
            icon: Icons.account_balance_wallet,
            label: 'with_balance'.tr(),
            value: _partiesWithBalance.toString()),
        _buildSummaryItem(
            icon: Icons.money,
            label: 'total_balances'.tr(),
            value: settings.formatMoney(_totalBalance)),
      ]),
    );
  }

  Widget _buildSummaryItem(
      {required IconData icon, required String label, required String value}) {
    return Expanded(
        child: Column(children: [
      Icon(icon, color: Colors.white70, size: 24),
      const SizedBox(height: 8),
      Text(value,
          style: const TextStyle(
              color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          textAlign: TextAlign.center),
      const SizedBox(height: 4),
      Text(label,
          style: const TextStyle(color: Colors.white70, fontSize: 11),
          textAlign: TextAlign.center),
    ]));
  }

  Widget _buildPartyCard(
      PartyModel party, SettingsProvider settings, bool isDark, Color pc) {
    final controller = _balanceControllers[party.id];
    final hasBalance =
        controller != null && (double.tryParse(controller.text) ?? 0) > 0;
    final color = _getPartyColor(party);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: hasBalance ? 2 : 1,
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: hasBalance
              ? BorderSide(color: Colors.green.withValues(alpha: 0.5), width: 1)
              : BorderSide.none),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Container(
              width: 45,
              height: 45,
              decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.3 : 0.1),
                  borderRadius: BorderRadius.circular(12)),
              child: Center(
                  child: Text(_getInitials(party),
                      style: TextStyle(
                          color: color,
                          fontSize: 18,
                          fontWeight: FontWeight.bold)))),
          const SizedBox(width: 12),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(party.displayName,
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: isDark ? Colors.white : Colors.black87)),
              const SizedBox(height: 2),
              Row(children: [
                Text(party.code,
                    style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey[400] : Colors.grey[600])),
                const SizedBox(width: 8),
                Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8)),
                    child: Text(_getPartyTypeLabel(party),
                        style: TextStyle(fontSize: 9, color: color))),
              ]),
              if (party.phone != null) ...[
                const SizedBox(height: 2),
                Row(children: [
                  Icon(Icons.phone,
                      size: 12, color: isDark ? Colors.grey[500] : Colors.grey),
                  const SizedBox(width: 4),
                  Text(party.phone!,
                      style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.grey[400] : Colors.grey[600]))
                ])
              ],
            ]),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 140,
            child: TextFormField(
              controller: controller,
              style: TextStyle(
                  color: isDark ? Colors.white : Colors.black87,
                  fontSize: 14,
                  fontWeight: FontWeight.w500),
              decoration: InputDecoration(
                hintText: '000'.tr(),
                hintStyle: TextStyle(
                    color: isDark ? Colors.grey[600] : Colors.grey[400],
                    fontSize: 14),
                prefixText: '${settings.currencySymbol} ',
                prefixStyle: TextStyle(
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                    fontSize: 14),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(
                        color: hasBalance
                            ? Colors.green.withValues(alpha: 0.5)
                            : (isDark
                                ? Colors.grey[700]!
                                : Colors.grey[300]!))),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: pc, width: 2)),
                filled: true,
                fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.grey[50],
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textAlign: TextAlign.end,
              onChanged: (_) => setState(() {}),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _buildBottomBar(bool isDark, Color pc) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: isDark ? ThemeHelper.darkCard : Colors.white,
          boxShadow: [
            BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.12),
                blurRadius: 4,
                offset: const Offset(0, -2))
          ]),
      child: SafeArea(
        child: ElevatedButton(
          onPressed: _isSaving ? null : _saveAll,
          style: ElevatedButton.styleFrom(
              backgroundColor: pc,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12))),
          child: _isSaving
              ? const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2))
              : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.save, size: 20),
                  const SizedBox(width: 8),
                  Text('save_all_balances'.tr(),
                      style: const TextStyle(
                          fontSize: 18,
                          color: Colors.white,
                          fontWeight: FontWeight.bold))
                ]),
        ),
      ),
    );
  }

  Widget _buildEmptyWidget(bool isDark) {
    return Center(
        child: Padding(
            padding: const EdgeInsets.all(32),
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.people_outline,
                  size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
              const SizedBox(height: 16),
              Text('no_parties'.tr(),
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white70 : Colors.black54)),
            ])));
  }

  Widget _buildNoResultsWidget(bool isDark) {
    return Center(
        child: Padding(
            padding: const EdgeInsets.all(32),
            child:
                Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.search_off,
                  size: 64, color: isDark ? Colors.grey[400] : Colors.grey),
              const SizedBox(height: 16),
              Text('no_search_results'.tr(),
                  style: TextStyle(
                      fontSize: 18,
                      color: isDark ? Colors.white70 : Colors.black54)),
            ])));
  }

  void _showSearchDialog(bool isDark) {
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: isDark ? ThemeHelper.darkCard : Colors.white,
          title: Row(children: [
            Icon(Icons.search, color: ThemeHelper.primaryColor),
            const SizedBox(width: 8),
            Text('search_party'.tr(),
                style: TextStyle(color: isDark ? Colors.white : Colors.black87))
          ]),
          content: TextField(
            autofocus: true,
            style: TextStyle(color: isDark ? Colors.white : Colors.black87),
            decoration: InputDecoration(
                hintText: 'search_by_code_name_phone'.tr(),
                prefixIcon: Icon(Icons.search,
                    color: isDark ? Colors.grey[400] : Colors.grey[600]),
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
                fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white),
            onChanged: (v) {
              _searchQuery = v;
              setDialogState(() {});
              setState(() {});
            },
          ),
          actions: [
            TextButton.icon(
                onPressed: () {
                  setState(() => _searchQuery = '');
                  Navigator.pop(ctx);
                },
                icon: const Icon(Icons.clear, size: 18),
                label: Text('clear'.tr())),
            TextButton.icon(
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(Icons.close, size: 18),
                label: Text('close'.tr())),
          ],
        ),
      ),
    );
  }
}
