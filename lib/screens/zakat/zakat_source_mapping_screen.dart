import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../models/zakat/zakat_profile.dart';
import '../../services/zakat/zakat_service.dart';

class ZakatSourceMappingScreen extends StatefulWidget {
  final String companyId;
  final ZakatProfile profile;
  const ZakatSourceMappingScreen({super.key, required this.companyId, required this.profile});

  @override
  State<ZakatSourceMappingScreen> createState() => _ZakatSourceMappingScreenState();
}

class _ZakatSourceMappingScreenState extends State<ZakatSourceMappingScreen> {
  final _service = ZakatService();
  final _nisabExchangeRate = TextEditingController();
  late DateTime _periodStart;
  late DateTime _periodEnd;
  late DateTime _calculationDate;
  bool _hawlComplete = false;
  bool _loading = true;
  bool _saving = false;
  bool _creating = false;
  bool _dirty = false;
  String? _error;
  Map<String, dynamic>? _catalog;
  Map<String, dynamic>? _snapshot;
  List<Map<String, dynamic>> _unassignedPartyLines = const [];
  final Map<String, String> _selectedPartyByLine = {};
  final Map<String, String> _partyReasons = {};
  final Map<String, Map<String, dynamic>> _edits = {};

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _periodStart = DateTime(now.year, 1, 1);
    _periodEnd = DateTime(now.year, now.month, now.day);
    _calculationDate = _periodEnd;
    _loadCatalog();
  }

  @override
  void dispose() {
    _nisabExchangeRate.dispose();
    super.dispose();
  }

  String _date(DateTime value) => DateFormat('yyyy-MM-dd').format(value);

  List<Map<String, dynamic>> get _accounts =>
      ((_catalog?['accounts'] as List?) ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);

  List<Map<String, dynamic>> get _inventory =>
      ((_catalog?['inventory_categories'] as List?) ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);

  String _key(String type, String sourceKey) => type + ':' + sourceKey;

  Map<String, dynamic> _choice(Map<String, dynamic> source, String type) {
    final key = _key(type, source['source_key'].toString());
    return _edits.putIfAbsent(key, () => {
      'source_type': type,
      'source_key': source['source_key'].toString(),
      'treatment': source['treatment'],
      'zakat_category_key': source['zakat_category_key'] ??
          (type == 'inventory_category' ? 'trade_inventory' : (source['code']?.toString() ?? 'general_account')),
      'valuation_method': source['valuation_method'] ??
          (type == 'inventory_category' ? 'moving_average' : 'ledger_balance'),
      'inventory_control_account_id': source['inventory_control_account_id'],
      'is_active': source['is_active'] ?? true,
    });
  }

  void _setTreatment(Map<String, dynamic> source, String type, String? value) {
    final choice = _choice(source, type);
    setState(() {
      if (value == null || value.isEmpty) {
        choice['treatment'] = choice['treatment'] == null ? null : 'excluded';
        choice['is_active'] = false;
      } else {
        choice['treatment'] = value;
        choice['is_active'] = true;
      }
      _dirty = true;
      if (type == 'inventory_category' &&
          !const ['included', 'deducted'].contains(choice['treatment'])) {
        choice['inventory_control_account_id'] = null;
      }
      _snapshot = null;
    });
  }

  Future<void> _loadCatalog() async {
    if (widget.profile.id == null) return;
    setState(() { _loading = true; _error = null; _snapshot = null; _unassignedPartyLines = const []; });
    try {
      final result = await _service.getSourceCatalog(
        companyId: widget.companyId,
        profileId: widget.profile.id!,
        asOf: _periodEnd,
      );
      if (!mounted) return;
      setState(() { _catalog = result; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _saveClassifications() async {
    if (widget.profile.id == null) return;
    final items = _edits.values
        .where((item) => item['treatment'] != null)
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
    for (final item in items) {
      if (item['source_type'] == 'inventory_category' &&
          item['is_active'] == true &&
          const ['included', 'deducted'].contains(item['treatment']) &&
          item['inventory_control_account_id'] == null) {
        setState(() => _error = 'zakat_inventory_control_account_required'.tr());
        return;
      }
    }
    if (items.isEmpty) {
      setState(() => _error = 'zakat_no_classifications_selected'.tr());
      return;
    }
    setState(() { _saving = true; _error = null; _snapshot = null; });
    try {
      final count = await _service.saveSourceClassifications(
        companyId: widget.companyId,
        profileId: widget.profile.id!,
        items: items,
      );
      _dirty = false;
      await _loadCatalog();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('zakat_classifications_saved'.tr() + ': ' + count.toString())),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _preview() async {
    if (widget.profile.id == null) return;
    if (_dirty) {
      setState(() => _error = 'zakat_save_before_preview'.tr());
      return;
    }
    setState(() { _saving = true; _error = null; });
    try {
      final result = await _service.getSourceSnapshot(
        companyId: widget.companyId,
        profileId: widget.profile.id!,
        asOf: _periodEnd,
      );
      final audit = Map<String, dynamic>.from(
        (result['party_dimension_audit'] as Map?) ?? const {},
      );
      final unassignedLines = audit['has_unassigned_open_balance'] == true
          ? await _service.getUnassignedPartyLines(
              companyId: widget.companyId,
              asOf: _periodEnd,
            )
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _snapshot = result;
        _unassignedPartyLines = unassignedLines;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<DateTime?> _pickDate(DateTime initial) => showDatePicker(
    context: context, initialDate: initial,
    firstDate: DateTime(1900), lastDate: DateTime(2200),
  );

  Future<void> _choosePeriodStart() async {
    final picked = await _pickDate(_periodStart);
    if (picked == null || !mounted) return;
    setState(() {
      _periodStart = picked;
      if (_periodStart.isAfter(_periodEnd)) _periodEnd = _periodStart;
      if (_calculationDate.isBefore(_periodStart) || _calculationDate.isAfter(_periodEnd)) {
        _calculationDate = _periodEnd;
      }
    });
    await _loadCatalog();
  }

  Future<void> _choosePeriodEnd() async {
    final picked = await _pickDate(_periodEnd);
    if (picked == null || !mounted) return;
    setState(() {
      _periodEnd = picked;
      if (_periodEnd.isBefore(_periodStart)) _periodStart = _periodEnd;
      if (_calculationDate.isAfter(_periodEnd) || _calculationDate.isBefore(_periodStart)) {
        _calculationDate = _periodEnd;
      }
    });
    await _loadCatalog();
  }

  Future<void> _chooseCalculationDate() async {
    final picked = await _pickDate(_calculationDate);
    if (picked == null || !mounted) return;
    if (picked.isBefore(_periodStart) || picked.isAfter(_periodEnd)) {
      setState(() => _error = 'zakat_calculation_date_outside_period'.tr());
      return;
    }
    setState(() { _calculationDate = picked; _error = null; });
  }

  Future<void> _createCalculation() async {
    if (widget.profile.id == null) return;
    if (_dirty) {
      setState(() => _error = 'zakat_save_before_preview'.tr());
      return;
    }
    if (_snapshot == null || _snapshot?['ready_for_calculation'] != true) {
      await _preview();
    }
    if (!mounted || _snapshot?['ready_for_calculation'] != true) return;

    double? nisabFx;
    if ((widget.profile.nisabCurrencyCode ?? widget.profile.baseCurrencyCode).toUpperCase() !=
        widget.profile.baseCurrencyCode.toUpperCase()) {
      nisabFx = double.tryParse(_nisabExchangeRate.text.trim());
      if (nisabFx == null || !nisabFx.isFinite || nisabFx <= 0) {
        setState(() => _error = 'zakat_nisab_fx_required'.tr());
        return;
      }
    }

    setState(() { _creating = true; _error = null; });
    try {
      final id = await _service.createCalculationFromSources(
        companyId: widget.companyId,
        profileId: widget.profile.id!,
        periodStart: _periodStart,
        periodEnd: _periodEnd,
        calculationDate: _calculationDate,
        isHawlComplete: _hawlComplete,
        nisabExchangeRate: nisabFx,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('zakat_calculation_created'.tr() + ': ' + id)),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  Widget _treatmentDropdown(Map<String, dynamic> source, String type, {required bool canManage}) {
    final choice = _choice(source, type);
    final current = choice['treatment'] as String?;
    final treatments = <String>[
      'included', 'deducted', 'excluded', 'deferred',
      if (type == 'ledger_account') 'manual_adjustment',
    ];
    return DropdownButtonFormField<String>(
      value: current,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'zakat_treatment'.tr(),
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      items: [
        DropdownMenuItem(value: '', child: Text('zakat_unclassified'.tr())),
        ...treatments.map((value) => DropdownMenuItem<String>(
          value: value,
          child: Text(('zakat_treatment_' + (value == 'manual_adjustment' ? 'manual' : value)).tr()),
        )),
      ],
      onChanged: canManage ? (value) => _setTreatment(source, type, value) : null,
    );
  }

  Widget _accountCard(Map<String, dynamic> account, {required bool canManage}) {
    final balance = account['balance_amount'];
    final missingFx = (account['missing_fx_count'] as num?)?.toInt() ?? 0;
    final parties = (account['party_balances'] as List?) ?? const [];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              account['code'].toString() + ' • ' +
                  (account['name_ar'] ?? account['name'] ?? '').toString(),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(balance == null
                ? 'zakat_balance_unavailable'.tr() + ' (' + missingFx.toString() + ')'
                : 'zakat_source_balance'.tr() + ': ' + balance.toString() + ' ' +
                    (account['currency_code'] ?? '').toString()),
            if (parties.isNotEmpty) ...[
              Text('zakat_party_balances'.tr() + ': ' + parties.length.toString()),
              for (final partyValue in parties.whereType<Map>())
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 12, top: 3),
                  child: Text(
                    (partyValue['party_name'] ?? 'zakat_unidentified_party'.tr()).toString() +
                        ': ' + (partyValue['balance_amount'] ?? 0).toString() +
                        ' ' + (account['currency_code'] ?? '').toString(),
                  ),
                ),
            ],
            const SizedBox(height: 10),
            TextFormField(
              initialValue: _choice(account, 'ledger_account')['zakat_category_key']?.toString(),
              decoration: InputDecoration(labelText: 'zakat_category_key_label'.tr(), border: const OutlineInputBorder(), isDense: true),
              readOnly: !canManage,
              onChanged: (value) { _choice(account, 'ledger_account')['zakat_category_key'] = value.trim(); _dirty = true; _snapshot = null; },
            ),
            const SizedBox(height: 10),
            _treatmentDropdown(account, 'ledger_account', canManage: canManage),
          ],
        ),
      ),
    );
  }

  Widget _inventoryCard(Map<String, dynamic> item, {required bool canManage}) {
    final choice = _choice(item, 'inventory_category');
    final needsControl = const ['included', 'deducted'].contains(choice['treatment']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              item['category_key'] == '__uncategorized__'
                  ? 'zakat_uncategorized_inventory'.tr()
                  : item['category_key'].toString(),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'zakat_product_count'.tr() + ': ' + (item['product_count'] ?? 0).toString() +
              ' • ' + 'zakat_quantity'.tr() + ': ' + (item['quantity'] ?? 0).toString(),
            ),
            Text(item['inventory_value'] == null
                ? 'zakat_inventory_valuation_incomplete'.tr() + ' (' +
                    (item['unresolved_positions'] ?? 0).toString() + ')'
                : 'zakat_inventory_value'.tr() + ': ' + item['inventory_value'].toString() +
                    ' ' + (item['currency_code'] ?? '').toString()),
            const SizedBox(height: 10),
            TextFormField(
              initialValue: choice['zakat_category_key']?.toString(),
              decoration: InputDecoration(labelText: 'zakat_category_key_label'.tr(), border: const OutlineInputBorder(), isDense: true),
              readOnly: !canManage,
              onChanged: (value) { choice['zakat_category_key'] = value.trim(); _dirty = true; _snapshot = null; },
            ),
            const SizedBox(height: 10),
            _treatmentDropdown(item, 'inventory_category', canManage: canManage),
            if (needsControl) ...[
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: choice['inventory_control_account_id'] as String?,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'zakat_inventory_control_account'.tr(),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: _accounts.map((account) => DropdownMenuItem<String>(
                  value: account['source_account_id'].toString(),
                  child: Text(account['code'].toString() + ' • ' + account['name'].toString()),
                )).toList(),
                onChanged: canManage ? (value) => setState(() {
                  choice['inventory_control_account_id'] = value;
                  _snapshot = null;
                  _dirty = true;
                }) : null,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _dateButton(String label, DateTime date, VoidCallback onPressed) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.calendar_today_outlined),
      label: Text(label + ': ' + _date(date)),
    );
  }

  Future<void> _assignPartyToLine(Map<String, dynamic> line) async {
    if (!context.read<AuthService>().hasPermission('zakat.manage')) return;
    final detailId = line['detail_id'].toString();
    final selection = _selectedPartyByLine[detailId];
    final reason = (_partyReasons[detailId] ?? '').trim();
    if (selection == null || reason.isEmpty) {
      setState(() => _error = 'zakat_party_reconciliation_required'.tr());
      return;
    }
    final parts = selection.split('::');
    if (parts.length != 2) return;
    setState(() { _saving = true; _error = null; });
    try {
      await _service.assignPartyToJournalLine(
        companyId: widget.companyId,
        journalDetailId: detailId,
        partyId: parts[0],
        partyType: parts[1],
        reason: reason,
      );
      _partyReasons.remove(detailId);
      _selectedPartyByLine.remove(detailId);
      await _preview();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('zakat_party_assignment_saved'.tr())),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _partyLineCard(Map<String, dynamic> line, {required bool canManage}) {
    final detailId = line['detail_id'].toString();
    final eligibleParties = ((line['eligible_parties'] as List?) ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              (line['account_code'] ?? '').toString() + ' • ' +
              (line['reference'] ?? '—').toString() + ' • ' +
              (line['date'] ?? '').toString(),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text((line['description'] ?? '').toString()),
            Text(
              'Debit: ' + (line['debit_base'] ?? '—').toString() +
              ' / Credit: ' + (line['credit_base'] ?? '—').toString() +
              ' ' + widget.profile.baseCurrencyCode,
            ),
            if (canManage && eligibleParties.isNotEmpty) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _selectedPartyByLine[detailId],
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'zakat_select_party'.tr(),
                  border: const OutlineInputBorder(),
                ),
                items: eligibleParties.map((party) {
                  final key = party['party_id'].toString() + '::' + party['party_type'].toString();
                  return DropdownMenuItem<String>(
                    value: key,
                    child: Text(
                      (party['party_name'] ?? '').toString() + ' • ' +
                      (party['party_type'] == 'customer'
                          ? 'customer'.tr()
                          : 'supplier'.tr()),
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (value) => setState(() {
                  if (value == null) {
                    _selectedPartyByLine.remove(detailId);
                  } else {
                    _selectedPartyByLine[detailId] = value;
                  }
                }),
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: ValueKey('zakat-party-reason-$detailId'),
                initialValue: _partyReasons[detailId] ?? '',
                maxLength: 1000,
                decoration: InputDecoration(
                  labelText: 'zakat_reconciliation_reason'.tr(),
                  border: const OutlineInputBorder(),
                ),
                onChanged: (value) => _partyReasons[detailId] = value,
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: OutlinedButton.icon(
                  onPressed: _saving || (_selectedPartyByLine[detailId]?.isEmpty ?? true)
                      ? null
                      : () => _assignPartyToLine(line),
                  icon: const Icon(Icons.link),
                  label: Text('zakat_assign_party'.tr()),
                ),
              ),
            ] else if (eligibleParties.isEmpty)
              Text('zakat_no_eligible_parties'.tr()),
          ],
        ),
      ),
    );
  }

  Widget _snapshotCard() {
    if (_snapshot == null) return const SizedBox.shrink();
    final ready = _snapshot?['ready_for_calculation'] == true;
    final partyAudit = Map<String, dynamic>.from(
      (_snapshot?['party_dimension_audit'] as Map?) ?? const {},
    );
    final partyAccounts = ((partyAudit['accounts'] as List?) ?? const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList(growable: false);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(ready ? Icons.verified_outlined : Icons.warning_amber_outlined,
                    color: ready ? Colors.green : Theme.of(context).colorScheme.error),
                const SizedBox(width: 8),
                Expanded(child: Text(
                  ready ? 'zakat_sources_ready'.tr() : 'zakat_sources_incomplete'.tr(),
                  style: Theme.of(context).textTheme.titleMedium,
                )),
              ],
            ),
            const SizedBox(height: 10),
            Text('zakat_eligible_assets'.tr() + ': ' + (_snapshot?['eligible_assets'] ?? 0).toString()),
            Text('zakat_deductible_liabilities'.tr() + ': ' + (_snapshot?['deductible_liabilities'] ?? 0).toString()),
            Text('zakat_adjustments'.tr() + ': ' + (_snapshot?['adjustments'] ?? 0).toString()),
            const Divider(),
            Text(
              'zakatable_base'.tr() + ': ' + (_snapshot?['zakatable_base'] ?? 0).toString() +
                  ' ' + widget.profile.baseCurrencyCode,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            if (!ready) ...[
              const SizedBox(height: 8),
              Text('zakat_unclassified_accounts'.tr() + ': ' +
                  (_snapshot?['unclassified_account_count'] ?? 0).toString()),
              Text('zakat_unclassified_inventory'.tr() + ': ' +
                  (_snapshot?['unclassified_inventory_category_count'] ?? 0).toString()),
            ],
            if (partyAudit['has_unassigned_open_balance'] == true) ...[
              const Divider(),
              Text(
                'zakat_party_dimension_incomplete'.tr(),
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                'zakat_party_dimension_lines'.tr() + ': ' +
                    (partyAudit['unassigned_party_line_count'] ?? 0).toString(),
              ),
              Text(
                'zakat_party_dimension_balance'.tr() + ': ' +
                    (partyAudit['unassigned_net_balance'] ?? 0).toString() +
                    ' ' + widget.profile.baseCurrencyCode,
              ),
              Text('zakat_party_dimension_guidance'.tr()),
              for (final account in partyAccounts)
                Text(
                  (account['code'] ?? '').toString() + ' - ' +
                      (account['name'] ?? '').toString() + ': ' +
                      (account['missing_party_line_count'] ?? 0).toString() +
                      ' / ' + (account['unassigned_balance'] ?? 0).toString(),
                ),
              const SizedBox(height: 8),
              Text('zakat_unassigned_journal_lines'.tr(),
                  style: Theme.of(context).textTheme.titleSmall),
              if (_unassignedPartyLines.isEmpty)
                Text('zakat_no_unassigned_party_lines'.tr()),
              for (final line in _unassignedPartyLines)
                _partyLineCard(
                  line,
                  canManage: context.read<AuthService>().hasPermission('zakat.manage'),
                ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canManage = context.read<AuthService>().hasPermission('zakat.manage');
    final accounts = _accounts.where((a) =>
      a['is_classified'] == true ||
      (a['balance_amount'] != null && (a['balance_amount'] as num).abs() > 0.000001) ||
      ((a['missing_fx_count'] as num?)?.toInt() ?? 0) > 0
    ).toList();
    return Scaffold(
      appBar: AppBar(
        title: Text('zakat_source_mapping'.tr()),
        actions: [IconButton(onPressed: _loading ? null : _loadCatalog, icon: const Icon(Icons.refresh))],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadCatalog,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_error != null)
                    Card(child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text('error'.tr() + ': ' + _error!),
                    )),
                  Text(
                    widget.profile.frameworkKey + ' • ' + widget.profile.countryCode +
                        ' • ' + widget.profile.baseCurrencyCode,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text('zakat_source_mapping_help'.tr()),
                  const SizedBox(height: 8),
                  Text('zakat_party_subledger_note'.tr(), style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  _dateButton('zakat_period_start'.tr(), _periodStart, _choosePeriodStart),
                  _dateButton('zakat_period_end'.tr(), _periodEnd, _choosePeriodEnd),
                  _dateButton('zakat_calculation_date'.tr(), _calculationDate, _chooseCalculationDate),
                  const SizedBox(height: 12),
                  Text('zakat_ledger_sources'.tr(), style: Theme.of(context).textTheme.titleLarge),
                  if (accounts.isEmpty) Text('zakat_no_nonzero_accounts'.tr()),
                  ...accounts.map((account) => _accountCard(account, canManage: canManage)),
                  const SizedBox(height: 12),
                  Text('zakat_inventory_sources'.tr(), style: Theme.of(context).textTheme.titleLarge),
                  if (_inventory.isEmpty) Text('zakat_no_inventory_sources'.tr()),
                  ..._inventory.map((item) => _inventoryCard(item, canManage: canManage)),
                  const SizedBox(height: 12),
                  if (canManage)
                    FilledButton.icon(
                      onPressed: _saving ? null : _saveClassifications,
                      icon: const Icon(Icons.save_outlined),
                      label: Text(_saving ? 'saving'.tr() : 'zakat_save_classifications'.tr()),
                    ),
                  OutlinedButton.icon(
                    onPressed: _saving ? null : _preview,
                    icon: const Icon(Icons.preview_outlined),
                    label: Text('zakat_preview_sources'.tr()),
                  ),
                  _snapshotCard(),
                  if ((widget.profile.nisabCurrencyCode ?? widget.profile.baseCurrencyCode).toUpperCase() !=
                      widget.profile.baseCurrencyCode.toUpperCase())
                    TextFormField(
                      controller: _nisabExchangeRate,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: 'zakat_nisab_exchange_rate'.tr(),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _hawlComplete,
                    onChanged: (value) => setState(() => _hawlComplete = value ?? false),
                    title: Text('zakat_hawl_complete_confirmation'.tr()),
                  ),
                  if (canManage)
                    FilledButton.icon(
                    onPressed: _creating || _saving || _snapshot?['ready_for_calculation'] != true
                        ? null : _createCalculation,
                    icon: _creating
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.calculate_outlined),
                    label: Text('zakat_create_from_live_sources'.tr()),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }
}
