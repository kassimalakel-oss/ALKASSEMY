// lib/models/webhook_model.dart
class Webhook {
  int? id;
  String name;
  String url;
  String secret;
  List<String> events;
  bool isActive;
  int? retryCount;
  int? timeout;
  DateTime createdAt;
  DateTime? updatedAt;

  Webhook({
    this.id,
    required this.name,
    required this.url,
    required this.secret,
    required this.events,
    this.isActive = true,
    this.retryCount = 3,
    this.timeout = 30,
    required this.createdAt,
    this.updatedAt,
  });

  factory Webhook.fromJson(Map<String, dynamic> json) {
    return Webhook(
      id: json['id'],
      name: json['name'],
      url: json['url'],
      secret: json['secret'] ?? '',
      events: List<String>.from(json['events'] ?? []),
      isActive: json['is_active'] ?? true,
      retryCount: json['retry_count'] ?? 3,
      timeout: json['timeout'] ?? 30,
      createdAt: DateTime.parse(json['created_at']),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'])
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'url': url,
      'secret': secret,
      'events': events,
      'is_active': isActive,
      'retry_count': retryCount,
      'timeout': timeout,
    };
  }

  Webhook copyWith({
    int? id,
    String? name,
    String? url,
    String? secret,
    List<String>? events,
    bool? isActive,
    int? retryCount,
    int? timeout,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Webhook(
      id: id ?? this.id,
      name: name ?? this.name,
      url: url ?? this.url,
      secret: secret ?? this.secret,
      events: events ?? List.from(this.events),
      isActive: isActive ?? this.isActive,
      retryCount: retryCount ?? this.retryCount,
      timeout: timeout ?? this.timeout,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
