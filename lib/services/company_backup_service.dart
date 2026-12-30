import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../config/supabase_config.dart';

import '../data/offline/offline_database.dart';
import 'auth_service.dart';
import 'company_backup_crypto.dart';

/// Company-scoped, encrypted archive for durable local Offline-First state.
/// This does not replace a server-side PostgreSQL backup.
class CompanyBackupService {
  CompanyBackupService({
    required AuthService authService,
    OfflineDatabase? database,
  })  : _auth = authService,
        _offlineDatabase = database ?? OfflineDatabase.instance;

  final AuthService _auth;
  final OfflineDatabase _offlineDatabase;

  static const int archiveVersion = 1;
  static const String _format = 'alqasemy-company-offline-backup';
  static const List<String> _companyTables = [
    'sync_outbox',
    'sync_conflicts',
    'offline_cache',
    'offline_documents',
    'stock_transfer_intents',
  ];

  Future<String> _requireCompanyId() async {
    final companyId = await _auth.getCurrentCompanyId();
    if (companyId == null || companyId.trim().isEmpty) {
      throw StateError('لا يمكن إنشاء نسخة احتياطية دون تحديد الشركة الحالية.');
    }
    return companyId;
  }

  Future<File> createBackup({String? backupName, required String passphrase}) async {
    if (kIsWeb) {
      throw UnsupportedError('نسخ قاعدة SQLite للويب يحتاج آلية تصدير IndexedDB مستقلة.');
    }
    if (!_auth.hasPermission('backup.manage')) {
      throw StateError('ليست لديك صلاحية إنشاء النسخ الاحتياطية.');
    }
    final companyId = await _requireCompanyId();
    final db = await _offlineDatabase.database;
    final tables = <String, List<Map<String, Object?>>>{};

    await db.transaction((txn) async {
      for (final table in _companyTables) {
        tables[table] = await txn.query(
          table,
          where: 'company_id = ?',
          whereArgs: [companyId],
        );
      }
    });

    final payload = <String, Object?>{
      'format': _format,
      'archiveVersion': archiveVersion,
      'databaseSchemaVersion': OfflineDatabase.schemaVersion,
      'companyId': companyId,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'createdBy': _auth.currentUserId,
      'tables': tables,
    };
    final checksum = sha256.convert(utf8.encode(jsonEncode(payload))).toString();
    final archive = jsonEncode({
      'payload': payload,
      'checksumAlgorithm': 'sha256',
      'checksum': checksum,
    });
    final encrypted = CompanyBackupCrypto.encryptBytes(
      utf8.encode(archive),
      passphrase: passphrase,
    );

    final backupDirectory = Directory(
      p.join(await getDatabasesPath(), 'company_backups', companyId),
    );
    await backupDirectory.create(recursive: true);
    final safeName = (backupName ??
            'company_backup_${DateTime.now().toUtc().millisecondsSinceEpoch}')
        .replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    final destination = File(p.join(backupDirectory.path, '$safeName.enc'));
    final temporary = File('${destination.path}.tmp');
    await temporary.writeAsBytes(encrypted, flush: true);
    await verifyBackupFile(
      temporary.path,
      passphrase: passphrase,
      expectedCompanyId: companyId,
    );
    if (await destination.exists()) {
      await temporary.delete();
      throw FileSystemException('نسخة بهذا الاسم موجودة مسبقًا.', destination.path);
    }
    return temporary.rename(destination.path);
  }

