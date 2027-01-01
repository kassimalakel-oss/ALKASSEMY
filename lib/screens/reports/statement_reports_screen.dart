// lib/screens/reports/statement_reports_screen.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../providers/settings_provider.dart';
import 'party_statement_screen.dart';
import 'employee_statement_screen.dart';

class StatementReportsScreen extends StatelessWidget {
  const StatementReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final colorScheme = Theme.of(context).colorScheme;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          title: Text('statements'.tr()),
          centerTitle: true,
          backgroundColor: colorScheme.surface,
          foregroundColor: colorScheme.onSurface,
          elevation: 0,
          // ✅ عرض العملة في AppBar
          actions: [
            if (settings.currencyCode.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(right: 4),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  border: Border.all(color: colorScheme.outlineVariant),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${settings.currencyCode} (${settings.currencySymbol})',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
          bottom: TabBar(
            tabs: [
              Tab(icon: const Icon(Icons.person), text: 'customers'.tr()),
              Tab(icon: const Icon(Icons.business), text: 'suppliers'.tr()),
              Tab(icon: const Icon(Icons.badge), text: 'employees'.tr()),
            ],
            indicatorColor: colorScheme.primary,
            labelColor: colorScheme.onSurface,
            unselectedLabelColor: colorScheme.onSurfaceVariant,
          ),
        ),
        body: const TabBarView(
          children: [
            PartyStatementScreen(initialType: StatementType.customer),
            PartyStatementScreen(initialType: StatementType.supplier),
            EmployeeStatementScreen(),
          ],
        ),
      ),
    );
  }
}
