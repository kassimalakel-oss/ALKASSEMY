// lib/services/email_service.dart
import 'package:flutter/foundation.dart';
import '../models/sales_invoice_model.dart';
import '../models/customer_model.dart';

import 'package:easy_localization/easy_localization.dart';
class EmailService {
  static final EmailService _instance = EmailService._internal();
  static EmailService get instance => _instance;

  EmailService._internal();

  Future<void> init() async {
    debugPrint('📧 Email Service initialized');
  }

  /// ✅ إرسال فاتورة عبر البريد الإلكتروني
  Future<bool> sendInvoiceByEmail({
    required SalesInvoiceModel invoice,
    required CustomerModel customer,
    required String pdfPath,
  }) async {
    try {
      // في التطبيق الحقيقي، استخدام SMTP أو API خدمة بريدية
      debugPrint('📧 Sending invoice ${invoice.invoiceNumber} to ${customer.email}');
      await Future.delayed(const Duration(seconds: 1));

      return true;
    } catch (e) {
      debugPrint('❌ Failed to send email: $e');
      return false;
    }
  }

  /// ✅ إرسال بريد جماعي
  Future<bool> sendBulkEmail({
    required List<String> recipients,
    required String subject,
    required String body,
    String? attachmentPath,
  }) async {
    try {
      debugPrint('📧 Sending bulk email to ${recipients.length} recipients');
      debugPrint('📧 Subject: $subject');
      if (attachmentPath != null) {
        debugPrint('📧 Attachment: $attachmentPath');
      }
      await Future.delayed(const Duration(seconds: 2));
      return true;
    } catch (e) {
      debugPrint('❌ Failed to send bulk email: $e');
      return false;
    }
  }

  /// ✅ إرسال بريد إشعار
  Future<bool> sendNotificationEmail({
    required String recipient,
    required String subject,
    required String body,
  }) async {
    try {
      debugPrint('📧 Sending notification email to $recipient');
      debugPrint('📧 Subject: $subject');
      debugPrint('📧 Body: $body');
      await Future.delayed(const Duration(milliseconds: 500));
      return true;
    } catch (e) {
      debugPrint('❌ Failed to send notification email: $e');
      return false;
    }
  }

  /// ✅ إرسال بريد ترحيب
  Future<bool> sendWelcomeEmail({
    required String recipient,
    required String customerName,
    required String companyName,
  }) async {
    try {
      final subject = 'مرحباً بك في $companyName';
      final body = '''
عزيزي/عزيزتي $customerName،

مرحباً بك في $companyName! نحن سعداء بانضمامك إلينا.

يمكنك الآن الاستفادة من جميع خدماتنا ومتابعة فواتيرك ومدفوعاتك من خلال حسابك.

مع أطيب التحيات،
فريق $companyName
''';

      return await sendNotificationEmail(
        recipient: recipient,
        subject: subject,
        body: body,
      );
    } catch (e) {
      debugPrint('❌ Failed to send welcome email: $e');
      return false;
    }
  }

  /// ✅ إرسال بريد تذكير بالدفع
  Future<bool> sendPaymentReminder({
    required String recipient,
    required String customerName,
    required String invoiceNumber,
    required double amount,
    required DateTime dueDate,
  }) async {
    try {
      final subject = 'تذكير بالدفع - فاتورة رقم $invoiceNumber';
      final body = '''
عزيزي/عزيزتي $customerName،

نود تذكيرك بأن هناك فاتورة مستحقة الدفع:
- رقم الفاتورة: $invoiceNumber
- المبلغ: ${amount.toStringAsFixed(2)} ر.س
- تاريخ الاستحقاق: ${dueDate.year}-${dueDate.month}-${dueDate.day}

يرجى تسديد المبلغ في أقرب وقت ممكن.

شكراً لتعاملكم معنا.

مع أطيب التحيات،
فريق الحسابات
''';

      return await sendNotificationEmail(
        recipient: recipient,
        subject: subject,
        body: body,
      );
    } catch (e) {
      debugPrint('❌ Failed to send payment reminder: $e');
      return false;
    }
  }

