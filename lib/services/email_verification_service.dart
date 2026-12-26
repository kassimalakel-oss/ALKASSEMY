// lib/services/email_verification_service.dart
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';

import 'package:easy_localization/easy_localization.dart';
class EmailVerificationService {
  final SupabaseClient _supabase = SupabaseConfig.client;

  // إنشاء كود OTP عشوائي من 6 أرقام
  String _generateOTP() {
    return (math.Random.secure().nextInt(900000) + 100000).toString();
  }

  // بدء عملية التحقق من البريد
  Future<Map<String, dynamic>> startVerification({
    required String userId,
    required String email,
    required String name,
  }) async {
    try {
      final otpCode = _generateOTP();
      // verification_codes is service-role managed; use its guarded RPC.
      final created = await _supabase.rpc(
        'resend_verification_code',
        params: {
          'p_user_id': userId,
          'p_email': email,
          'p_new_code': otpCode,
        },
      );
      if (created != true) {
        return {
          'success': false,
          'message': 'تعذر إنشاء رمز تحقق لهذا الحساب.',
        };
      }

      // إرسال الكود عبر Edge Function
      try {
        await _supabase.functions.invoke(
          'send-verification-email',
          body: {
            'email': email,
            'otp_code': otpCode,
            'name': name,
          },
        );

        return {
          'success': true,
          'message': 'tr_local_8ac188'.tr(),
        };
      } catch (e) {
        return {
          'success': false,
          'message': 'فشل إرسال رمز التحقق: $e',
        };
      }
    } catch (e) {
      debugPrint('Error starting verification: $e');
      return {
        'success': false,
        'message': 'حدث خطأ: $e',
      };
    }
  }

  // التحقق من الكود
  Future<Map<String, dynamic>> verifyCode({
    required String userId,
    required String code,
  }) async {
    try {
      final response = await _supabase.rpc(
        'verify_email_otp',
        params: {
          'p_user_id': userId,
          'p_otp_code': code,
        },
      );

      if (response == true) {
        return {
          'success': true,
          'message': 'tr_local_0ea0dc'.tr(),
        };
      } else {
        return {
          'success': false,
          'message': 'tr_local_f449aa'.tr(),
        };
      }
    } catch (e) {
      debugPrint('Error verifying code: $e');
      return {
        'success': false,
        'message': 'حدث خطأ أثناء التحقق: $e',
      };
    }
  }

  // إعادة إرسال الكود
  Future<Map<String, dynamic>> resendCode({
    required String userId,
    required String email,
    required String name,
  }) async {
    try {
      final newOtpCode = _generateOTP();

      // تحديث الكود في قاعدة البيانات
      final resent = await _supabase.rpc(
        'resend_verification_code',
        params: {
          'p_user_id': userId,
          'p_email': email,
          'p_new_code': newOtpCode,
        },
      );
      if (resent != true) {
        return {
          'success': false,
          'message': 'تعذر إصدار رمز تحقق جديد لهذا الحساب.',
        };
      }

      // إعادة إرسال البريد
      try {
        await _supabase.functions.invoke(
          'send-verification-email',
          body: {
            'email': email,
            'otp_code': newOtpCode,
            'name': name,
          },
        );

        return {
          'success': true,
          'message': 'tr_local_16ce41'.tr(),
        };
      } catch (e) {
        return {
          'success': false,
          'message': 'فشل إعادة إرسال رمز التحقق: $e',
        };
      }
    } catch (e) {
      debugPrint('Error resending code: $e');
      return {
        'success': false,
        'message': 'حدث خطأ: $e',
      };
    }
  }

  // التحقق مما إذا كان البريد مؤكداً
  Future<bool> isEmailVerified(String userId) async {
    try {
      final response = await _supabase
          .from('user_profiles')
          .select('is_verified')
          .eq('id', userId)
          .maybeSingle();

      return response?['is_verified'] == true;
    } catch (e) {
      debugPrint('Error checking email verified: $e');
      return false;
    }
  }

  // الحصول على حالة التحقق من البريد
  Future<Map<String, dynamic>> getVerificationStatus(String userId) async {
    try {
      final response = await _supabase.rpc(
        'get_email_verification_status',
        params: {'p_user_id': userId},
      );
      if (response is! Map || response['hasPendingVerification'] != true) {
        return {
          'hasPendingVerification': false,
          'message': 'tr_local_b8623d'.tr(),
        };
      }

      final expiresAt =
          DateTime.tryParse(response['expires_at']?.toString() ?? '');
      final isExpired = expiresAt != null && expiresAt.isBefore(DateTime.now());

      return {
        'hasPendingVerification': true,
        'isExpired': isExpired,
        'expiresAt': expiresAt,
        'attempts': 0,
        'message': isExpired
            ? 'tr_local_865389'.tr()
            : 'tr_local_8fe092'.tr(),
      };
    } catch (e) {
      return {
        'hasPendingVerification': false,
        'message': 'حدث خطأ: $e',
      };
    }
  }
}
