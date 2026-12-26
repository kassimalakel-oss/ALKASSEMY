import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class Backup {
  int? id;
  String backupName;
  DateTime backupDate;
  double fileSize; // MB
  String filePath;
  String? cloudProvider; // google_drive, dropbox, onedrive, local
  String? cloudFileId;
  String backupType; // full, incremental
  String status; // success, failed, in_progress
  String? errorMessage;
  int createdBy;
  DateTime createdAt;

  Backup({
    this.id,
    required this.backupName,
    required this.backupDate,
    required this.fileSize,
    required this.filePath,
    this.cloudProvider,
    this.cloudFileId,
    required this.backupType,
    required this.status,
    this.errorMessage,
    required this.createdBy,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'backupName': backupName,
      'backupDate': backupDate.toIso8601String(),
      'fileSize': fileSize,
      'filePath': filePath,
      'cloudProvider': cloudProvider,
      'cloudFileId': cloudFileId,
      'backupType': backupType,
      'status': status,
      'errorMessage': errorMessage,
      'createdBy': createdBy,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  String get statusAr {
    switch (status) {
      case 'success':
        return 'tr_local_655b17'.tr();
      case 'failed':
        return 'failed'.tr();
      case 'in_progress':
        return 'tr_local_59fdab'.tr();
      default:
        return status;
    }
  }

  Color get statusColor {
    switch (status) {
      case 'success':
        return Colors.green;
      case 'failed':
        return Colors.red;
      case 'in_progress':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  IconData get statusIcon {
    switch (status) {
      case 'success':
        return Icons.check_circle;
      case 'failed':
        return Icons.error;
      case 'in_progress':
        return Icons.hourglass_empty;
      default:
        return Icons.info;
    }
  }

  String get formattedSize {
    if (fileSize < 1) {
      return '${(fileSize * 1024).toStringAsFixed(2)} KB';
    }
    return '${fileSize.toStringAsFixed(2)} MB';
  }
}

enum BackupType {
  full('full', 'tr_local_3895ec'),
  incremental('incremental', 'tr_local_df7dae');

  final String value;
  final String _rawArabicName;
  String get arabicName => _rawArabicName.tr();
  const BackupType(this.value, this._rawArabicName);
}

enum CloudProvider {
  googleDrive('google_drive', 'Google Drive', Icons.cloud_queue),
  dropbox('dropbox', 'Dropbox', Icons.cloud_upload),
  onedrive('onedrive', 'OneDrive', Icons.cloud),
  local('local', 'tr_local_45d0c2', Icons.storage);

  final String value;
  final String _rawArabicName;
  String get arabicName => _rawArabicName.tr();
  final IconData icon;
  const CloudProvider(this.value, this._rawArabicName, this.icon);
}

enum BackupSchedule {
  manual('manual', 'tr_local_dbf301'),
  daily('daily', 'tr_local_f35978'),
  weekly('weekly', 'tr_local_614d84'),
  monthly('monthly', 'monthly');

  final String value;
  final String _rawArabicName;
  String get arabicName => _rawArabicName.tr();
  const BackupSchedule(this.value, this._rawArabicName);
}
