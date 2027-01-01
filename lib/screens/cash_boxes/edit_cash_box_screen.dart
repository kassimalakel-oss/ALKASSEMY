// lib/screens/cash_boxes/edit_cash_box_screen.dart
// ============================================================
// 💰 شاشة تعديل صندوق
// ============================================================

import 'package:material_ui/material_ui.dart';
import '../../widgets/common/responsive_page_content.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import '../../providers/permission_provider.dart';
import '../../services/auth_service.dart';
import '../../services/cash_box_service.dart';
import '../../services/branch_service.dart';
import '../../services/currency_service.dart';
import '../../services/period_service.dart';
import '../../models/cash_box_model.dart';
import '../../models/branch_model.dart';
import '../../models/currency_model.dart';
import '../../models/fiscal_period_model.dart';
import '../../utils/theme_helper.dart';

class EditCashBoxScreen extends StatefulWidget {
  final String cashBoxId;

  const EditCashBoxScreen({
    super.key,
    required this.cashBoxId,
  });

  @override
  State<EditCashBoxScreen> createState() => _EditCashBoxScreenState();
}

class _EditCashBoxScreenState extends State<EditCashBoxScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _nameArController = TextEditingController();
  final _openingBalanceController = TextEditingController();
  final _descriptionController = TextEditingController();

  CashBoxModel? _cashBox;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  String? _selectedBranchId;
  String? _selectedPeriodId;
  String _selectedCurrencyCode = 'YER';
  String _selectedBoxType = 'main';
  bool _isDefault = false;

  List<BranchModel> _branches = [];
  List<CurrencyModel> _currencies = [];
  List<FiscalPeriodModel> _periods = [];

  final CashBoxService _cashBoxService = CashBoxService();
  final BranchService _branchService = BranchService();
  final CurrencyService _currencyService = CurrencyService();
  final PeriodService _periodService = PeriodService();

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameArController.dispose();
    _openingBalanceController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId == null) {
        throw Exception('company_logo_no_company'.tr());
      }

      // 1. جلب بيانات الصندوق
      final cashBox = await _cashBoxService.getCashBoxById(widget.cashBoxId);
      if (cashBox == null) {
        throw Exception('tr_local_5ce6fb'.tr());
      }

      // 2. جلب الفروع، العملات، الفترات
      final branches = await _branchService.getActiveBranches(companyId);
      final currencies = await _currencyService.getActiveCurrencies();
      final periods = await _periodService.getOpenPeriods(companyId);

      // 3. تعبئة الحقول
      _cashBox = cashBox;
      _nameController.text = cashBox.name;
      _nameArController.text = cashBox.nameAr;
      _openingBalanceController.text =
          cashBox.openingBalance.toStringAsFixed(2);
      _descriptionController.text = cashBox.description ?? '';
      _selectedBranchId = cashBox.branchId;
      _selectedPeriodId = cashBox.periodId;
      _selectedCurrencyCode = cashBox.currencyCode;
      _selectedBoxType = cashBox.boxType;
      _isDefault = cashBox.isDefault;

      _branches = branches;
      _currencies = currencies;
      _periods = periods;

      setState(() {
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _saveCashBox() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    // التحقق من الصلاحية
    final permissionProvider =
        Provider.of<PermissionProvider>(context, listen: false);
    if (!permissionProvider.hasPermission('cash_boxes.edit') &&
        !permissionProvider.isAdmin) {
      _showPermissionDeniedMessage();
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companyId = await authService.getCurrentCompanyId();

      if (companyId == null) {
        throw Exception('company_logo_no_company'.tr());
      }

      final updateData = <String, dynamic>{
        'name': _nameController.text.trim(),
        'name_ar': _nameArController.text.trim().isNotEmpty
            ? _nameArController.text.trim()
            : _nameController.text.trim(),
        'box_type': _selectedBoxType,
        'currency_code': _selectedCurrencyCode,
        'branch_id': _selectedBranchId,
        'period_id': _selectedPeriodId,
        'is_default': _isDefault,
        'description': _descriptionController.text.trim().isNotEmpty
            ? _descriptionController.text.trim()
            : null,
      };

      // تحديث رصيد الافتتاح (إذا تم تغييره)
      final newOpeningBalance =
          double.tryParse(_openingBalanceController.text) ?? 0;
      if (newOpeningBalance != _cashBox!.openingBalance) {
        updateData['opening_balance'] = newOpeningBalance;
        // تحديث الرصيد الحالي بناءً على الرصيد الجديد (إذا كان الصندوق جديداً)
        // يجب أن يتم التعامل مع هذا بعناية؛ لكننا سنترك تحديث الرصيد للخدمة
      }

      final updatedCashBox = await _cashBoxService.updateCashBox(
        widget.cashBoxId,
        updateData,
      );

      if (updatedCashBox != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('cash_box_updated_successfully'.tr()),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      } else {
        throw Exception('tr_local_d29f9d'.tr());
      }
    } catch (e) {
      setState(() {
        _error = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  void _showPermissionDeniedMessage() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('permission_denied_cash_box_edit'.tr()),
        backgroundColor: Colors.red,
      ),
    );
  }

  List<Map<String, dynamic>> get _boxTypes => [
        {
          'value': 'main',
          'label': 'main_cash_box'.tr(),
          'icon': Icons.account_balance
        },
        {
          'value': 'secondary',
          'label': 'secondary_cash_box'.tr(),
          'icon': Icons.account_balance_wallet
        },
        {
          'value': 'pos',
          'label': 'pos_cash_box'.tr(),
          'icon': Icons.point_of_sale
        },
        {'value': 'petty', 'label': 'petty_cash'.tr(), 'icon': Icons.money},
      ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pc = ThemeHelper.primaryColor;
    final settings = context.watch<SettingsProvider>();

    final canEdit = Provider.of<PermissionProvider>(context)
            .hasPermission('cash_boxes.edit') ||
        Provider.of<PermissionProvider>(context).isAdmin;

    if (!canEdit && !_isLoading) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('edit_cash_box'.tr()),
          centerTitle: true,
          backgroundColor: Theme.of(context).colorScheme.surface,
          foregroundColor: Theme.of(context).colorScheme.onSurface,
          elevation: 0,
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.lock_outline,
                  size: 64,
                  color: isDark ? Colors.grey[400] : Colors.grey,
                ),
                const SizedBox(height: 16),
                Text(
                  'permission_denied_cash_box_edit'.tr(),
                  style: TextStyle(
                    fontSize: 18,
                    color: isDark ? Colors.white70 : Colors.black54,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'contact_admin'.tr(),
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? Colors.grey[500] : Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('edit_cash_box'.tr()),
        centerTitle: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          if (settings.currencyCode.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                settings.currencyCode,
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
        ],
      ),
      body: ResponsivePageContent(child: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ✅ عرض الكود (للقراءة فقط)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.code,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'code'.tr(),
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? Colors.grey[400]
                                    : Colors.grey[600],
                              ),
                            ),
                            Text(
                              _cashBox?.code ?? '',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ✅ اسم الصندوق (بالعربية)
                  _buildTextField(
                    controller: _nameArController,
                    label: 'name_ar'.tr(),
                    hint: 'enter_cash_box_name_ar'.tr(),
                    icon: Icons.text_fields,
                    isDark: isDark,
                    pc: pc,
                  ),
                  const SizedBox(height: 16),

                  // ✅ اسم الصندوق (بالإنجليزية)
                  _buildTextField(
                    controller: _nameController,
                    label: 'name'.tr(),
                    hint: 'enter_cash_box_name'.tr(),
                    icon: Icons.text_fields,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'name_required'.tr();
                      }
                      return null;
                    },
                    isDark: isDark,
                    pc: pc,
                  ),
                  const SizedBox(height: 16),

                  // ✅ نوع الصندوق
                  _buildDropdown(
                    value: _selectedBoxType,
                    label: 'cash_box_type'.tr(),
                    hint: 'select_cash_box_type'.tr(),
                    icon: Icons.category,
                    items: _boxTypes.map((type) {
                      return DropdownMenuItem<String>(
                        value: type['value'] as String,
                        child: Row(
                          children: [
                            Icon(type['icon'] as IconData, size: 20),
                            const SizedBox(width: 8),
                            Text(type['label'] as String),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setState(() {
                        _selectedBoxType = value!;
                      });
                    },
                    isDark: isDark,
                  ),
                  const SizedBox(height: 16),

                  // ✅ العملة
                  _buildDropdown(
                    value: _selectedCurrencyCode,
                    label: 'currency'.tr(),
                    hint: 'select_currency'.tr(),
                    icon: Icons.currency_exchange,
                    items: _currencies.map((currency) {
                      return DropdownMenuItem<String>(
                        value: currency.code,
                        child: Row(
                          children: [
                            Text(currency.symbol ?? currency.code),
                            const SizedBox(width: 8),
                            Text(currency.code),
                            const SizedBox(width: 8),
                            Text(
                              '(${currency.name})',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey[600],
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setState(() {
                        _selectedCurrencyCode = value!;
                      });
                    },
                    isDark: isDark,
                  ),
                  const SizedBox(height: 16),

                  // ✅ الفرع
                  _buildDropdown(
                    value: _selectedBranchId,
                    label: 'branch'.tr(),
                    hint: 'select_branch'.tr(),
                    icon: Icons.storefront,
                    items: [
                      DropdownMenuItem<String>(
                        value: null,
                        child: Text('select_branch'.tr()),
                      ),
                      ..._branches.map((branch) {
                        return DropdownMenuItem<String>(
                          value: branch.id,
                          child: Text(branch.displayName),
                        );
                      }),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _selectedBranchId = value;
                      });
                    },
                    isDark: isDark,
                  ),
                  const SizedBox(height: 16),

                  // ✅ الفترة المالية
                  _buildDropdown(
                    value: _selectedPeriodId,
                    label: 'period'.tr(),
                    hint: 'select_period'.tr(),
                    icon: Icons.calendar_month,
                    items: [
                      DropdownMenuItem<String>(
                        value: null,
                        child: Text('no_period'.tr()),
                      ),
                      ..._periods.map((period) {
                        return DropdownMenuItem<String>(
                          value: period.id,
                          child: Row(
                            children: [
                              Icon(
                                period.isOpen ? Icons.check_circle : Icons.lock,
                                size: 16,
                                color:
                                    period.isOpen ? Colors.green : Colors.red,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  period.periodName,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _selectedPeriodId = value;
                      });
                    },
                    isDark: isDark,
                  ),
                  const SizedBox(height: 16),

                  // ✅ رصيد الافتتاح
                  _buildTextField(
                    controller: _openingBalanceController,
                    label: 'opening_balance'.tr(),
                    hint: '0.00',
                    icon: Icons.money,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    suffixText: _selectedCurrencyCode,
                    validator: (value) {
                      if (value != null && value.isNotEmpty) {
                        final num = double.tryParse(value);
                        if (num == null || num < 0) {
                          return 'opening_balance_positive'.tr();
                        }
                      }
                      return null;
                    },
                    isDark: isDark,
                    pc: pc,
                  ),
                  const SizedBox(height: 16),

                  // ✅ هل هو الصندوق الافتراضي؟
                  SwitchListTile(
                    title: Text('set_as_default_cash_box'.tr()),
                    subtitle: Text(
                      'default_cash_box_description'.tr(),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.grey[400] : Colors.grey,
                      ),
                    ),
                    value: _isDefault,
                    onChanged: (value) {
                      setState(() {
                        _isDefault = value;
                      });
                    },
                    activeThumbColor: pc,
                    tileColor: isDark ? Colors.grey[850] : Colors.grey[50],
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ✅ الوصف
                  _buildTextField(
                    controller: _descriptionController,
                    label: 'description'.tr(),
                    hint: 'enter_description'.tr(),
                    icon: Icons.note,
                    maxLines: 3,
                    isDark: isDark,
                    pc: pc,
                  ),
                  const SizedBox(height: 24),

                  // ✅ عرض الأخطاء
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Colors.red),
                        textAlign: TextAlign.center,
                      ),
                    ),

                  // ✅ زر الحفظ
                  ElevatedButton(
                    onPressed: _isSaving ? null : _saveCashBox,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: pc,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: pc.withValues(alpha: 0.6),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: isDark ? 2 : 4,
                    ),
                    child: _isSaving
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          )
                        : Text(
                            'save'.tr(),
                            style: const TextStyle(
                              fontSize: 18,
                              color: Colors.white,
                            ),
                          ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          if (_isLoading)
            Container(
              color: Colors.black.withValues(alpha: 0.3),
              child: Center(
                child: CircularProgressIndicator(color: pc),
              ),
            ),
        ],
      )),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    String? suffixText,
    String? Function(String?)? validator,
    int maxLines = 1,
    required bool isDark,
    Color? pc,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      style: TextStyle(
        color: isDark ? Colors.white : Colors.black87,
      ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: TextStyle(
          color: isDark ? Colors.grey[400] : null,
        ),
        prefixIcon: Icon(
          icon,
          color: isDark ? Colors.grey[400] : null,
        ),
        suffixText: suffixText,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
            color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
            color: pc ?? ThemeHelper.primaryColor,
            width: 2,
          ),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      validator: validator,
    );
  }

  Widget _buildDropdown<T>({
    required T? value,
    required String label,
    required String hint,
    required IconData icon,
    required List<DropdownMenuItem<T>> items,
    required void Function(T?) onChanged,
    required bool isDark,
  }) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: TextStyle(
          color: isDark ? Colors.grey[400] : null,
        ),
        prefixIcon: Icon(
          icon,
          color: isDark ? Colors.grey[400] : null,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(
            color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
          ),
        ),
        filled: true,
        fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
      ),
      dropdownColor: isDark ? ThemeHelper.darkCard : Colors.white,
      style: TextStyle(
        color: isDark ? Colors.white : Colors.black87,
      ),
      items: items,
      onChanged: onChanged,
    );
  }
}
