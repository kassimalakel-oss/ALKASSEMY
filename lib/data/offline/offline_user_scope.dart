import '../../config/supabase_config.dart';
import '../../services/offline_auth_cache.dart';

/// Resolves the local data owner from the active Supabase session or the
/// authenticated offline-unlock snapshot. Repositories use this to prevent
/// records created by one account from appearing in another account's cache.
class OfflineUserScope {
  OfflineUserScope._();

  static Future<String?> currentUserId() async {
    try {
      final sessionUserId = SupabaseConfig.client.auth.currentUser?.id;
      if (sessionUserId != null && sessionUserId.isNotEmpty) {
        return sessionUserId;
      }
    } catch (_) {
      // Supabase may not be initialized in an isolated local test.
    }

    try {
      final snapshot = await OfflineAuthCache.instance.read();
      final cachedUserId = snapshot?['user_id']?.toString();
      if (cachedUserId != null && cachedUserId.isNotEmpty) {
        return cachedUserId;
      }
    } catch (_) {
      // Fail closed when secure storage is unavailable.
    }
    return null;
  }
}
