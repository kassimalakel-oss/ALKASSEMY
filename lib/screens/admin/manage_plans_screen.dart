// lib/screens/admin/manage_plans_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import '../../models/subscription_plan_model.dart';
import '../../utils/theme_helper.dart';

import 'package:easy_localization/easy_localization.dart';
class ManagePlansScreen extends StatefulWidget {
  const ManagePlansScreen({super.key});

  @override
  State<ManagePlansScreen> createState() => _ManagePlansScreenState();
}

class _ManagePlansScreenState extends State<ManagePlansScreen> {
  final SupabaseClient _supabase = SupabaseConfig.client;
  List<SubscriptionPlanModel> _plans = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPlans();
  }

  Future<void> _loadPlans() async {
    setState(() => _isLoading = true);
    try {
      final response = await _supabase
          .from('subscription_plans')
          .select()
          .order('sort_order');

      if (mounted) {
        setState(() {
          _plans =
              response.map((j) => SubscriptionPlanModel.fromJson(j)).toList();
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading plans: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _togglePlan(String planId, bool isActive) async {
    try {
      await _supabase.from('subscription_plans').update({
        'is_active': isActive,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', planId);
      _loadPlans();
    } catch (e) {
      debugPrint('Error toggling plan: $e');
    }
  }

  void _showAddEditDialog({SubscriptionPlanModel? plan}) {
    final nameController = TextEditingController(text: plan?.name ?? '');
    final nameArController = TextEditingController(text: plan?.nameAr ?? '');
    final priceController =
        TextEditingController(text: plan?.price.toString() ?? '0');
    final maxUsersController =
        TextEditingController(text: '${plan?.maxUsers ?? 1}');
    final maxProductsController =
        TextEditingController(text: '${plan?.maxProducts ?? 100}');
    final maxInvoicesController =
        TextEditingController(text: '${plan?.maxInvoices ?? 500}');
    String type = plan?.type ?? 'monthly';
    final formKey = GlobalKey<FormState>(); // ✅ للتحقق من صحة النموذج
    bool isSaving = false;
    final scaffoldMessenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        // ✅ StatefulBuilder لتحديث حالة الحوار
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(plan == null ? 'add_new_plan'.tr() : 'tr_local_4eb105'.tr()),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(
                    controller: nameController,
                    decoration:
                        InputDecoration(labelText: 'name_en'.tr()),
                    validator: (v) => v == null || v.isEmpty ? 'required_field'.tr() : null,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: nameArController,
                    decoration:
                        InputDecoration(labelText: 'name_ar'.tr()),
                    validator: (v) => v == null || v.isEmpty ? 'required_field'.tr() : null,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: priceController,
                    decoration: InputDecoration(labelText: '_pdf_dynamic_label_0090'.tr()),
                    keyboardType: TextInputType.number,
                    validator: (v) => v == null || v.isEmpty ? 'required_field'.tr() : null,
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    items: [
                      DropdownMenuItem(value: 'monthly', child: Text('monthly'.tr())),
                      DropdownMenuItem(value: 'yearly', child: Text('yearly'.tr())),
                      DropdownMenuItem(
                          value: 'lifetime', child: Text('lifetime'.tr())),
                    ],
                    onChanged: (v) => setDialogState(() => type = v!),
                    decoration: InputDecoration(labelText: '_pdf_dynamic_label_0152'.tr()),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: maxUsersController,
                    decoration:
                        InputDecoration(labelText: 'users_count'.tr()),
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: maxProductsController,
                    decoration:
                        InputDecoration(labelText: '_pdf_fragment_0147'.tr()),
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: maxInvoicesController,
                    decoration:
                        InputDecoration(labelText: '_pdf_dynamic_label_0271'.tr()),
                    keyboardType: TextInputType.number,
                  ),
                ]),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(ctx),
                child: Text('unlink'.tr()),
              ),
              ElevatedButton(
                onPressed: isSaving
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;

                        setDialogState(() => isSaving = true);

                        try {
                          final data = <String, dynamic>{
                            'name': nameController.text.trim(),
                            'name_ar': nameArController.text.trim(),
                            'type': type,
                            'price': double.tryParse(priceController.text) ?? 0,
                            'max_users':
                                int.tryParse(maxUsersController.text) ?? 1,
                            'max_products':
                                int.tryParse(maxProductsController.text) ?? 100,
                            'max_invoices':
                                int.tryParse(maxInvoicesController.text) ?? 500,
                            'updated_at': DateTime.now().toIso8601String(),
                          };

                          if (plan == null) {
                            // ✅ إضافة خطة جديدة
                            data['code'] = nameController.text
                                .trim()
                                .toLowerCase()
                                .replaceAll(' ', '_');
                            data['sort_order'] = _plans.length + 1;
                            data['created_at'] =
                                DateTime.now().toIso8601String();

                            final result = await _supabase
                                .from('subscription_plans')
                                .insert(data)
                                .select();

                            debugPrint('✅ تم إضافة الخطة: $result');
                          } else {
                            // ✅ تحديث خطة موجودة
                            await _supabase
                                .from('subscription_plans')
                                .update(data)
                                .eq('id', plan.id!);

                            debugPrint('✅ تم تحديث الخطة: ${plan.id}');
                          }

                          if (ctx.mounted) Navigator.pop(ctx);
                          _loadPlans();

                          if (scaffoldMessenger.mounted) {
                            scaffoldMessenger.showSnackBar(
                              SnackBar(
                                content: Text(plan == null
                                    ? 'tr_local_0b530b'.tr()
                                    : 'tr_local_7c29e6'.tr()),
                                backgroundColor: Colors.green,
                              ),
                            );
                          }
                        } catch (e) {
                          debugPrint('❌ Error saving plan: $e');
                          setDialogState(() => isSaving = false);

                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(
                                content: Text('lbl_خطأ'.tr(args: [e.toString()])),
                                backgroundColor: Colors.red,
                              ),
                            );
                          }
                        }
                      },
                child: isSaving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Text('save'.tr()),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = ThemeHelper.primaryColor;

    return Scaffold(
      appBar: AppBar(
        title: Text('manage_pricing_plans'.tr()),
        centerTitle: true,
        backgroundColor: primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.add, color: Colors.white),
            onPressed: () => _showAddEditDialog(),
            tooltip: 'tr_local_25d23f'.tr(),
          ),
        ],
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: primaryColor))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _plans.length,
              itemBuilder: (_, i) {
                final plan = _plans[i];
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  color: isDark ? ThemeHelper.darkCard : Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    leading: _getPlanIcon(plan.code),
                    title: Text(plan.displayName,
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                        '\$${plan.price} - ${plan.typeName} | ${'users_limit_label'.tr(args: [plan.maxUsers.toString()])}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Switch(
                        value: plan.isActive,
                        onChanged: (v) => _togglePlan(plan.id!, v),
                        activeThumbColor: Colors.green,
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit, color: Colors.blue),
                        onPressed: () => _showAddEditDialog(plan: plan),
                      ),
                    ]),
                  ),
                );
              },
            ),
    );
  }

  Widget _getPlanIcon(String code) {
    IconData icon;
    Color color;
    switch (code.toLowerCase()) {
      case 'bronze':
      case 'bronze_yearly':
        icon = Icons.workspace_premium;
        color = const Color(0xFFCD7F32);
        break;
      case 'silver':
      case 'silver_yearly':
        icon = Icons.workspace_premium;
        color = const Color(0xFFC0C0C0);
        break;
      case 'gold':
      case 'gold_yearly':
        icon = Icons.workspace_premium;
        color = const Color(0xFFFFD700);
        break;
      case 'diamond':
      case 'diamond_yearly':
        icon = Icons.diamond;
        color = const Color(0xFFB9F2FF);
        break;
      default:
        icon = Icons.auto_awesome;
        color = Colors.grey;
    }
    return Icon(icon, color: color, size: 32);
  }
}
