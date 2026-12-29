// lib/models/audit_log_model.dart
import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class AuditLogModel {
  final String? id;
  final String? companyId;
  final String tableName;
  final String recordId;
  final String action;
  final Map<String, dynamic>? oldData;
  final Map<String, dynamic>? newData;
  final String? changedBy;
  final String? actorName;
  final DateTime changedAt;
  final String? ipAddress;
  final String? userAgent;
  final String? deviceId;
  final String? operationId;

  AuditLogModel({
    this.id,
    this.companyId,
    required this.tableName,
    required this.recordId,
    required this.action,
    this.oldData,
    this.newData,
    this.changedBy,
    this.actorName,
    required this.changedAt,
    this.ipAddress,
    this.userAgent,
    this.deviceId,
    this.operationId,
  });

  factory AuditLogModel.fromJson(Map<String, dynamic> json) {
    return AuditLogModel(
      id: json['id'],
      companyId: json['company_id'],
      tableName: json['table_name'] ?? '',
      recordId: json['record_id'] ?? '',
      action: json['action'] ?? '',
      oldData: json['old_data'] != null
          ? Map<String, dynamic>.from(json['old_data'])
          : null,
      newData: json['new_data'] != null
          ? Map<String, dynamic>.from(json['new_data'])
          : null,
      changedBy: json['changed_by'],
      actorName: json['actor_name'],
      changedAt: DateTime.tryParse(json['changed_at'] ?? '') ?? DateTime.now(),
      ipAddress: json['ip_address'],
      userAgent: json['user_agent'],
      deviceId: json['device_id'] ?? (json['data'] is Map ? json['data']['device_id'] : null),
      operationId: json['operation_id'] ?? (json['data'] is Map ? json['data']['operation_id'] : null),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'company_id': companyId,
      'table_name': tableName,
      'record_id': recordId,
      'action': action,
      'old_data': oldData,
      'new_data': newData,
      'changed_by': changedBy,
      'changed_at': changedAt.toIso8601String(),
      'ip_address': ipAddress,
      'user_agent': userAgent,
      'device_id': deviceId,
      'operation_id': operationId,
    };
  }

  // أنواع الإجراءات
  static const String actionInsert = 'INSERT';
  static const String actionUpdate = 'UPDATE';
  static const String actionDelete = 'DELETE';
  static const String actionPost = 'POST';
  static const String actionCancel = 'CANCEL';

  String get actionName {
    switch (action) {
      case actionInsert:
        return 'generate'.tr();
      case actionUpdate:
        return '_pdf_dynamic_label_0176'.tr();
      case actionDelete:
        return 'confirm_delete_stock'.tr();
      case actionPost:
        return 'tr_local_cbb4a1'.tr();
      case actionCancel:
        return 'unlink'.tr();
      default:
        return action;
    }
  }

  Color get actionColor {
    switch (action) {
      case actionInsert:
        return Colors.green;
      case actionUpdate:
        return Colors.orange;
      case actionDelete:
        return Colors.red;
      case actionPost:
        return Colors.blue;
      case actionCancel:
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  IconData get actionIcon {
    switch (action) {
      case actionInsert:
        return Icons.add_circle;
      case actionUpdate:
        return Icons.edit;
      case actionDelete:
        return Icons.delete;
      case actionPost:
        return Icons.send;
      case actionCancel:
        return Icons.cancel;
      default:
        return Icons.info;
    }
  }

  String get tableNameAr {
    final names = {
      'companies': 'companies'.tr(),
      'user_profiles': 'users'.tr(),
      'chart_of_accounts': 'accounts'.tr(),
      'journal_entries': 'journalEntries'.tr(),
      'journal_details': 'tr_local_5a4656'.tr(),
      'products': 'purchaseItems'.tr(),
      'customers': 'customers'.tr(),
      'suppliers': 'suppliers'.tr(),
      'sales_invoices': 'tr_local_04a8c4'.tr(),
      'purchases': 'purchases'.tr(),
      'payments': 'paymentNotifications'.tr(),
    };
    return names[tableName] ?? tableName;
  }

  /// Human-readable document number where the audited row contains one.
  String get documentLabel {
    final snapshots = [newData, oldData];
    const keys = [
      'document_number',
      'invoice_number',
      'purchase_number',
      'return_number',
      'voucher_number',
      'entry_number',
      'reference',
      'number',
    ];
    for (final snapshot in snapshots) {
      if (snapshot == null) continue;
      for (final key in keys) {
        final value = snapshot[key]?.toString().trim();
        if (value != null && value.isNotEmpty) return value;
      }
    }
    return recordId;
  }

  String get formattedChangedAt {
    return '${changedAt.year}-${changedAt.month.toString().padLeft(2, '0')}-${changedAt.day.toString().padLeft(2, '0')} ${changedAt.hour.toString().padLeft(2, '0')}:${changedAt.minute.toString().padLeft(2, '0')}';
  }
}