  Future<Map<String, Object?>> verifyBackupFile(
    String filePath, {
    required String passphrase,
    String? expectedCompanyId,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) throw const FormatException('ملف النسخة غير موجود.');
    final plaintext = CompanyBackupCrypto.decryptBytes(
      await file.readAsBytes(),
      passphrase: passphrase,
    );
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(plaintext));
    } on FormatException {
      throw const FormatException('محتوى النسخة بعد فك التشفير غير صالح.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('بنية ملف النسخة غير صالحة.');
    }
    final payload = decoded['payload'];
    if (payload is! Map<String, dynamic> ||
        payload['format'] != _format ||
        payload['archiveVersion'] != archiveVersion) {
      throw const FormatException('صيغة النسخة أو إصدارها غير مدعوم.');
    }
    final companyId = payload['companyId']?.toString();
    if (companyId == null || companyId.isEmpty ||
        (expectedCompanyId != null && companyId != expectedCompanyId)) {
      throw const FormatException('النسخة لا تخص الشركة الحالية.');
    }
    if (payload['databaseSchemaVersion'] != OfflineDatabase.schemaVersion) {
      throw const FormatException('إصدار قاعدة البيانات غير متوافق مع هذه النسخة.');
    }
    final tables = payload['tables'];
    if (tables is! Map<String, dynamic> ||
        _companyTables.any((table) => tables[table] is! List)) {
      throw const FormatException('النسخة لا تحتوي جميع جداول العمل المحلي المطلوبة.');
    }
    final expectedChecksum = decoded['checksum']?.toString();
    final actualChecksum = sha256.convert(utf8.encode(jsonEncode(payload))).toString();
    if (decoded['checksumAlgorithm'] != 'sha256' ||
        expectedChecksum == null ||
        expectedChecksum != actualChecksum) {
      throw const FormatException('فشل التحقق من سلامة ملف النسخة.');
    }
    for (final table in _companyTables) {
      for (final row in tables[table] as List) {
        if (row is! Map<String, dynamic> ||
            row['company_id']?.toString() != companyId) {
          throw const FormatException('تحتوي النسخة سجلًا خارج نطاق الشركة.');
        }
      }
    }
    return payload.cast<String, Object?>();
  }

  Future<void> restoreBackup(
    String filePath, {
    required String passphrase,
  }) async {
    if (kIsWeb) {
      throw UnsupportedError('استعادة النسخ المحلية على الويب غير مفعّلة بعد.');
    }
    if (!_auth.hasPermission('backup.restore') &&
        !_auth.hasPermission('backup.manage')) {
      throw StateError('ليست لديك صلاحية استعادة النسخ الاحتياطية.');
    }
    final companyId = await _requireCompanyId();
    final payload = await verifyBackupFile(
      filePath,
      passphrase: passphrase,
      expectedCompanyId: companyId,
    );
    final tables = payload['tables'] as Map<String, dynamic>;
    final db = await _offlineDatabase.database;

    await db.transaction((txn) async {
      await txn.delete('sync_conflicts', where: 'company_id = ?', whereArgs: [companyId]);
      await txn.delete('sync_outbox', where: 'company_id = ?', whereArgs: [companyId]);
      await txn.delete('offline_cache', where: 'company_id = ?', whereArgs: [companyId]);
      await txn.delete('offline_documents', where: 'company_id = ?', whereArgs: [companyId]);
      await txn.delete('stock_transfer_intents', where: 'company_id = ?', whereArgs: [companyId]);

      for (final table in _companyTables) {
        for (final row in (tables[table] as List).cast<Map<String, dynamic>>()) {
          if (row['company_id']?.toString() != companyId) {
            throw const FormatException('رفض استعادة سجل خارج نطاق الشركة.');
          }
          await txn.insert(table, row, conflictAlgorithm: ConflictAlgorithm.abort);
        }
      }
    });
  }

  /// Uploads only a verified encrypted archive. Plaintext is never sent to Storage.
  Future<String> uploadCloudBackup(
    File file, {
    required String passphrase,
  }) async {
    if (!_auth.hasPermission('backup.manage')) {
      throw StateError('ليست لديك صلاحية رفع النسخ الاحتياطية.');
    }
    if (kIsWeb) {
      throw UnsupportedError('رفع نسخ SQLite من الويب غير مدعوم في هذه المرحلة.');
    }
    final companyId = await _requireCompanyId();
    if (!file.path.endsWith('.enc')) {
      throw const FormatException('يُسمح برفع ملفات النسخ المشفرة فقط.');
    }
    await verifyBackupFile(
      file.path,
      passphrase: passphrase,
      expectedCompanyId: companyId,
    );
    final objectName = 'backup_${DateTime.now().toUtc().millisecondsSinceEpoch}_${const Uuid().v4()}.enc';
    final objectPath = '$companyId/$objectName';
    await SupabaseConfig.client.storage
        .from(SupabaseConfig.bucketCompanyBackups)
        .uploadBinary(
          objectPath,
          await file.readAsBytes(),
          fileOptions: const FileOptions(
            upsert: false,
            contentType: 'application/octet-stream',
          ),
        );
    return objectName;
  }

  Future<List<String>> listCloudBackups() async {
    if (!_auth.hasPermission('backup.manage') &&
        !_auth.hasPermission('backup.restore')) {
      throw StateError('ليست لديك صلاحية عرض النسخ الاحتياطية السحابية.');
    }
    final companyId = await _requireCompanyId();
    final objects = await SupabaseConfig.client.storage
        .from(SupabaseConfig.bucketCompanyBackups)
        .list(path: companyId);
    final names = objects
        .map((object) => object.name)
        .where((name) => name.endsWith('.enc') && !name.contains('/'))
        .toList();
    names.sort((a, b) => b.compareTo(a));
    return names;
  }

  /// Downloads an encrypted object, validates its MAC and company scope, then
  /// stores the still-encrypted bytes in the local company backup directory.
  Future<File> downloadCloudBackup(
    String objectName, {
    required String passphrase,
  }) async {
    if (!_auth.hasPermission('backup.restore') &&
        !_auth.hasPermission('backup.manage')) {
      throw StateError('ليست لديك صلاحية تنزيل النسخ الاحتياطية.');
    }
    if (kIsWeb) {
      throw UnsupportedError('تنزيل نسخ SQLite للويب غير مدعوم في هذه المرحلة.');
    }
    if (!_isSafeObjectName(objectName)) {
      throw const FormatException('اسم النسخة السحابية غير صالح.');
    }
    final companyId = await _requireCompanyId();
    final bytes = await SupabaseConfig.client.storage
        .from(SupabaseConfig.bucketCompanyBackups)
        .download('$companyId/$objectName');
    final directory = Directory(
      p.join(await getDatabasesPath(), 'company_backups', companyId),
    );
    await directory.create(recursive: true);
    final destination = File(p.join(directory.path, objectName));
    if (await destination.exists()) {
      throw FileSystemException('هذه النسخة موجودة محليًا بالفعل.', destination.path);
    }
    final temporary = File('${destination.path}.tmp');
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      await verifyBackupFile(
        temporary.path,
        passphrase: passphrase,
        expectedCompanyId: companyId,
      );
      return await temporary.rename(destination.path);
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
  }

  Future<void> deleteCloudBackup(String objectName) async {
    if (!_auth.hasPermission('backup.manage')) {
      throw StateError('ليست لديك صلاحية حذف النسخ الاحتياطية السحابية.');
    }
    if (!_isSafeObjectName(objectName)) {
      throw const FormatException('اسم النسخة السحابية غير صالح.');
    }
    final companyId = await _requireCompanyId();
    await SupabaseConfig.client.storage
        .from(SupabaseConfig.bucketCompanyBackups)
        .remove(['$companyId/$objectName']);
  }

  bool _isSafeObjectName(String name) =>
      name.endsWith('.enc') &&
      !name.contains('/') &&
      !name.contains('\\\\') &&
      !name.contains('..') &&
      RegExp(r'^[A-Za-z0-9_.-]+
    if (kIsWeb) return const [];
    final companyId = await _requireCompanyId();
    final directory = Directory(
      p.join(await getDatabasesPath(), 'company_backups', companyId),
    );
    if (!await directory.exists()) return const [];
    final files = directory
        .listSync(followLinks: false)
        .whereType<File>()
        .where((file) => file.path.endsWith('.enc'))
        .toList();
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files;
  }
}
).hasMatch(name);

  Future<List<File>> listBackups() async {
    if (!_auth.hasPermission('backup.manage') &&
        !_auth.hasPermission('backup.restore')) {
      throw StateError('ليست لديك صلاحية عرض النسخ الاحتياطية.');
    }
    if (kIsWeb) return const [];
    final companyId = await _requireCompanyId();
    final directory = Directory(
      p.join(await getDatabasesPath(), 'company_backups', companyId),
    );
    if (!await directory.exists()) return const [];
    final files = directory
        .listSync(followLinks: false)
        .whereType<File>()
        .where((file) => file.path.endsWith('.enc'))
        .toList();
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files;
  }
}
