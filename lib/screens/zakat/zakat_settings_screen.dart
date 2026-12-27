import 'package:material_ui/material_ui.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models/zakat/zakat_profile.dart';
import '../../services/auth_service.dart';
import '../../services/zakat/zakat_service.dart';
import 'zakat_source_mapping_screen.dart';

class ZakatSettingsScreen extends StatefulWidget {
  const ZakatSettingsScreen({super.key});
  @override
  State<ZakatSettingsScreen> createState() => _ZakatSettingsScreenState();
}

class _ZakatSettingsScreenState extends State<ZakatSettingsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _service = ZakatService();
  final _country = TextEditingController();
  final _jurisdiction = TextEditingController();
  final _framework = TextEditingController();
  final _version = TextEditingController();
  final _legalReference = TextEditingController();
  final _currency = TextEditingController();
  final _nisab = TextEditingController();
  final _nisabBasis = TextEditingController();
  final _rate = TextEditingController();
  final _nisabCurrency = TextEditingController();
  String _method = 'net_assets';
  String _calendar = 'gregorian';
  DateTime _effectiveFrom = DateTime.now();
  bool _loading = true;
  bool _saving = false;
  String? _companyId;
  List<ZakatProfile> _profiles = const [];
  List<Map<String, dynamic>> _calculations = const [];
  Map<String, List<Map<String, dynamic>>> _paymentsByCalculation = const <String, List<Map<String, dynamic>>>{};
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() {
    _country.dispose(); _jurisdiction.dispose(); _framework.dispose();
    _version.dispose(); _legalReference.dispose(); _currency.dispose();
    _nisab.dispose(); _nisabBasis.dispose(); _rate.dispose(); _nisabCurrency.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final companyId = await context.read<AuthService>().getCurrentCompanyId();
      if (companyId == null || companyId.isEmpty) throw StateError('zakat_company_required');
      final results = await Future.wait([
        _service.getProfiles(companyId),
        _service.getCalculations(companyId),
        _service.getPayments(companyId),
      ]);
      if (!mounted) return;
      final paymentRows = results[2] as List<Map<String, dynamic>>;
      final paymentMap = <String, List<Map<String, dynamic>>>{};
      for (final payment in paymentRows) {
        final calculationId = payment['calculation_id']?.toString();
        if (calculationId == null || calculationId.isEmpty) continue;
        paymentMap.putIfAbsent(calculationId, () => <Map<String, dynamic>>[]).add(payment);
      }
      setState(() {
        _companyId = companyId;
        _profiles = results[0] as List<ZakatProfile>;
        _calculations = results[1] as List<Map<String, dynamic>>;
        _paymentsByCalculation = paymentMap;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate() || _companyId == null) return;
    setState(() { _saving = true; _error = null; });
    try {
      final profile = ZakatProfile(
        companyId: _companyId!,
        countryCode: _country.text.trim().toUpperCase(),
        jurisdictionCode: _emptyToNull(_jurisdiction.text),
        frameworkKey: _framework.text.trim(),
        frameworkVersion: _emptyToNull(_version.text),
        legalReference: _emptyToNull(_legalReference.text),
        calculationMethod: _method,
        calendarType: _calendar,
        baseCurrencyCode: _currency.text.trim().toUpperCase(),
        nisabBasis: _emptyToNull(_nisabBasis.text),
        nisabAmount: _nisab.text.trim().isEmpty ? null : double.parse(_nisab.text),
        nisabCurrencyCode: _emptyToNull(_nisabCurrency.text)?.toUpperCase(),
        rate: _rate.text.trim().isEmpty ? null : double.parse(_rate.text),
        effectiveFrom: _effectiveFrom,
        ruleset: const {},
        verificationStatus: 'draft',
        isActive: false,
      );
      await _service.createProfile(profile);
      if (!mounted) return;
      _country.clear(); _jurisdiction.clear(); _framework.clear();
      _version.clear(); _legalReference.clear(); _currency.clear();
      _nisab.clear(); _nisabBasis.clear(); _rate.clear(); _nisabCurrency.clear();
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('zakat_profile_saved_draft'.tr())));
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<String?> _requestReviewNote(String title) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'zakat_review_notes'.tr(),
            border: const OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text('cancel'.tr())),
          FilledButton(
            onPressed: () {
              final note = controller.text.trim();
              if (note.isNotEmpty) Navigator.pop(dialogContext, note);
            },
            child: Text('confirm'.tr()),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _verifyProfile(ZakatProfile profile, String decision) async {
    final note = await _requestReviewNote('zakat_framework_verification'.tr());
    if (note == null || _companyId == null || profile.id == null) return;
    try {
      await _service.reviewProfile(
        companyId: _companyId!,
        profileId: profile.id!,
        decision: decision,
        notes: note,
      );
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _reviewCalculation(Map<String, dynamic> calculation) async {
    final note = await _requestReviewNote('zakat_calculation_review'.tr());
    if (note == null || _companyId == null) return;
    try {
      await _service.reviewCalculation(
        companyId: _companyId!,
        calculationId: calculation['id'].toString(),
        notes: note,
      );
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _approveCalculation(Map<String, dynamic> calculation) async {
    final note = await _requestReviewNote('zakat_calculation_approval'.tr());
    if (note == null || _companyId == null) return;
    try {
      await _service.approveCalculation(
        companyId: _companyId!,
        calculationId: calculation['id'].toString(),
        notes: note,
      );
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _recordPayment(Map<String, dynamic> calculation) async {
    if (_companyId == null) return;
    try {
      final vouchers = await _service.getAvailablePaymentVouchers(_companyId!);
      if (!mounted) return;
      if (vouchers.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('zakat_no_available_payment_vouchers'.tr())),
        );
        return;
      }
      final notesController = TextEditingController();
      String? selectedVoucherId;
      final selection = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            final selected = vouchers.where((v) => v['id']?.toString() == selectedVoucherId);
            final selectedVoucher = selected.isEmpty ? null : selected.first;
            return AlertDialog(
              title: Text('zakat_register_payment'.tr()),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      value: selectedVoucherId,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: 'zakat_choose_posted_payment_voucher'.tr(),
                        border: const OutlineInputBorder(),
                      ),
                      items: vouchers.map((voucher) => DropdownMenuItem<String>(
                        value: voucher['id'].toString(),
                        child: Text(
                          (voucher['voucher_number'] ?? '').toString() + ' • ' +
                          (voucher['amount'] ?? 0).toString() + ' ' +
                          (voucher['currency_code'] ?? '').toString(),
                          overflow: TextOverflow.ellipsis,
                        ),
                      )).toList(),
                      onChanged: (value) => setDialogState(() => selectedVoucherId = value),
                    ),
                    if (selectedVoucher != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        'zakat_payment_base_amount'.tr() + ': ' +
                        (selectedVoucher['base_amount'] ?? 0).toString() + ' ' +
                        (calculation['currency_code'] ?? '').toString(),
                      ),
                      Text(
                        'date'.tr() + ': ' +
                        (selectedVoucher['payment_date'] ?? '').toString(),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesController,
                      maxLength: 1000,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'zakat_payment_notes'.tr(),
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: Text('cancel'.tr()),
                ),
                FilledButton(
                  onPressed: selectedVoucherId == null ? null : () => Navigator.pop(
                    dialogContext,
                    {'voucher_id': selectedVoucherId, 'notes': notesController.text.trim()},
                  ),
                  child: Text('confirm'.tr()),
                ),
              ],
            );
          },
        ),
      );
      notesController.dispose();
      if (selection == null || !mounted) return;
      await _service.recordPayment(
        companyId: _companyId!,
        calculationId: calculation['id'].toString(),
        voucherId: selection['voucher_id'].toString(),
        notes: (selection['notes'] as String?)?.isEmpty == true ? null : selection['notes'] as String?,
      );
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('zakat_payment_recorded'.tr())),
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  String _paymentStatusLabel(String status) {
    switch (status) {
      case 'recorded': return 'zakat_payment_status_recorded'.tr();
      case 'reversed': return 'zakat_payment_status_reversed'.tr();
      default: return status;
    }
  }

  Widget _paymentHistory(Map<String, dynamic> calculation) {
    final calculationId = calculation['id'].toString();
    final payments = _paymentsByCalculation[calculationId] ?? const [];
    final canManage = context.read<AuthService>().hasPermission('zakat.manage');
    final canRecord = canManage &&
        const ['approved', 'partially_paid'].contains(calculation['status']);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
          Text('zakat_payments'.tr(), style: Theme.of(context).textTheme.titleSmall),
          if (payments.isEmpty) Text('zakat_no_payments'.tr()),
          ...payments.map((payment) => ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              payment['status'] == 'reversed'
                  ? Icons.undo_outlined
                  : Icons.payments_outlined,
            ),
            title: Text(
              (payment['voucher_number'] ?? payment['reference_number'] ?? '').toString() +
              ' • ' + (payment['base_amount'] ?? 0).toString() + ' ' +
              (calculation['currency_code'] ?? '').toString(),
            ),
            subtitle: Text(
              (payment['payment_date'] ?? '').toString() + ' • ' +
              (payment['amount'] ?? 0).toString() + ' ' +
              (payment['currency_code'] ?? '').toString() + ' • ' +
              _paymentStatusLabel((payment['status'] ?? '').toString()),
            ),
          )),
          if (canRecord)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton.tonalIcon(
                onPressed: () => _recordPayment(calculation),
                icon: const Icon(Icons.payment),
                label: Text('zakat_register_payment'.tr()),
              ),
            ),
        ],
      ),
    );
  }

  String? _emptyToNull(String value) => value.trim().isEmpty ? null : value.trim();
  String? _requiredText(String? value) => value == null || value.trim().isEmpty ? 'required'.tr() : null;

  Widget _field(TextEditingController controller, String label, {bool required = false, TextInputType keyboard = TextInputType.text}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller, keyboardType: keyboard,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        validator: required ? _requiredText : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('zakat_module'.tr()), actions: [IconButton(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh))]),
      body: _loading ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null) Card(child: Padding(padding: const EdgeInsets.all(12), child: Text('${'error'.tr()}: $_error'))),
            if (context.read<AuthService>().hasPermission('zakat.manage'))
              Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('zakat_profile_new'.tr(), style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 8),
                    Text('zakat_global_framework_note'.tr()),
                    const SizedBox(height: 16),
                    _field(_country, 'zakat_country_iso'.tr(), required: true),
                    _field(_jurisdiction, 'zakat_jurisdiction'.tr()),
                    _field(_framework, 'zakat_framework_key'.tr(), required: true),
                    _field(_version, 'zakat_framework_version'.tr()),
                    _field(_legalReference, 'zakat_legal_reference'.tr()),
                    _field(_currency, 'zakat_base_currency'.tr(), required: true),
                    DropdownButtonFormField<String>(
                      value: _method,
                      decoration: InputDecoration(labelText: 'zakat_calculation_method'.tr(), border: const OutlineInputBorder()),
                      items: [
                        DropdownMenuItem(value: 'net_assets', child: Text('zakat_method_net_assets'.tr())),
                        DropdownMenuItem(value: 'sources_and_uses', child: Text('zakat_method_sources_uses'.tr())),
                        DropdownMenuItem(value: 'custom_ruleset', child: Text('zakat_method_custom'.tr())),
                      ],
                      onChanged: (v) => setState(() => _method = v ?? _method),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _calendar,
                      decoration: InputDecoration(labelText: 'zakat_calendar'.tr(), border: const OutlineInputBorder()),
                      items: [
                        DropdownMenuItem(value: 'hijri', child: Text('zakat_calendar_hijri'.tr())),
                        DropdownMenuItem(value: 'gregorian', child: Text('zakat_calendar_gregorian'.tr())),
                        DropdownMenuItem(value: 'fiscal', child: Text('zakat_calendar_fiscal'.tr())),
                        DropdownMenuItem(value: 'custom', child: Text('zakat_calendar_custom'.tr())),
                      ],
                      onChanged: (v) => setState(() => _calendar = v ?? _calendar),
                    ),
                    const SizedBox(height: 12),
                    _field(_nisab, 'zakat_nisab_amount_optional'.tr(), keyboard: const TextInputType.numberWithOptions(decimal: true)),
                    _field(_nisabBasis, 'zakat_nisab_basis_optional'.tr()),
                    _field(_nisabCurrency, 'zakat_nisab_currency_optional'.tr()),
                    _field(_rate, 'zakat_rate_optional'.tr(), keyboard: const TextInputType.numberWithOptions(decimal: true)),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final date = await showDatePicker(context: context, initialDate: _effectiveFrom, firstDate: DateTime(1900), lastDate: DateTime(2200));
                        if (date != null) setState(() => _effectiveFrom = date);
                      },
                      icon: const Icon(Icons.calendar_today),
                      label: Text('${'zakat_effective_from'.tr()}: ${DateFormat('yyyy-MM-dd').format(_effectiveFrom)}'),
                    ),
                    const SizedBox(height: 12),
                    Text('zakat_profile_draft_warning'.tr(), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save),
                      label: Text('save'.tr()),
                    ),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text('zakat_profiles'.tr(), style: Theme.of(context).textTheme.titleLarge),
            if (_profiles.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text('zakat_no_profiles'.tr())),
            ..._profiles.map((profile) => Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.policy_outlined),
                    title: Text('${profile.frameworkKey} • ${profile.countryCode}'),
                    subtitle: Text('${profile.jurisdictionCode ?? ''} • ${profile.baseCurrencyCode} • ${profile.verificationStatus}'),
                    trailing: Icon(profile.isActive ? Icons.verified : Icons.pending_outlined),
                  ),
                  if (context.read<AuthService>().hasPermission('zakat.manage') ||
                      context.read<AuthService>().hasPermission('zakat.view'))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final changed = await Navigator.of(context).push<bool>(
                              MaterialPageRoute(
                                builder: (_) => ZakatSourceMappingScreen(
                                  companyId: _companyId!,
                                  profile: profile,
                                ),
                              ),
                            );
                            if (changed == true) await _load();
                          },
                          icon: const Icon(Icons.account_tree_outlined),
                          label: Text('zakat_source_mapping'.tr()),
                        ),
                      ),
                    ),
                  if (context.read<AuthService>().isOwner && profile.verificationStatus == 'draft')
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(
                            onPressed: () => _verifyProfile(profile, 'rejected'),
                            child: Text('zakat_reject_framework'.tr()),
                          ),
                          FilledButton(
                            onPressed: () => _verifyProfile(profile, 'verified'),
                            child: Text('zakat_verify_framework'.tr()),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            )),
            const SizedBox(height: 16),
            Text('zakat_calculations'.tr(), style: Theme.of(context).textTheme.titleLarge),
            if (_calculations.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text('zakat_no_calculations'.tr())),
            ..._calculations.map((calculation) => Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.calculate_outlined),
                    title: Text('${calculation['amount_due'] ?? 0} ${calculation['currency_code'] ?? ''}'),
                    subtitle: Text('${calculation['period_start']} – ${calculation['period_end']} • ${calculation['status']}'),
                  ),
                  if (context.read<AuthService>().hasPermission('zakat.review') && calculation['status'] == 'calculated')
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        onPressed: () => _reviewCalculation(calculation),
                        child: Text('zakat_review_action'.tr()),
                      ),
                    ),
                  if (context.read<AuthService>().hasPermission('zakat.approve') && calculation['status'] == 'under_review')
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton(
                        onPressed: () => _approveCalculation(calculation),
                        child: Text('zakat_approve_action'.tr()),
                      ),
                    ),
                  _paymentHistory(calculation),
                ],
              ),
            )),
          ],
        ),
      ),
    );
  }
}
