// lib/widgets/currency_selector.dart
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:easy_localization/easy_localization.dart';
import '../providers/settings_provider.dart';

class CurrencySelector extends StatelessWidget {
  const CurrencySelector({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return PopupMenuButton<String>(
      icon: const Icon(Icons.currency_exchange, color: Colors.white),
      tooltip: 'change_currency'.tr(),
      onSelected: (code) {
        settings.changeDisplayCurrency(code);
      },
      itemBuilder: (context) => [
        for (var currency in settings.getAvailableDisplayCurrencies())
          PopupMenuItem(
            value: currency.code,
            child: Row(
              children: [
                Text(currency.code),
                const SizedBox(width: 8),
                Text(
                  currency.symbol ?? '',
                  style: TextStyle(
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
                if (currency.code == settings.displayCurrencyCode) ...[
                  const Spacer(),
                  const Icon(Icons.check, color: Colors.green, size: 16),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
