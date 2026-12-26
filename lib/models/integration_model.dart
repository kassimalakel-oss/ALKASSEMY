import 'package:material_ui/material_ui.dart';

import 'package:easy_localization/easy_localization.dart';
class Integration {
  int? id;
  String name;
  String nameAr;
  String type; // bank, payment, shipping, tax, email, sms, whatsapp, cloud
  String provider; // zatca, stripe, paypal, aranex, smsa, google_drive, etc
  bool isEnabled;
  Map<String, dynamic> settings;
  DateTime? lastSyncAt;
  String? lastSyncStatus; // success, failed, in_progress
  String? lastSyncError;
  DateTime createdAt;
  DateTime? updatedAt;

  Integration({
    this.id,
    required this.name,
    required this.nameAr,
    required this.type,
    required this.provider,
    this.isEnabled = false,
    this.settings = const {},
    this.lastSyncAt,
    this.lastSyncStatus,
    this.lastSyncError,
    required this.createdAt,
    this.updatedAt,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'nameAr': nameAr,
      'type': type,
      'provider': provider,
      'isEnabled': isEnabled,
      'settings': settings,
      'lastSyncAt': lastSyncAt?.toIso8601String(),
      'lastSyncStatus': lastSyncStatus,
      'lastSyncError': lastSyncError,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
    };
  }

  String get typeAr {
    switch (type) {
      case 'bank':
        return 'tr_local_6c6c9f'.tr();
      case 'payment':
        return 'tr_local_77ead0'.tr();
      case 'shipping':
        return 'tr_local_2dde32'.tr();
      case 'tax':
        return 'taxes'.tr();
      case 'email':
        return 'supplierEmail'.tr();
      case 'sms':
        return 'tr_local_542d8d'.tr();
      case 'whatsapp':
        return 'tr_local_0d8c9b'.tr();
      case 'cloud':
        return 'tr_local_579e05'.tr();
      default:
        return type;
    }
  }

  String get providerAr {
    switch (provider) {
      case 'zatca':
        return 'tr_local_a370de'.tr();
      case 'stripe':
        return 'Stripe';
      case 'paypal':
        return 'PayPal';
      case 'tabby':
        return 'Tabby';
      case 'tamara':
        return 'Tamara';
      case 'aranex':
        return 'Aramex';
      case 'smsa':
        return 'SMSA';
      case 'zajil':
        return 'Zajil';
      case 'google_drive':
        return 'Google Drive';
      case 'dropbox':
        return 'Dropbox';
      case 'onedrive':
        return 'OneDrive';
      default:
        return provider;
    }
  }

  IconData get providerIcon {
    switch (provider) {
      case 'stripe':
        return Icons.credit_card;
      case 'paypal':
        return Icons.payments;
      case 'google_drive':
        return Icons.cloud_queue;
      case 'dropbox':
        return Icons.cloud_upload;
      default:
        return Icons.link;
    }
  }

  Color get providerColor {
    switch (provider) {
      case 'stripe':
        return const Color(0xFF635BFF);
      case 'paypal':
        return const Color(0xFF003087);
      case 'google_drive':
        return const Color(0xFF4285F4);
      case 'dropbox':
        return const Color(0xFF0061FF);
      default:
        return Colors.grey;
    }
  }
}

enum IntegrationType {
  bank('bank', 'tr_local_6c6c9f'),
  payment('payment', 'tr_local_77ead0'),
  shipping('shipping', 'tr_local_2dde32'),
  tax('tax', 'taxes'),
  email('email', 'supplierEmail'),
  sms('sms', 'tr_local_542d8d'),
  whatsapp('whatsapp', 'tr_local_0d8c9b'),
  cloud('cloud', 'tr_local_579e05');

  final String value;
  final String _rawArabicName;
  String get arabicName => _rawArabicName.tr();
  const IntegrationType(this.value, this._rawArabicName);
}

enum IntegrationProvider {
  // البنوك
  riyadBank('riyad_bank', 'tr_local_556b38'),
  alrajhi('alrajhi', 'tr_local_f4e42a'),

  // بوابات الدفع
  stripe('stripe', 'Stripe'),
  paypal('paypal', 'PayPal'),
  tabby('tabby', 'Tabby'),
  tamara('tamara', 'Tamara'),

  // الضرائب
  zatca('zatca', 'ZATCA'),

  // التخزين السحابي
  googleDrive('google_drive', 'Google Drive'),
  dropbox('dropbox', 'Dropbox'),
  onedrive('onedrive', 'OneDrive');

  final String value;
  final String _rawArabicName;
  String get arabicName => _rawArabicName.tr();
  const IntegrationProvider(this.value, this._rawArabicName);
}
