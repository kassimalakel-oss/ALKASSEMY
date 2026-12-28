import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'offline_operation_id.dart';

/// Persistent local database for Offline-First data.
///
/// A business record and its outbox operation must be written in the same
/// SQLite transaction. A sync worker may mark an operation as synced only
/// after the server confirms its idempotent result.
class OfflineDatabase {
  OfflineDatabase._();

  /// Injects an already-open SQLite connection for deterministic integration tests.
  OfflineDatabase.testing(Database database) : _database = database;

  /// Creates the production schema on an injected in-memory database.
  Future<void> createSchemaForTesting() async {
    await _createSchema(await database);
  }

  static final OfflineDatabase instance = OfflineDatabase._();

  static const int schemaVersion = 6;
  static const String databaseName = 'alqasemy_offline.db';

  Database? _database;
  Future<Database>? _opening;

  Future<Database> get database async {
    final current = _database;
    if (current != null && current.isOpen) return current;

    // Coalesce concurrent first-open calls. Without this guard, multiple
    // repositories can race while opening the same SQLite file at startup.
    final pending = _opening ??= _open();
    try {
      final opened = await pending;
      _database = opened;
      return opened;
    } catch (_) {
      if (identical(_opening, pending)) _opening = null;
      rethrow;
    } finally {
      if (identical(_opening, pending)) _opening = null;
    }
  }

