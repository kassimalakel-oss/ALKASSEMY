class IntegrationProviderCatalog {
  final String providerKey, category, displayName, displayNameAr, authType;
  final List<String> capabilities, supportedRegions;
  final Map<String, dynamic> configSchema;
  const IntegrationProviderCatalog({required this.providerKey, required this.category,
    required this.displayName, required this.displayNameAr, required this.authType,
    required this.capabilities, required this.supportedRegions, required this.configSchema});
  factory IntegrationProviderCatalog.fromJson(Map<String, dynamic> json) => IntegrationProviderCatalog(
    providerKey: json['provider_key'] as String, category: json['category'] as String,
    displayName: json['display_name'] as String, displayNameAr: json['display_name_ar'] as String,
    authType: json['auth_type'] as String? ?? 'none',
    capabilities: List<String>.from(json['capabilities'] ?? const []),
    supportedRegions: List<String>.from(json['supported_regions'] ?? const []),
    configSchema: Map<String, dynamic>.from(json['config_schema'] ?? const {}));
}
class CompanyIntegration {
  final String id, companyId, providerKey, displayName, environment, status, healthStatus;
  final bool isEnabled;
  final Map<String, dynamic> config;
  final int configVersion;
  final DateTime? lastCheckedAt, lastSyncedAt;
  final String? lastErrorCode, lastErrorMessage;
  final List<String> configuredSecretKeys;
  const CompanyIntegration({required this.id, required this.companyId, required this.providerKey,
    required this.displayName, required this.environment, required this.status, required this.isEnabled,
    required this.config, required this.configVersion, required this.healthStatus,
    required this.configuredSecretKeys, this.lastCheckedAt, this.lastSyncedAt,
    this.lastErrorCode, this.lastErrorMessage});
  factory CompanyIntegration.fromJson(Map<String, dynamic> json) => CompanyIntegration(
    id: json['id'] as String, companyId: json['company_id'] as String,
    providerKey: json['provider_key'] as String, displayName: json['display_name'] as String? ?? '',
    environment: json['environment'] as String? ?? 'sandbox', status: json['status'] as String? ?? 'draft',
    isEnabled: json['is_enabled'] as bool? ?? false,
    config: Map<String, dynamic>.from(json['config_json'] ?? const {}),
    configVersion: (json['config_version'] as num?)?.toInt() ?? 1,
    healthStatus: json['health_status'] as String? ?? 'unknown',
    lastCheckedAt: _date(json['last_checked_at']), lastSyncedAt: _date(json['last_synced_at']),
    lastErrorCode: json['last_error_code'] as String?, lastErrorMessage: json['last_error_message'] as String?,
    configuredSecretKeys: List<String>.from(json['configured_secret_keys'] ?? const []));
  static DateTime? _date(dynamic value) => value == null ? null : DateTime.tryParse(value.toString());
}


class CompanyWebhookEndpoint {
  final String id, companyId, integrationId, name, direction, verificationStatus;
  final String? endpointUrl;
  final bool isEnabled;
  final List<String> subscribedEvents;
  final int replayWindowSeconds;
  final DateTime? createdAt, updatedAt;

  const CompanyWebhookEndpoint({
    required this.id, required this.companyId, required this.integrationId,
    required this.name, required this.direction, required this.verificationStatus,
    required this.isEnabled, required this.subscribedEvents, required this.replayWindowSeconds,
    this.endpointUrl, this.createdAt, this.updatedAt,
  });

  factory CompanyWebhookEndpoint.fromJson(Map<String, dynamic> json) => CompanyWebhookEndpoint(
    id: json['id'] as String,
    companyId: json['company_id'] as String,
    integrationId: json['integration_id'] as String,
    name: json['name'] as String? ?? '',
    direction: json['direction'] as String? ?? 'inbound',
    verificationStatus: json['verification_status'] as String? ?? 'pending',
    endpointUrl: json['endpoint_url'] as String?,
    isEnabled: json['is_enabled'] as bool? ?? false,
    subscribedEvents: List<String>.from(json['subscribed_events'] ?? const []),
    replayWindowSeconds: (json['replay_window_seconds'] as num?)?.toInt() ?? 300,
    createdAt: _date(json['created_at']),
    updatedAt: _date(json['updated_at']),
  );

  static DateTime? _date(dynamic value) => value == null ? null : DateTime.tryParse(value.toString());
}
