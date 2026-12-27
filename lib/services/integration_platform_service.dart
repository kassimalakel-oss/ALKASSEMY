import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/integration_platform_models.dart';

/// Tenant-scoped integration API. Secret values are write-only and never cached.
class IntegrationPlatformService {
  IntegrationPlatformService._();
  static final IntegrationPlatformService instance = IntegrationPlatformService._();
  final SupabaseClient _client = SupabaseConfig.client;
  String? _companyId;
  bool _schedulerActivated = false;

  Future<String> _requireCompanyId() async {
    final user = _client.auth.currentUser;
    if (user == null) throw StateError('authentication_required');
    if (_companyId != null) return _companyId!;
    final profile = await _client.from('user_profiles').select('company_id')
        .eq('id', user.id).maybeSingle();
    final id = profile?['company_id']?.toString();
    if (id == null || id.isEmpty) throw StateError('company_profile_missing');
    _companyId = id;
    return id;
  }

  Future<List<IntegrationProviderCatalog>> getCatalog({String? category}) async {
    final result = await _client.rpc('list_integration_providers', params: {'p_category': category});
    return (result as List).map((row) => IntegrationProviderCatalog.fromJson(
      Map<String, dynamic>.from(row as Map))).toList();
  }

  Future<List<CompanyIntegration>> getCompanyIntegrations() async {
    final companyId = await _requireCompanyId();
    final result = await _client.rpc('list_company_integrations', params: {'p_company_id': companyId});
    return (result as List).map((row) => CompanyIntegration.fromJson(
      Map<String, dynamic>.from(row as Map))).toList();
  }

  Future<String> saveIntegration({required String providerKey, required String displayName,
    required String environment, Map<String, dynamic> config = const {}, String? integrationId}) async {
    final companyId = await _requireCompanyId();
    final result = await _client.rpc('upsert_company_integration', params: {
      'p_company_id': companyId, 'p_provider_key': providerKey, 'p_display_name': displayName,
      'p_environment': environment, 'p_config': config, 'p_integration_id': integrationId,
    });
    return result.toString();
  }

  Future<void> saveSecret({required String integrationId, required String secretKey,
    required String secretValue}) async {
    final companyId = await _requireCompanyId();
    await _client.rpc('set_company_integration_secret', params: {
      'p_company_id': companyId, 'p_integration_id': integrationId,
      'p_secret_key': secretKey, 'p_secret_value': secretValue,
    });
  }

  Future<void> setEnabled({required String integrationId, required bool enabled}) async {
    final companyId = await _requireCompanyId();
    await _client.rpc('set_company_integration_enabled', params: {
      'p_company_id': companyId, 'p_integration_id': integrationId, 'p_enabled': enabled,
    });
  }

  Future<String> createWebhookEndpoint({required String name, required String direction,
    String? endpointUrl, String? integrationId, List<String> subscribedEvents = const []}) async {
    final companyId = await _requireCompanyId();
    final result = await _client.rpc('create_company_webhook_endpoint', params: {
      'p_company_id': companyId, 'p_name': name, 'p_direction': direction,
      'p_endpoint_url': endpointUrl, 'p_integration_id': integrationId,
      'p_subscribed_events': subscribedEvents,
    });
    return result.toString();
  }



  Future<List<CompanyWebhookEndpoint>> getCompanyWebhookEndpoints() async {
    final companyId = await _requireCompanyId();
    final result = await _client.rpc('integration_list_company_webhook_endpoints', params: {
      'p_company_id': companyId,
    });
    return (result as List).map((row) => CompanyWebhookEndpoint.fromJson(
      Map<String, dynamic>.from(row as Map))).toList();
  }

  Future<void> saveWebhookSecret({required String endpointId, required String secretValue}) async {
    final companyId = await _requireCompanyId();
    await _client.rpc('integration_set_webhook_secret', params: {
      'p_company_id': companyId, 'p_endpoint_id': endpointId, 'p_secret_value': secretValue,
    });
  }

  Future<void> approveWebhookHost(String hostname) async {
    final companyId = await _requireCompanyId();
    await _client.rpc('integration_approve_webhook_host', params: {
      'p_company_id': companyId, 'p_hostname': hostname,
    });
  }

  Future<void> setWebhookEndpointEnabled({required String endpointId, required bool enabled}) async {
    final companyId = await _requireCompanyId();
    await _client.rpc('integration_set_webhook_endpoint_enabled', params: {
      'p_company_id': companyId, 'p_endpoint_id': endpointId, 'p_enabled': enabled,
    });
  }

  Future<void> ensureDispatcherSchedule() async {
    if (_schedulerActivated) return;
    try {
      final companyId = await _requireCompanyId();
      await _client.functions.invoke('integration-scheduler-setup', body: {'company_id': companyId});
      _schedulerActivated = true;
    } catch (_) {
      // Users with view-only access cannot bootstrap the worker; management users can on the next load.
    }
  }

  String inboundWebhookUrl(String endpointId) =>
      'https://llrgiomzyryyswzxtfan.supabase.co/functions/v1/integration-webhook/$endpointId';


  List<Map<String, dynamic>> _mapRows(dynamic rows) => (rows as List)
      .map((row) => Map<String, dynamic>.from(row as Map)).toList();

  Future<Map<String, List<Map<String, dynamic>>>> getFinancialImportOptions() async {
    final companyId = await _requireCompanyId();
    final results = await Future.wait([
      _client.from('company_branches').select('id,name,name_ar')
          .eq('company_id', companyId).eq('is_active', true).order('name'),
      _client.from('warehouses').select('id,name,branch_id')
          .eq('company_id', companyId).eq('is_active', true).order('name'),
      _client.from('cash_boxes').select('id,name,name_ar,branch_id')
          .eq('company_id', companyId).eq('is_active', true)
          .eq('is_closed', false).eq('is_deleted', false).order('name'),
    ]);
    return {
      'branches': _mapRows(results[0]),
      'warehouses': _mapRows(results[1]),
      'cash_boxes': _mapRows(results[2]),
    };
  }

  Future<Map<String, dynamic>?> getFinancialImportProfile(String integrationId) async {
    final companyId = await _requireCompanyId();
    final result = await _client.rpc('integration_get_financial_import_profile', params: {
      'p_company_id': companyId, 'p_integration_id': integrationId,
    });
    return result == null ? null : Map<String, dynamic>.from(result as Map);
  }

  Future<void> saveFinancialImportProfile({
    required String integrationId,
    required String branchId,
    required String warehouseId,
    String? cashBoxId,
    bool enabled = true,
  }) async {
    final companyId = await _requireCompanyId();
    await _client.rpc('integration_save_financial_import_profile', params: {
      'p_company_id': companyId,
      'p_integration_id': integrationId,
      'p_branch_id': branchId,
      'p_warehouse_id': warehouseId,
      'p_period_id': null,
      'p_cash_box_id': cashBoxId,
      'p_cost_center_id': null,
      'p_enabled': enabled,
    });
  }

  Future<List<Map<String, dynamic>>> getFinancialInbox() async {
    final companyId = await _requireCompanyId();
    final result = await _client.rpc('integration_list_financial_inbox', params: {
      'p_company_id': companyId,
    });
    return _mapRows(result);
  }

  Future<Map<String, dynamic>> importFinancialDocument(String documentId) async {
    final result = await _client.rpc('integration_import_financial_document_v2', params: {
      'p_document_id': documentId,
    });
    return Map<String, dynamic>.from(result as Map);
  }

  void clearTenantCache() { _companyId = null; _schedulerActivated = false; }
}