  Future<Database> _open() async {
    // Browser databases are named entries in IndexedDB, not filesystem paths.
    final path = kIsWeb
        ? databaseName
        : p.join(await getDatabasesPath(), databaseName);
    return openDatabase(
      path,
      version: schemaVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        // WAL is a filesystem journal mode; the web VFS persists through IndexedDB.
        if (!kIsWeb) {
          await db.execute('PRAGMA journal_mode = WAL');
        }
        await db.execute('PRAGMA busy_timeout = 5000');
      },
      onCreate: (db, version) async => _createSchema(db),
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 1) {
          await _createSchema(db);
        } else if (oldVersion < 2) {
          await _createOfflineDocumentsTable(db);
        }
        if (oldVersion < 3) {
          await _createDeviceIdentityTable(db);
        }
        if (oldVersion < 4) {
          // Legacy cache rows cannot be safely attributed to one user because
          // older versions did not store user identity. Keep them inaccessible
          // rather than risk exposing one user's records to another.
          await _upgradeOfflineCacheUserScope(db, '');
        }
        if (oldVersion < 5) {
          await _createStockTransferIntentsTable(db);
        } else if (oldVersion < 6) {
          await db.execute(
            "ALTER TABLE stock_transfer_intents ADD COLUMN payload_json TEXT NOT NULL DEFAULT '{}'",
          );
        }
      },
    );
  }

  Future<void> _createSchema(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE sync_outbox (
        operation_id TEXT PRIMARY KEY NOT NULL,
        operation_type TEXT NOT NULL,
        company_id TEXT NOT NULL,
        branch_id TEXT,
        user_id TEXT NOT NULL,
        device_id TEXT NOT NULL,
        schema_version INTEGER NOT NULL DEFAULT 1,
        payload_json TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending'
          CHECK (status IN ('pending', 'syncing', 'synced', 'conflict', 'failed')),
        attempts INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        next_attempt_at TEXT,
        last_error TEXT,
        server_result_json TEXT,
        synced_at TEXT
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_sync_outbox_pending
      ON sync_outbox(status, next_attempt_at, created_at)
    ''');
    await db.execute('''
      CREATE INDEX idx_sync_outbox_company
      ON sync_outbox(company_id, branch_id, created_at)
    ''');

    await db.execute('''
      CREATE TABLE sync_cursors (
        scope_key TEXT PRIMARY KEY NOT NULL,
        cursor_value TEXT,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sync_conflicts (
        conflict_id TEXT PRIMARY KEY NOT NULL,
        operation_id TEXT NOT NULL,
        company_id TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        entity_id TEXT,
        local_payload_json TEXT NOT NULL,
        remote_payload_json TEXT,
        conflict_reason TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'open'
          CHECK (status IN ('open', 'resolved', 'rejected')),
        created_at TEXT NOT NULL,
        resolved_at TEXT,
        FOREIGN KEY(operation_id) REFERENCES sync_outbox(operation_id)
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_sync_conflicts_open
      ON sync_conflicts(company_id, status, created_at)
    ''');

    await db.execute('''
      CREATE TABLE offline_cache (
        user_id TEXT NOT NULL,
        company_id TEXT NOT NULL,
        branch_id TEXT NOT NULL DEFAULT '',
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        server_version TEXT,
        fetched_at TEXT NOT NULL,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY(user_id, company_id, branch_id, entity_type, entity_id)
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_offline_cache_lookup
      ON offline_cache(user_id, company_id, branch_id, entity_type, is_deleted)
    ''');

    await _createOfflineDocumentsTable(db);
    await _createStockTransferIntentsTable(db);
    await _createDeviceIdentityTable(db);
  }


  Future<void> _upgradeOfflineCacheUserScope(
    DatabaseExecutor db,
    String legacyUserId,
  ) async {
    // Rebuild the cache primary key to include the verified user identity.
    // Legacy rows are assigned only to the currently authenticated/offline-
    // verified user; if no identity is available they remain inaccessible.
    await db.execute('DROP INDEX IF EXISTS idx_offline_cache_lookup');
    await db.execute('ALTER TABLE offline_cache RENAME TO offline_cache_legacy');
    await db.execute('''
      CREATE TABLE offline_cache (
        user_id TEXT NOT NULL,
        company_id TEXT NOT NULL,
        branch_id TEXT NOT NULL DEFAULT '',
        entity_type TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        server_version TEXT,
        fetched_at TEXT NOT NULL,
        is_deleted INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY(user_id, company_id, branch_id, entity_type, entity_id)
      )
    ''');
    await db.execute('''
      INSERT INTO offline_cache(
        user_id, company_id, branch_id, entity_type, entity_id,
        payload_json, server_version, fetched_at, is_deleted
      )
      SELECT ?, company_id, branch_id, entity_type, entity_id,
        payload_json, server_version, fetched_at, is_deleted
      FROM offline_cache_legacy
    ''', [legacyUserId]);
    await db.execute('DROP TABLE offline_cache_legacy');
    await db.execute('''
      CREATE INDEX idx_offline_cache_lookup
      ON offline_cache(user_id, company_id, branch_id, entity_type, is_deleted)
    ''');
  }

  Future<void> _createOfflineDocumentsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE offline_documents (
        document_id TEXT PRIMARY KEY NOT NULL,
        operation_id TEXT NOT NULL UNIQUE,
        document_type TEXT NOT NULL,
        company_id TEXT NOT NULL,
        branch_id TEXT,
        user_id TEXT NOT NULL,
        device_id TEXT NOT NULL,
        local_number TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending'
          CHECK (status IN ('pending', 'syncing', 'synced', 'failed', 'conflict', 'rejected')),
        server_id TEXT,
        server_number TEXT,
        last_error TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_offline_documents_scope
      ON offline_documents(company_id, branch_id, document_type, status, created_at)
    ''');
  }


  /// Durable idempotency keys for online stock transfers. This is not an
  /// offline queue: it only preserves the same server operation ID across
  /// process restarts when a request may have committed before its response.
  Future<void> _createStockTransferIntentsTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS stock_transfer_intents (
        operation_id TEXT PRIMARY KEY NOT NULL,
        company_id TEXT NOT NULL,
        user_id TEXT NOT NULL,
        fingerprint TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at TEXT NOT NULL,
        UNIQUE(company_id, user_id, fingerprint)
      )
    ''');
  }

  Future<void> _createDeviceIdentityTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS offline_device_identity (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        device_id TEXT NOT NULL UNIQUE
      )
    ''');
  }

  /// Stable per-installation identity. It is generated once and persisted in
  /// SQLite; it is never derived from a user ID or transient device metadata.
  Future<String> getOrCreateDeviceId() async {
    final db = await database;
    return db.transaction((transaction) async {
      final rows = await transaction.query(
        'offline_device_identity',
        columns: ['device_id'],
        where: 'id = 1',
        limit: 1,
      );
      if (rows.isNotEmpty) return rows.first['device_id']! as String;
      final id = newOfflineOperationId();
      await transaction.insert('offline_device_identity', {
        'id': 1,
        'device_id': id,
      });
      return id;
    });
  }

  Future<T> transaction<T>(
    Future<T> Function(Transaction transaction) action,
  ) async {
    final db = await database;
    return db.transaction(action);
  }

  Future<void> close() async {
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) await db.close();
  }
}
