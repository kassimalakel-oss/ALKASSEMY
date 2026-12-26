// lib/screens/admin/manage_companies_screen.dart

import 'package:material_ui/material_ui.dart';
import '../../config/supabase_config.dart';
import '../../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
class ManageCompaniesScreen extends StatefulWidget {
  const ManageCompaniesScreen({super.key});

  @override
  State<ManageCompaniesScreen> createState() => _ManageCompaniesScreenState();
}

class _ManageCompaniesScreenState extends State<ManageCompaniesScreen> {
  final _supabase = SupabaseConfig.client;

  List<Map<String, dynamic>> _companies = [];
  final Map<String, String> _ownerEmails = {};

  bool _isLoading = true;
  String _searchQuery = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCompanies();
  }

  Future<void> _loadCompanies() async {
    if (!mounted) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final response = await _supabase
          .from('companies')
          .select(
            'id, name, email, phone, address, currency_code, '
            'created_at, updated_at, owner_id, is_active',
          )
          .order('created_at', ascending: false);

      final companies = (response as List)
          .map<Map<String, dynamic>>(
            (item) => Map<String, dynamic>.from(item as Map),
          )
          .toList();

      for (final company in companies) {
        debugPrint(
          '✅ الشركة: id=${company['id']} - name=${company['name']}',
        );
      }

      _ownerEmails.clear();
      await _loadOwnerEmails(companies);

      if (!mounted) return;

      setState(() {
        _companies = companies;
        _isLoading = false;
      });
    } catch (e, stackTrace) {
      debugPrint('❌ خطأ أثناء تحميل الشركات: $e');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      setState(() {
        _error = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _loadOwnerEmails(
    List<Map<String, dynamic>> companies,
  ) async {
    final ownerIds = companies
        .map((company) => company['owner_id']?.toString())
        .where((id) => id != null && id.isNotEmpty)
        .cast<String>()
        .toSet();

    for (final ownerId in ownerIds) {
      try {
        final profile = await _supabase
            .from('user_profiles')
            .select('email')
            .eq('id', ownerId)
            .maybeSingle();

        final email = profile?['email']?.toString().trim();

        _ownerEmails[ownerId] = email == null || email.isEmpty ? '---' : email;
      } catch (e) {
        debugPrint('⚠️ تعذر جلب بريد المالك $ownerId: $e');
        _ownerEmails[ownerId] = '---';
      }
    }
  }

  Future<void> _toggleCompanyStatus(
    String companyId,
    bool isActive,
  ) async {
    try {
      await _supabase.from('companies').update({
        'is_active': isActive,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', companyId);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isActive ? 'company_activated'.tr() : 'tr_local_f316cb'.tr(),
          ),
          backgroundColor: isActive ? Colors.green : Colors.orange,
        ),
      );

      await _loadCompanies();
    } catch (e) {
      debugPrint('❌ خطأ في تغيير حالة الشركة: $e');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('company_update_error'.tr(args: [e.toString()])),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  String _companyName(Map<String, dynamic> company) {
    final name = company['name']?.toString().trim();

    if (name == null || name.isEmpty) {
      return 'tr_local_3fb0a2'.tr();
    }

    return name;
  }

  String _companyEmail(Map<String, dynamic> company) {
    final email = company['email']?.toString().trim();

    if (email == null || email.isEmpty) {
      return '---';
    }

    return email;
  }

  String _companyValue(
    Map<String, dynamic> company,
    String key, {
    String defaultValue = '---',
  }) {
    final value = company[key]?.toString().trim();

    if (value == null || value.isEmpty || value == 'null') {
      return defaultValue;
    }

    return value;
  }

  String _ownerEmail(Map<String, dynamic> company) {
    final ownerId = company['owner_id']?.toString();

    if (ownerId == null || ownerId.isEmpty) {
      return '---';
    }

    return _ownerEmails[ownerId] ?? '---';
  }

  String _formatDate(dynamic dateValue) {
    if (dateValue == null) return '---';

    final date = dateValue is DateTime
        ? dateValue
        : DateTime.tryParse(dateValue.toString());

    if (date == null) return '---';

    return '${date.year}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    final query = _searchQuery.trim().toLowerCase();

    final filteredCompanies = _companies.where((company) {
      if (query.isEmpty) return true;

      final name = _companyName(company).toLowerCase();
      final email = _companyEmail(company).toLowerCase();
      final ownerEmail = _ownerEmail(company).toLowerCase();

      return name.contains(query) ||
          email.contains(query) ||
          ownerEmail.contains(query);
    }).toList();

    final activeCount = _companies.where((company) {
      return company['is_active'] == true;
    }).length;

    return Scaffold(
      appBar: AppBar(
        title: Text('manage_companies_count'.tr(args: [_companies.length.toString()])),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _isLoading ? null : _loadCompanies,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              textAlign: TextAlign.right,
              onChanged: (value) {
                setState(() {
                  _searchQuery = value;
                });
              },
              decoration: InputDecoration(
                hintText: 'search_company_or_email'.tr(),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          setState(() {
                            _searchQuery = '';
                          });
                        },
                      )
                    : null,
                filled: true,
                fillColor: isDark ? const Color(0xFF2C2C2C) : Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                _statChip(
                  'all_companies_count'.tr(args: [_companies.length.toString()]),
                  Colors.blue,
                  isDark,
                ),
                const SizedBox(width: 8),
                _statChip(
                  'active_companies_count'.tr(args: [activeCount.toString()]),
                  Colors.green,
                  isDark,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _buildContent(
              context,
              filteredCompanies,
              isDark,
              primaryColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent(
    BuildContext context,
    List<Map<String, dynamic>> companies,
    bool isDark,
    Color primaryColor,
  ) {
    if (_isLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: primaryColor),
            const SizedBox(height: 16),
            Text(
              'tr_local_c8d24a'.tr(),
              style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey[700],
              ),
            ),
          ],
        ),
      );
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline,
                size: 52,
                color: Colors.red,
              ),
              const SizedBox(height: 12),
              Text(
                'tr_local_a0738a'.tr(),
                style: const TextStyle(
                  color: Colors.red,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadCompanies,
                child: Text('retry'.tr()),
              ),
            ],
          ),
        ),
      );
    }

    if (companies.isEmpty) {
      return Center(
        child: Text(
          _searchQuery.isNotEmpty ? 'no_search_results'.tr() : 'tr_local_54e120'.tr(),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadCompanies,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: companies.length,
        itemBuilder: (context, index) {
          return _buildCompanyCard(
            context,
            companies[index],
            isDark,
          );
        },
      ),
    );
  }

  Widget _buildCompanyCard(
    BuildContext context,
    Map<String, dynamic> company,
    bool isDark,
  ) {
    final companyId = company['id']?.toString();

    if (companyId == null || companyId.isEmpty) {
      return const SizedBox.shrink();
    }

    final companyName = _companyName(company);
    final isActive = company['is_active'] == true;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: isDark ? ThemeHelper.darkCard : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: isActive ? Colors.green : Colors.red,
          child: Text(
            companyName.substring(0, 1).toUpperCase(),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(
          companyName,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _companyEmail(company),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  isActive ? Icons.check_circle : Icons.cancel,
                  size: 14,
                  color: isActive ? Colors.green : Colors.red,
                ),
                const SizedBox(width: 4),
                Text(
                  isActive ? 'enabled'.tr() : 'tr_local_0bad9c'.tr(),
                  style: TextStyle(
                    fontSize: 11,
                    color: isActive ? Colors.green : Colors.red,
                  ),
                ),
              ],
            ),
          ],
        ),
        trailing: Switch(
          value: isActive,
          activeThumbColor: Colors.green,
          onChanged: (value) {
            _toggleCompanyStatus(companyId, value);
          },
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _detailRow(
                  'tr_local_f95928'.tr(),
                  _companyEmail(company),
                ),
                _detailRow(
                  'tr_local_da4a53'.tr(),
                  _ownerEmail(company),
                ),
                _detailRow(
                  'tr_local_869bbe'.tr(),
                  _companyValue(company, 'phone'),
                ),
                _detailRow(
                  'tr_local_57bf65'.tr(),
                  _companyValue(company, 'address'),
                ),
                _detailRow(
                  'tr_local_7b26ad'.tr(),
                  _companyValue(
                    company,
                    'currency_code',
                    defaultValue: 'SAR',
                  ),
                ),
                _detailRow(
                  'tr_local_124354'.tr(),
                  _formatDate(company['created_at']),
                ),
                _detailRow(
                  'tr_local_7602a1'.tr(),
                  _formatDate(company['updated_at']),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      _toggleCompanyStatus(companyId, !isActive);
                    },
                    icon: Icon(
                      isActive ? Icons.block : Icons.check_circle,
                      size: 18,
                    ),
                    label: Text(
                      isActive ? 'deactivate_company'.tr() : 'tr_local_02cbae'.tr(),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isActive ? Colors.red : Colors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statChip(
    String label,
    Color color,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(
          alpha: isDark ? 0.2 : 0.1,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _detailRow(
    String label,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
