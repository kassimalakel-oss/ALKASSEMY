// lib/screens/auth/company_selection_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import '../../services/auth_service.dart';
import '../../models/company_model.dart';
// ✅ استخدام اسم مستعار لتجنب التعارض مع CompanyModel
import '../../services/company_service.dart' as company_svc;

import 'package:easy_localization/easy_localization.dart';
class CompanySelectionScreen extends StatefulWidget {
  const CompanySelectionScreen({super.key});

  @override
  State<CompanySelectionScreen> createState() => _CompanySelectionScreenState();
}

class _CompanySelectionScreenState extends State<CompanySelectionScreen> {
  List<CompanyModel> _companies = [];
  bool _isLoading = true;
  String? _error;
  String? _selectedCompanyId;

  // ✅ استخدام الاسم المستعار
  final company_svc.CompanyService _companyService =
      company_svc.CompanyService();

  @override
  void initState() {
    super.initState();
    _loadCompanies();
  }

  Future<void> _loadCompanies() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final authService = Provider.of<AuthService>(context, listen: false);
      final companies = await _companyService.getAllCompanies();

      final currentCompanyId = await authService.getCurrentCompanyId();

      setState(() {
        _companies = companies;
        if (currentCompanyId != null &&
            companies.any((c) => c.id == currentCompanyId)) {
          _selectedCompanyId = currentCompanyId;
        } else if (companies.isNotEmpty) {
          _selectedCompanyId = companies.first.id;
        }
      });
    } catch (e) {
      setState(() {
        _error = e.toString();
      });
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface),
        child: SafeArea(
          child: Column(
            children: [
              // Header
              Container(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                        borderRadius: BorderRadius.circular(25),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 10,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.account_balance,
                        size: 45,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 20),
                    const Text(
                      'ALQASEMYSOFT',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'choose_company_to_start'.tr(),
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 14),
                    ),
                  ],
                ),
              ),

              // Content
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(30),
                      topRight: Radius.circular(30),
                    ),
                  ),
                  child: _isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : _error != null
                          ? _buildErrorWidget()
                          : _companies.isEmpty
                              ? _buildEmptyWidget()
                              : _buildCompaniesList(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorWidget() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.error_outline, size: 64, color: Colors.red),
          const SizedBox(height: 16),
          Text(_error!, style: const TextStyle(color: Colors.red)),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _loadCompanies,
            child: Text('retry'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyWidget() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.business_outlined, size: 64, color: Colors.grey),
          const SizedBox(height: 16),
          Text(
            'no_companies'.tr(),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text('no_companies_registered'.tr()),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
            },
            child: Text('back'.tr()),
          ),
        ],
      ),
    );
  }

  Widget _buildCompaniesList() {
    return RadioGroup<String>(
      groupValue: _selectedCompanyId,
      onChanged: (value) => setState(() => _selectedCompanyId = value),
      child: ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _companies.length,
      itemBuilder: (context, index) {
        final company = _companies[index];
        final isSelected = _selectedCompanyId == company.id;

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: isSelected
                ? BorderSide(color: Theme.of(context).colorScheme.primary, width: 2)
                : BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
          ),
          child: RadioListTile<String>(
            value: company.id!,
            title: Text(
              company.name,
              style: TextStyle(
                fontSize: 16,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (company.taxNumber != null && company.taxNumber!.isNotEmpty)
                  Text(
                    'tax_number_label'.tr(args: [company.taxNumber!]),
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                if (company.email != null && company.email!.isNotEmpty)
                  Text(
                    'email_label'.tr(args: [company.email!]),
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
              ],
            ),
            activeColor: Theme.of(context).colorScheme.primary,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            secondary: isSelected
                ? const Icon(Icons.check_circle, color: Color(0xFF1A237E))
                : null,
          ),
        );
      },
      ),
    );
  }
}
