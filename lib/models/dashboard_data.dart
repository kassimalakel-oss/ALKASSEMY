// lib/models/dashboard_data.dart
import 'package:material_ui/material_ui.dart';

class DashboardData {
  final double todaySales;
  final double todayPurchases;
  final double cashBalance;
  final Map<String, double> weeklySales;
  final Map<String, double> weeklyExpenses;
  final int todayInvoicesCount;
  final int totalCustomers;
  final int totalProducts;
  final double netProfit;

  DashboardData({
    this.todaySales = 0,
    this.todayPurchases = 0,
    this.cashBalance = 0,
    required this.weeklySales,
    required this.weeklyExpenses,
    this.todayInvoicesCount = 0,
    this.totalCustomers = 0,
    this.totalProducts = 0,
    this.netProfit = 0,
  });

  factory DashboardData.empty() {
    return DashboardData(
      weeklySales: {
        'السبت': 0,
        'الأحد': 0,
        'الإثنين': 0,
        'الثلاثاء': 0,
        'الأربعاء': 0,
        'الخميس': 0,
        'الجمعة': 0
      },
      weeklyExpenses: {
        'السبت': 0,
        'الأحد': 0,
        'الإثنين': 0,
        'الثلاثاء': 0,
        'الأربعاء': 0,
        'الخميس': 0,
        'الجمعة': 0
      },
    );
  }
}

class ActivityItem {
  final String title;
  final double amount;
  final String time;
  final String type;
  final IconData icon; // ✅ إضافة
  final Color color; // ✅ إضافة

  ActivityItem({
    required this.title,
    required this.amount,
    required this.time,
    required this.type,
    this.icon = Icons.receipt,
    this.color = Colors.blue,
  });
}