  /// ✅ إرسال بريد تأكيد الدفع
  Future<bool> sendPaymentConfirmation({
    required String recipient,
    required String customerName,
    required String invoiceNumber,
    required double amount,
    required String paymentMethod,
  }) async {
    try {
      final subject = 'تأكيد استلام الدفع - فاتورة رقم $invoiceNumber';
      final body = '''
عزيزي/عزيزتي $customerName،

نؤكد استلامنا للدفع الخاص بالفاتورة:
- رقم الفاتورة: $invoiceNumber
- المبلغ المدفوع: ${amount.toStringAsFixed(2)} ر.س
- طريقة الدفع: $paymentMethod

نشكرك على تعاملك معنا.

مع أطيب التحيات،
فريق الحسابات
''';

      return await sendNotificationEmail(
        recipient: recipient,
        subject: subject,
        body: body,
      );
    } catch (e) {
      debugPrint('❌ Failed to send payment confirmation: $e');
      return false;
    }
  }

  /// ✅ إرسال بريد إعادة تعيين كلمة المرور
  Future<bool> sendPasswordResetEmail({
    required String recipient,
    required String resetLink,
  }) async {
    try {
      final subject = 'tr_local_104c96'.tr();
      final body = '''
عزيزي المستخدم،

لقد تلقينا طلباً لإعادة تعيين كلمة المرور الخاصة بحسابك.

الرجاء النقر على الرابط التالي لإعادة تعيين كلمة المرور:
$resetLink

إذا لم تكن قد طلبت إعادة تعيين كلمة المرور، يرجى تجاهل هذا البريد.

مع أطيب التحيات،
فريق الدعم الفني
''';

      return await sendNotificationEmail(
        recipient: recipient,
        subject: subject,
        body: body,
      );
    } catch (e) {
      debugPrint('❌ Failed to send password reset email: $e');
      return false;
    }
  }

  /// ✅ التحقق من صحة البريد الإلكتروني
  bool isValidEmail(String email) {
    final emailRegex = RegExp(
      r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
    );
    return emailRegex.hasMatch(email);
  }

  /// ✅ تنسيق البريد الإلكتروني للعرض
  String maskEmail(String email) {
    final parts = email.split('@');
    if (parts.length != 2) return email;

    final name = parts[0];
    final domain = parts[1];

    if (name.length <= 2) {
      return '${name[0]}***@$domain';
    }

    final visiblePart = name.substring(0, 2);
    return '$visiblePart***@$domain';
  }

  /// ✅ اختبار إعدادات البريد
  Future<bool> testEmailSettings(Map<String, dynamic> settings) async {
    try {
      debugPrint('📧 Testing email settings...');
      debugPrint('📧 SMTP Host: ${settings['smtpHost']}');
      debugPrint('📧 SMTP Port: ${settings['smtpPort']}');
      debugPrint('📧 Username: ${settings['username']}');
      debugPrint('📧 Use SSL: ${settings['useSsl']}');

      await Future.delayed(const Duration(seconds: 1));

      // محاكاة إرسال بريد تجريبي
      final testEmail = settings['testEmail'] as String?;
      if (testEmail != null && isValidEmail(testEmail)) {
        await sendNotificationEmail(
          recipient: testEmail,
          subject: 'tr_local_b265cd'.tr(),
          body: 'tr_local_b3f36c'.tr(),
        );
      }

      return true;
    } catch (e) {
      debugPrint('❌ Email test failed: $e');
      return false;
    }
  }

  /// ✅ حفظ إعدادات البريد
  Future<bool> saveEmailSettings(Map<String, dynamic> settings) async {
    try {
      debugPrint('📧 Saving email settings...');
      // في التطبيق الحقيقي، حفظ الإعدادات في قاعدة البيانات أو SharedPreferences
      await Future.delayed(const Duration(milliseconds: 500));
      return true;
    } catch (e) {
      debugPrint('❌ Failed to save email settings: $e');
      return false;
    }
  }

  /// ✅ جلب إعدادات البريد
  Future<Map<String, dynamic>> getEmailSettings() async {
    try {
      debugPrint('📧 Fetching email settings...');
      // في التطبيق الحقيقي، جلب الإعدادات من قاعدة البيانات أو SharedPreferences
      await Future.delayed(const Duration(milliseconds: 300));

      return {
        'smtpHost': 'smtp.gmail.com',
        'smtpPort': 587,
        'username': '',
        'useSsl': true,
        'fromEmail': '',
        'fromName': '',
      };
    } catch (e) {
      debugPrint('❌ Failed to fetch email settings: $e');
      return {};
    }
  }
}
