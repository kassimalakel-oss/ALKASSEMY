import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline_cache_repository.dart';
import '../data/offline/offline_database.dart';
import '../data/offline/offline_document_repository.dart';
import '../data/offline/offline_operation_id.dart';
import 'offline_sync_service.dart';

class ProductCategoryService {
  ProductCategoryService({SupabaseClient? client, OfflineCacheRepository? cache})
      : _client = client ?? SupabaseConfig.client, _cache = cache ?? OfflineCacheRepository();
  final SupabaseClient _client;
  final OfflineCacheRepository _cache;
  static const _entityType = 'product_categories';

  Future<List<Map<String, dynamic>>> getCategories(String companyId) async {
    final cached = await _cache.getAll(companyId: companyId, entityType: _entityType);
    final byId = <String, Map<String, dynamic>>{for (final r in cached) r.entityId: Map<String,dynamic>.from(r.payload)};
    try {
      final rows = await _client.from(_entityType).select('id,company_id,parent_id,name,description,is_active,created_at,updated_at,last_sync_operation_id').eq('company_id',companyId).eq('is_active',true).order('name');
      for (final row in rows) {
        final value = Map<String,dynamic>.from(row); final id = value['id'].toString(); final local = byId[id];
        if (local == null || local['_offline_pending_sync'] != true || local['_offline_operation_id'] == value['last_sync_operation_id']) byId[id] = value;
      }
      final now=DateTime.now().toUtc();
      await _cache.replaceScope(companyId:companyId,entityType:_entityType,records:byId.values.map((row)=>OfflineCacheRecord(companyId:companyId,entityType:_entityType,entityId:row['id'].toString(),payload:row,fetchedAt:now,serverVersion:row['updated_at']?.toString())));
    } catch (_) {}
    return byId.values.where((r)=>r['is_active']!=false).map((r)=>Map<String,dynamic>.from(r)).toList()..sort((a,b)=>(a['name']??'').toString().compareTo((b['name']??'').toString()));
  }

  Future<Map<String,dynamic>> createCategory({required String companyId,required String name,String? parentId}) async {
    final normalized=name.trim().replaceAll(RegExp(r'\s+'),' ');
    if(normalized.isEmpty) throw ArgumentError('اسم المجموعة مطلوب');
    final userId=_client.auth.currentUser?.id;
    if(userId==null||userId.isEmpty) throw StateError('يلزم تسجيل الدخول لحفظ المجموعة.');
    final id=newOfflineOperationId();
    final deviceId=await OfflineDatabase.instance.getOrCreateDeviceId();
    final now=DateTime.now().toUtc().toIso8601String();
    final payload=<String,dynamic>{'id':id,'company_id':companyId,'parent_id':parentId,'name':normalized,'is_active':true,'created_at':now,'updated_at':now};
    final doc=await OfflineDocumentRepository().saveQueuedDocument(documentType:'product_category',operationType:'product_category.upsert',companyId:companyId,userId:userId,deviceId:deviceId,documentId:id,localNumber:normalized,payload:payload);
    final local=<String,dynamic>{...payload,'_offline_pending_sync':true,'_offline_operation_id':doc.operationId};
    await _cache.put(OfflineCacheRecord(companyId:companyId,entityType:_entityType,entityId:id,payload:local,fetchedAt:DateTime.now().toUtc()));
    try { await OfflineSyncService.instance.initialize(); await OfflineSyncService.instance.syncPendingNow(); } catch (_) {}
    return local;
  }
}
