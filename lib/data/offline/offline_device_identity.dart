import 'package:shared_preferences/shared_preferences.dart';

import 'offline_operation_id.dart';

/// Stable identifier for this installation. It is not an authentication token.
class OfflineDeviceIdentity {
  OfflineDeviceIdentity._();

  static const String _storageKey = 'offline_device_id';
  static String? _cachedId;
  static Future<String>? _idFuture;

  /// Coalesces concurrent first reads so every caller receives the same
  /// installation identity, even while secure preferences are initializing.
  static Future<String> get id {
    final cached = _cachedId;
    if (cached != null) return Future.value(cached);
    return _idFuture ??= _loadOrCreateId();
  }

  static Future<String> _loadOrCreateId() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final stored = preferences.getString(_storageKey);
      if (stored != null && stored.isNotEmpty) {
        _cachedId = stored;
        return stored;
      }

      final generated = newOfflineOperationId();
      final saved = await preferences.setString(_storageKey, generated);
      if (!saved) {
        throw StateError('Could not persist the offline device identity.');
      }
      _cachedId = generated;
      return generated;
    } catch (_) {
      // Allow a later call to recover from transient platform-store failures.
      _idFuture = null;
      rethrow;
    }
  }
}
