// lib/services/security_service.dart
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:easy_localization/easy_localization.dart';
class SecurityService {
  static final SecurityService _instance = SecurityService._internal();
  factory SecurityService() => _instance;
  SecurityService._internal();

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage();

  Future<void> storeToken(String key, String value) async {
    await _secureStorage.write(key: key, value: value);
  }

  Future<String?> getToken(String key) async {
    return await _secureStorage.read(key: key);
  }

  Future<void> deleteToken(String key) async {
    await _secureStorage.delete(key: key);
  }

  Future<void> clearAllSecureData() async {
    await _secureStorage.deleteAll();
  }

  Future<void> storeUserSession({
    required String userId,
    required String email,
    required String companyId,
    required String role,
    required String token,
  }) async {
    await _secureStorage.write(key: 'user_id', value: userId);
    await _secureStorage.write(key: 'user_email', value: email);
    await _secureStorage.write(key: 'company_id', value: companyId);
    await _secureStorage.write(key: 'user_role', value: role);
    await _secureStorage.write(key: 'auth_token', value: token);
    await _secureStorage.write(
        key: 'login_timestamp',
        value: DateTime.now().millisecondsSinceEpoch.toString());
  }

  Future<Map<String, String?>> getUserSession() async {
    return {
      'user_id': await _secureStorage.read(key: 'user_id'),
      'user_email': await _secureStorage.read(key: 'user_email'),
      'company_id': await _secureStorage.read(key: 'company_id'),
      'user_role': await _secureStorage.read(key: 'user_role'),
      'auth_token': await _secureStorage.read(key: 'auth_token'),
      'login_timestamp': await _secureStorage.read(key: 'login_timestamp'),
    };
  }

  Future<bool> isSessionValid() async {
    final loginTimestamp = await _secureStorage.read(key: 'login_timestamp');
    if (loginTimestamp == null) return false;

    final loginTime = int.parse(loginTimestamp);
    final currentTime = DateTime.now().millisecondsSinceEpoch;
    final sessionDuration = currentTime - loginTime;

    const maxSessionDuration = 8 * 60 * 60 * 1000;

    return sessionDuration < maxSessionDuration;
  }

  Future<void> secureLogout() async {
    await clearAllSecureData();
  }

  String sanitizeInput(String input) {
    return input
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#x27;')
        .replaceAll('/', '&#x2F;');
  }

  PasswordStrength checkPasswordStrength(String password) {
    int score = 0;

    if (password.length >= 8) score++;
    if (password.length >= 12) score++;
    if (password.contains(RegExp(r'[A-Z]'))) score++;
    if (password.contains(RegExp(r'[a-z]'))) score++;
    if (password.contains(RegExp(r'[0-9]'))) score++;
    if (password.contains(RegExp(r'[!@#\$%^&*(),.?":{}|<>]'))) score++;

    if (score <= 2) return PasswordStrength.weak;
    if (score <= 4) return PasswordStrength.medium;
    return PasswordStrength.strong;
  }

  String generateStrongPassword() {
    const int length = 12;
    const String uppercase = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
    const String lowercase = 'abcdefghijklmnopqrstuvwxyz';
    const String numbers = '0123456789';
    const String symbols = '!@#\$%^&*()';

    const String all = uppercase + lowercase + numbers + symbols;
    final Random random = Random.secure();

    return String.fromCharCodes(
      Iterable.generate(
        length,
        (_) => all.codeUnitAt(random.nextInt(all.length)),
      ),
    );
  }

  Future<bool> isIpWhitelisted(String ipAddress) async {
    final List<String> whitelist = [
      '127.0.0.1',
      '192.168.1.%',
    ];

    for (var allowed in whitelist) {
      if (allowed.endsWith('.%')) {
        final prefix = allowed.substring(0, allowed.length - 2);
        if (ipAddress.startsWith(prefix)) return true;
      } else if (ipAddress == allowed) {
        return true;
      }
    }
    return false;
  }

  Future<void> logFailedAttempt(String email, String ipAddress) async {
    if (kDebugMode) {
      print('⚠️ Failed login attempt - Email: $email, IP: $ipAddress');
    }
  }
}

enum PasswordStrength {
  weak,
  medium,
  strong,
}

extension PasswordStrengthExtension on PasswordStrength {
  String get label {
    switch (this) {
      case PasswordStrength.weak:
        return 'tr_local_930cc8'.tr();
      case PasswordStrength.medium:
        return 'tr_local_e433c8'.tr();
      case PasswordStrength.strong:
        return 'tr_local_71684b'.tr();
    }
  }

  Color get color {
    switch (this) {
      case PasswordStrength.weak:
        return Colors.red;
      case PasswordStrength.medium:
        return Colors.orange;
      case PasswordStrength.strong:
        return Colors.green;
    }
  }
}
