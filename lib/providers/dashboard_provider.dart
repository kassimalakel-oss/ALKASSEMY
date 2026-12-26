// lib/providers/dashboard_provider.dart
import 'package:material_ui/material_ui.dart';
import '../services/accounting_service.dart';

import 'package:easy_localization/easy_localization.dart';
class DashboardProvider extends ChangeNotifier {
  final AccountingService _accountingService = AccountingService();

  bool _isLoading = false;
  Map<String, double> _weeklySales = {};
  Map<String, double> _weeklyExpenses = {};
  String? _error;

  bool get isLoading => _isLoading;
  Map<String, double> get weeklySales => _weeklySales;
  Map<String, double> get weeklyExpenses => _weeklyExpenses;
  String? get error => _error;

  Future<void> loadData(String companyId) async {
    if (companyId.isEmpty) return;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      // جلب المبيعات الأسبوعية
      _weeklySales = await _getWeeklySales(companyId);

      // جلب المصروفات الأسبوعية
      _weeklyExpenses = await _getWeeklyExpenses(companyId);

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<Map<String, double>> _getWeeklySales(String companyId) async {
    final days = [
      'saturday'.tr(),
      'sunday'.tr(),
      'monday'.tr(),
      'tuesday'.tr(),
      'wednesday'.tr(),
      'thursday'.tr(),
      'friday'.tr()
    ];
    Map<String, double> result = {};
    for (var day in days) {
      result[day] = 0;
    }

    try {
      final entries = await _accountingService.getJournalEntries(companyId);
      final salesAccount = await _accountingService.getSalesAccount(companyId);

      if (salesAccount == null) return result;

      final now = DateTime.now();
      final startOfWeek = now.subtract(Duration(days: now.weekday));

      for (var entry in entries) {
        if (entry.date.isAfter(startOfWeek) && entry.isPosted) {
          final details = await _accountingService.getJournalDetails(entry.id!);
          for (var detail in details) {
            if (detail.accountId == salesAccount.id && detail.credit > 0) {
              final dayName = _getDayName(entry.date.weekday);
              result[dayName] = (result[dayName] ?? 0) + detail.credit;
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Error in _getWeeklySales: $e');
    }
    return result;
  }

  Future<Map<String, double>> _getWeeklyExpenses(String companyId) async {
    final days = [
      'saturday'.tr(),
      'sunday'.tr(),
      'monday'.tr(),
      'tuesday'.tr(),
      'wednesday'.tr(),
      'thursday'.tr(),
      'friday'.tr()
    ];
    Map<String, double> result = {};
    for (var day in days) {
      result[day] = 0;
    }

    try {
      final entries = await _accountingService.getJournalEntries(companyId);
      final accounts = await _accountingService.getAccounts(companyId);
      final expenseIds =
          accounts.where((a) => a.type == 'expense').map((a) => a.id).toList();

      final now = DateTime.now();
      final startOfWeek = now.subtract(Duration(days: now.weekday));

      for (var entry in entries) {
        if (entry.date.isAfter(startOfWeek) && entry.isPosted) {
          final details = await _accountingService.getJournalDetails(entry.id!);
          for (var detail in details) {
            if (expenseIds.contains(detail.accountId) && detail.debit > 0) {
              final dayName = _getDayName(entry.date.weekday);
              result[dayName] = (result[dayName] ?? 0) + detail.debit;
            }
          }
        }
      }
    } catch (e) {
      debugPrint('Error in _getWeeklyExpenses: $e');
    }
    return result;
  }

  String _getDayName(int weekday) {
    final days = {
      1: 'monday'.tr(),
      2: 'tuesday'.tr(),
      3: 'wednesday'.tr(),
      4: 'thursday'.tr(),
      5: 'friday'.tr(),
      6: 'saturday'.tr(),
      7: 'sunday'.tr(),
    };
    return days[weekday] ?? 'saturday'.tr();
  }

  Future<void> refresh(String companyId) async {
    await loadData(companyId);
  }
}
