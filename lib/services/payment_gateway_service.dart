import 'dart:convert';
import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:easy_localization/easy_localization.dart';
// ==================== الأنواع الأساسية ====================

enum PaymentGatewayType {
  hyperpay,
  paytabs,
  tabby,
  tamara,
  stcPay,
  applePay,
  googlePay,
  mada,
  paypal,
}

enum PaymentStatus {
  pending,
  processing,
  completed,
  failed,
  refunded,
  cancelled,
}

// ==================== واجهة بوابة الدفع ====================

abstract class PaymentGateway {
  String get name;
  PaymentGatewayType get type;
  bool get isConfigured;

  Future<void> initialize(Map<String, dynamic> config);
  Future<PaymentResult> processPayment(PaymentRequest request);
  Future<PaymentStatus> checkStatus(String transactionId);
  Future<RefundResult> refundPayment(String transactionId, double amount,
      {String? reason});
  Future<void> handleWebhook(Map<String, dynamic> payload);
}

// ==================== طلب الدفع ====================

class PaymentRequest {
  final double amount;
  final String currency;
  final String invoiceNumber;
  final String customerEmail;
  final String? customerName;
  final String? customerPhone;
  final Map<String, dynamic>? cardDetails;
  final Map<String, dynamic>? additionalData;
  final List<CartItem>? items;
  final String? returnUrl;
  final String? webhookUrl;

  PaymentRequest({
    required this.amount,
    this.currency = 'YER', // ✅ تغيير العملة الافتراضية إلى الريال اليمني
    required this.invoiceNumber,
    required this.customerEmail,
    this.customerName,
    this.customerPhone,
    this.cardDetails,
    this.additionalData,
    this.items,
    this.returnUrl,
    this.webhookUrl,
  });

  Map<String, dynamic> toJson() => {
        'amount': amount,
        'currency': currency,
        'invoiceNumber': invoiceNumber,
        'customerEmail': customerEmail,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'cardDetails': cardDetails,
        'additionalData': additionalData,
        'items': items?.map((e) => e.toJson()).toList(),
        'returnUrl': returnUrl,
        'webhookUrl': webhookUrl,
      };
}

// ==================== بوابة HyperPay ====================

class HyperPayGateway implements PaymentGateway {
  @override
  String get name => 'HyperPay';

  @override
  PaymentGatewayType get type => PaymentGatewayType.hyperpay;

  @override
  bool get isConfigured => _apiKey != null && _merchantId != null;

  String? _apiKey;
  String? _merchantId;
  String? _baseUrl;
  bool _isTestMode = true;

  @override
  Future<void> initialize(Map<String, dynamic> config) async {
    _apiKey = config['apiKey'];
    _merchantId = config['merchantId'];
    _baseUrl = config['baseUrl'] ??
        (_isTestMode ? 'https://test.oppwa.com/v1' : 'https://oppwa.com/v1');
    _isTestMode = config['testMode'] ?? true;

    debugPrint('✅ HyperPay initialized (${_isTestMode ? 'TEST' : 'LIVE'} mode)');
  }

  @override
  Future<PaymentResult> processPayment(PaymentRequest request) async {
    try {
      // تحضير بيانات الدفع لـ HyperPay
      final paymentData = {
        'authentication.userId': _merchantId,
        'authentication.password': _apiKey,
        'authentication.entityId': _merchantId,
        'amount': request.amount.toString(),
        'currency': request.currency, // ✅ استخدام العملة من الطلب
        'paymentType': 'DB',
        'merchantTransactionId': request.invoiceNumber,
        'customer.email': request.customerEmail,
        'customer.givenName': request.customerName ?? '',
        'card.number': request.cardDetails?['number'],
        'card.holder': request.cardDetails?['holderName'],
        'card.expiryMonth': request.cardDetails?['expiryMonth'],
        'card.expiryYear': request.cardDetails?['expiryYear'],
        'card.cvv': request.cardDetails?['cvv'],
      };

      // إرسال الطلب إلى HyperPay
      final response = await http.post(
        Uri.parse('$_baseUrl/payments'),
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: paymentData,
      );

      final responseData = jsonDecode(response.body);

      if (response.statusCode == 200 &&
          responseData['result']['code'] == '000.100.110') {
        return PaymentResult(
          success: true,
          transactionId: responseData['id'],
          message: 'tr_local_23045d'.tr(),
          amount: request.amount,
          currency: request.currency,
          status: PaymentStatus.completed,
          rawResponse: responseData,
        );
      } else {
        return PaymentResult(
          success: false,
          message:
              'فشل الدفع: ${responseData['result']['description'] ?? 'خطأ غير معروف'}',
          amount: request.amount,
          currency: request.currency,
          status: PaymentStatus.failed,
          rawResponse: responseData,
        );
      }
    } catch (e) {
      return PaymentResult(
        success: false,
        message: 'خطأ في الاتصال: $e',
        amount: request.amount,
        currency: request.currency,
        status: PaymentStatus.failed,
      );
    }
  }

  @override
  Future<PaymentStatus> checkStatus(String transactionId) async {
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/payments/$transactionId'),
        headers: {
          'Authorization': 'Bearer $_apiKey',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final resultCode = data['result']['code'];

        if (resultCode == '000.100.110') {
          return PaymentStatus.completed;
        } else if (resultCode == '000.100.210') {
          return PaymentStatus.pending;
        } else if (resultCode == '000.100.310') {
          return PaymentStatus.failed;
        } else if (resultCode == '000.100.410') {
          return PaymentStatus.refunded;
        }
      }
      return PaymentStatus.pending;
    } catch (e) {
      debugPrint('❌ Error checking status: $e');
      return PaymentStatus.pending;
    }
  }

  @override
  Future<RefundResult> refundPayment(String transactionId, double amount,
      {String? reason}) async {
    try {
      final refundData = {
        'authentication.userId': _merchantId,
        'authentication.password': _apiKey,
        'authentication.entityId': _merchantId,
        'amount': amount.toString(),
        'currency': 'YER', // ✅ استخدام الريال اليمني كعملة افتراضية للاسترداد
        'paymentType': 'RF',
        'merchantTransactionId':
            'refund_${DateTime.now().millisecondsSinceEpoch}',
      };

      final response = await http.post(
        Uri.parse('$_baseUrl/payments/$transactionId'),
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: refundData,
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 &&
          data['result']['code'] == '000.100.110') {
        return RefundResult(
          success: true,
          refundId: data['id'],
          message: 'tr_local_3db132'.tr(),
          amount: amount,
          currency: 'YER',
        );
      } else {
        return RefundResult(
          success: false,
          message: 'فشل الاسترداد: ${data['result']['description']}',
          amount: amount,
          currency: 'YER',
        );
      }
    } catch (e) {
      return RefundResult(
        success: false,
        message: 'خطأ في الاسترداد: $e',
        amount: amount,
        currency: 'YER',
      );
    }
  }

  @override
  Future<void> handleWebhook(Map<String, dynamic> payload) async {
    try {
      final transactionId = payload['id'];
      final resultCode = payload['result']['code'];

      debugPrint('📨 HyperPay Webhook received: $transactionId - $resultCode');

      // تخزين في قاعدة البيانات أو معالجته
      await _storeWebhookData(payload);
    } catch (e) {
      debugPrint('❌ Error processing HyperPay webhook: $e');
      rethrow;
    }
  }

  Future<void> _storeWebhookData(Map<String, dynamic> data) async {
    // تخزين البيانات في SharedPreferences أو قاعدة بيانات
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'webhook_${DateTime.now().millisecondsSinceEpoch}', jsonEncode(data));
  }
}

// ==================== بوابة PayTabs ====================

class PayTabsGateway implements PaymentGateway {
  @override
  String get name => 'PayTabs';

  @override
  PaymentGatewayType get type => PaymentGatewayType.paytabs;

  @override
  bool get isConfigured => _serverKey != null && _clientKey != null;

  String? _serverKey;
  String? _clientKey;
  String? _profileId;
  bool _isTestMode = true;
  static const String _baseUrl = 'https://secure.paytabs.com/payment/request';

  @override
  Future<void> initialize(Map<String, dynamic> config) async {
    _serverKey = config['serverKey'];
    _clientKey = config['clientKey'];
    _profileId = config['profileId'];
    _isTestMode = config['testMode'] ?? true;

    debugPrint('✅ PayTabs initialized (${_isTestMode ? 'TEST' : 'LIVE'} mode)');
  }

  @override
  Future<PaymentResult> processPayment(PaymentRequest request) async {
    try {
      final paymentData = {
        'profile_id': _profileId,
        'tran_type': 'sale',
        'tran_class': 'ecom',
        'cart_id': request.invoiceNumber,
        'cart_description': 'Invoice #${request.invoiceNumber}',
        'cart_currency': request.currency, // ✅ استخدام العملة من الطلب
        'cart_amount': request.amount.toString(),
        'paypage_lang': 'ar',
        'callback': request.returnUrl ?? '',
        'return': request.returnUrl ?? '',
        'customer_email': request.customerEmail,
        'customer_name': request.customerName ?? '',
        'customer_phone': request.customerPhone ?? '',
        'tokenise': '0',
      };

      // إضافة تفاصيل البطاقة إذا وجدت
      if (request.cardDetails != null) {
        paymentData.addAll({
          'card_number': request.cardDetails!['number'],
          'card_holder_name': request.cardDetails!['holderName'],
          'card_expiry_month': request.cardDetails!['expiryMonth'],
          'card_expiry_year': request.cardDetails!['expiryYear'],
          'card_cvv': request.cardDetails!['cvv'],
        });
      }

      final response = await http.post(
        Uri.parse(_baseUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': _serverKey!,
        },
        body: jsonEncode(paymentData),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['response_code'] == '100') {
        return PaymentResult(
          success: true,
          transactionId: data['tran_ref'],
          message: 'tr_local_23045d'.tr(),
          amount: request.amount,
          currency: request.currency,
          status: PaymentStatus.completed,
          rawResponse: data,
        );
      } else {
        return PaymentResult(
          success: false,
          message: 'فشل الدفع: ${data['result'] ?? 'خطأ غير معروف'}',
          amount: request.amount,
          currency: request.currency,
          status: PaymentStatus.failed,
          rawResponse: data,
        );
      }
    } catch (e) {
      return PaymentResult(
        success: false,
        message: 'خطأ في الاتصال: $e',
        amount: request.amount,
        currency: request.currency,
        status: PaymentStatus.failed,
      );
    }
  }

  @override
  Future<PaymentStatus> checkStatus(String transactionId) async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/query'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': _serverKey!,
        },
        body: jsonEncode({
          'tran_ref': transactionId,
          'profile_id': _profileId,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final status = data['payment_result']['response_status'];

        if (status == 'A') return PaymentStatus.completed;
        if (status == 'P') return PaymentStatus.pending;
        if (status == 'D') return PaymentStatus.failed;
      }
      return PaymentStatus.pending;
    } catch (e) {
      return PaymentStatus.pending;
    }
  }

  @override
  Future<RefundResult> refundPayment(String transactionId, double amount,
      {String? reason}) async {
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/refund'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': _serverKey!,
        },
        body: jsonEncode({
          'tran_ref': transactionId,
          'refund_amount': amount.toString(),
          'refund_reason': reason ?? 'tr_local_7e2df3'.tr(),
          'profile_id': _profileId,
        }),
      );

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['response_code'] == '100') {
        return RefundResult(
          success: true,
          refundId: data['refund_ref'],
          message: 'tr_local_c7664f'.tr(),
          amount: amount,
          currency: 'YER', // ✅ استخدام الريال اليمني كعملة افتراضية
        );
      } else {
        return RefundResult(
          success: false,
          message: 'فشل الاسترداد: ${data['result']}',
          amount: amount,
          currency: 'YER',
        );
      }
    } catch (e) {
      return RefundResult(
        success: false,
        message: 'خطأ في الاسترداد: $e',
        amount: amount,
        currency: 'YER',
      );
    }
  }

  @override
  Future<void> handleWebhook(Map<String, dynamic> payload) async {
    try {
      final tranRef = payload['tran_ref'];
      final status = payload['payment_result']['response_status'];

      debugPrint('📨 PayTabs Webhook received: $tranRef - $status');
      await _storeWebhookData(payload);
    } catch (e) {
      debugPrint('❌ Error processing PayTabs webhook: $e');
      rethrow;
    }
  }

  Future<void> _storeWebhookData(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'paytabs_webhook_${DateTime.now().millisecondsSinceEpoch}',
        jsonEncode(data));
  }
}

// ==================== بوابة Tabby (الدفع بالتقسيط) ====================

class TabbyGateway implements PaymentGateway {
  @override
  String get name => 'Tabby';

  @override
  PaymentGatewayType get type => PaymentGatewayType.tabby;

  @override
  bool get isConfigured => _apiKey != null && _merchantId != null;

  String? _apiKey;
  String? _merchantId;
  bool _isTestMode = true;

  @override
  Future<void> initialize(Map<String, dynamic> config) async {
    _apiKey = config['apiKey'];
    _merchantId = config['merchantId'];
    _isTestMode = config['testMode'] ?? true;
    debugPrint('✅ Tabby initialized (${_isTestMode ? 'TEST' : 'LIVE'} mode)');
  }

  @override
  Future<PaymentResult> processPayment(PaymentRequest request) async {
    try {
      // تحضير بيانات Tabby
      final paymentData = {
        'amount': request.amount,
        'currency': request.currency, // ✅ استخدام العملة من الطلب
        'merchant_id': _merchantId,
        'merchant_url': 'https://example.com',
        'customer': {
          'email': request.customerEmail,
          'name': request.customerName ?? '',
          'phone': request.customerPhone ?? '',
        },
        'order': {
          'id': request.invoiceNumber,
          'items': request.items
                  ?.map((item) => {
                        'name': item.name,
                        'quantity': item.quantity,
                        'price': item.price,
                      })
                  .toList() ??
              [],
        },
      };

      // محاكاة طلب Tabby
      await Future.delayed(const Duration(seconds: 1));

      return PaymentResult(
        success: true,
        transactionId: 'tabby_${DateTime.now().millisecondsSinceEpoch}',
        message: 'tr_local_4d04af'.tr(),
        amount: request.amount,
        currency: request.currency,
        status: PaymentStatus.processing,
        rawResponse: paymentData,
      );
    } catch (e) {
      return PaymentResult(
        success: false,
        message: 'فشل إنشاء جلسة Tabby: $e',
        amount: request.amount,
        currency: request.currency,
        status: PaymentStatus.failed,
      );
    }
  }

  @override
  Future<PaymentStatus> checkStatus(String transactionId) async {
    // محاكاة التحقق
    await Future.delayed(const Duration(seconds: 1));
    return PaymentStatus.completed;
  }

  @override
  Future<RefundResult> refundPayment(String transactionId, double amount,
      {String? reason}) async {
    return RefundResult(
      success: true,
      refundId: 'ref_${DateTime.now().millisecondsSinceEpoch}',
      message: 'tr_local_3db132'.tr(),
      amount: amount,
      currency: 'YER',
    );
  }

  @override
  Future<void> handleWebhook(Map<String, dynamic> payload) async {
    debugPrint('📨 Tabby Webhook received: ${payload['id']}');
  }
}

// ==================== مدير بوابات الدفع ====================

class PaymentGatewayManager {
  static final PaymentGatewayManager _instance =
      PaymentGatewayManager._internal();
  static PaymentGatewayManager get instance => _instance;

  final Map<PaymentGatewayType, PaymentGateway> _gateways = {};
  final Map<PaymentGatewayType, Map<String, dynamic>> _configs = {};

  PaymentGatewayManager._internal();

  /// ✅ تسجيل بوابة دفع جديدة
  void registerGateway(PaymentGateway gateway, Map<String, dynamic> config) {
    _configs[gateway.type] = config;
    _gateways[gateway.type] = gateway;
    gateway.initialize(config);
    debugPrint('✅ Gateway registered: ${gateway.name}');
  }

  /// ✅ الحصول على بوابة دفع
  PaymentGateway? getGateway(PaymentGatewayType type) {
    return _gateways[type];
  }

  /// ✅ معالجة الدفع عبر بوابة محددة
  Future<PaymentResult> processPayment(
    PaymentGatewayType type,
    PaymentRequest request,
  ) async {
    final gateway = _gateways[type];
    if (gateway == null) {
      return PaymentResult(
        success: false,
        message: 'tr_local_67d525'.tr(),
        amount: request.amount,
        currency: request.currency,
        status: PaymentStatus.failed,
      );
    }

    if (!gateway.isConfigured) {
      return PaymentResult(
        success: false,
        message: 'tr_local_eecc18'.tr(),
        amount: request.amount,
        currency: request.currency,
        status: PaymentStatus.failed,
      );
    }

    try {
      return await gateway.processPayment(request);
    } catch (e) {
      return PaymentResult(
        success: false,
        message: 'خطأ في معالجة الدفع: $e',
        amount: request.amount,
        currency: request.currency,
        status: PaymentStatus.failed,
      );
    }
  }

  /// ✅ تهيئة البوابات من ملف الإعدادات
  Future<void> initializeFromConfig(Map<String, dynamic> config) async {
    if (config['hyperpay'] != null) {
      final hyperPay = HyperPayGateway();
      registerGateway(hyperPay, config['hyperpay']);
    }

    if (config['paytabs'] != null) {
      final payTabs = PayTabsGateway();
      registerGateway(payTabs, config['paytabs']);
    }

    if (config['tabby'] != null) {
      final tabby = TabbyGateway();
      registerGateway(tabby, config['tabby']);
    }

    // إضافة بوابات أخرى هنا...

    debugPrint('✅ All gateways initialized');
  }

  /// ✅ تحديث إعدادات بوابة
  Future<void> updateGatewayConfig(
      PaymentGatewayType type, Map<String, dynamic> config) async {
    final gateway = _gateways[type];
    if (gateway != null) {
      await gateway.initialize(config);
      _configs[type] = config;
      debugPrint('✅ Gateway ${gateway.name} updated');
    }
  }
}

// ==================== فئة PaymentGatewayService المعدلة ====================

class PaymentGatewayService {
  static final PaymentGatewayService _instance =
      PaymentGatewayService._internal();
  static PaymentGatewayService get instance => _instance;

  final PaymentGatewayManager _manager = PaymentGatewayManager.instance;

  PaymentGatewayService._internal();

  /// ✅ تهيئة الخدمة
  Future<void> init() async {
    debugPrint('💳 Payment Gateway Service initialized');

    // تحميل الإعدادات من SharedPreferences أو ملف
    await _loadConfiguration();
  }

  Future<void> _loadConfiguration() async {
    final prefs = await SharedPreferences.getInstance();

    // تحميل إعدادات HyperPay
    final hyperPayConfig = {
      'apiKey': prefs.getString('hyperpay_api_key') ?? 'test_api_key',
      'merchantId': prefs.getString('hyperpay_merchant_id') ?? 'test_merchant',
      'testMode': prefs.getBool('hyperpay_test_mode') ?? true,
    };

    // تحميل إعدادات PayTabs
    final payTabsConfig = {
      'serverKey': prefs.getString('paytabs_server_key') ?? 'test_server_key',
      'clientKey': prefs.getString('paytabs_client_key') ?? 'test_client_key',
      'profileId': prefs.getString('paytabs_profile_id') ?? 'test_profile',
      'testMode': prefs.getBool('paytabs_test_mode') ?? true,
    };

    // تحميل إعدادات Tabby
    final tabbyConfig = {
      'apiKey': prefs.getString('tabby_api_key') ?? 'test_api_key',
      'merchantId': prefs.getString('tabby_merchant_id') ?? 'test_merchant',
      'testMode': prefs.getBool('tabby_test_mode') ?? true,
    };

    // تهيئة البوابات
    await _manager.initializeFromConfig({
      'hyperpay': hyperPayConfig,
      'paytabs': payTabsConfig,
      'tabby': tabbyConfig,
    });
  }

  /// ✅ حفظ إعدادات البوابة
  Future<void> saveGatewayConfig(
      PaymentGatewayType type, Map<String, dynamic> config) async {
    final prefs = await SharedPreferences.getInstance();

    switch (type) {
      case PaymentGatewayType.hyperpay:
        await prefs.setString('hyperpay_api_key', config['apiKey'] ?? '');
        await prefs.setString(
            'hyperpay_merchant_id', config['merchantId'] ?? '');
        await prefs.setBool('hyperpay_test_mode', config['testMode'] ?? true);
        break;
      case PaymentGatewayType.paytabs:
        await prefs.setString('paytabs_server_key', config['serverKey'] ?? '');
        await prefs.setString('paytabs_client_key', config['clientKey'] ?? '');
        await prefs.setString('paytabs_profile_id', config['profileId'] ?? '');
        await prefs.setBool('paytabs_test_mode', config['testMode'] ?? true);
        break;
      case PaymentGatewayType.tabby:
        await prefs.setString('tabby_api_key', config['apiKey'] ?? '');
        await prefs.setString('tabby_merchant_id', config['merchantId'] ?? '');
        await prefs.setBool('tabby_test_mode', config['testMode'] ?? true);
        break;
      default:
        break;
    }

    await _manager.updateGatewayConfig(type, config);
  }

  /// ✅ معالجة دفعة عبر بطاقة ائتمان
  Future<PaymentResult> processCreditCardPayment({
    required double amount,
    required String cardNumber,
    required String cardHolderName,
    required String expiryMonth,
    required String expiryYear,
    required String cvv,
    required String invoiceNumber,
    required String customerEmail,
    String? currency, // ✅ يمكن تحديد العملة أو تركها للافتراضية
    PaymentGatewayType? gatewayType,
  }) async {
    final type = gatewayType ?? PaymentGatewayType.hyperpay;

    final request = PaymentRequest(
      amount: amount,
      currency: currency ?? 'YER', // ✅ العملة الافتراضية الريال اليمني
      invoiceNumber: invoiceNumber,
      customerEmail: customerEmail,
      cardDetails: {
        'number': cardNumber,
        'holderName': cardHolderName,
        'expiryMonth': expiryMonth,
        'expiryYear': expiryYear,
        'cvv': cvv,
      },
    );

    return await _manager.processPayment(type, request);
  }

  /// ✅ معالجة دفعة عبر PayPal
  Future<PaymentResult> processPayPalPayment({
    required double amount,
    required String email,
    required String invoiceNumber,
    String? currency,
  }) async {
    // PayPal سيتم إضافته لاحقاً
    return PaymentResult(
      success: false,
      message: 'tr_local_afd0ff'.tr(),
      amount: amount,
      currency: currency ?? 'YER',
      status: PaymentStatus.failed,
    );
  }

  /// ✅ معالجة دفعة عبر STC Pay
  Future<PaymentResult> processStcPayPayment({
    required double amount,
    required String phoneNumber,
    required String invoiceNumber,
    String? currency,
  }) async {
    // STC Pay سيتم إضافته لاحقاً
    return PaymentResult(
      success: false,
      message: 'tr_local_494bbb'.tr(),
      amount: amount,
      currency: currency ?? 'YER',
      status: PaymentStatus.failed,
    );
  }

  /// ✅ معالجة دفعة عبر Tabby (الدفع بالتقسيط)
  Future<PaymentResult> processTabbyPayment({
    required double amount,
    required String invoiceNumber,
    required String customerName,
    required String customerEmail,
    required String customerPhone,
    required List<CartItem> items,
    String? currency,
  }) async {
    final request = PaymentRequest(
      amount: amount,
      currency: currency ?? 'YER',
      invoiceNumber: invoiceNumber,
      customerEmail: customerEmail,
      customerName: customerName,
      customerPhone: customerPhone,
      items: items,
    );

    return await _manager.processPayment(PaymentGatewayType.tabby, request);
  }

  /// ✅ استرداد دفعة
  Future<RefundResult> refundPayment({
    required String transactionId,
    required double amount,
    required String reason,
    PaymentGatewayType? gatewayType,
    String? currency,
  }) async {
    final type = gatewayType ?? PaymentGatewayType.hyperpay;
    final gateway = _manager.getGateway(type);

    if (gateway == null) {
      return RefundResult(
        success: false,
        message: 'tr_local_67d525'.tr(),
        amount: amount,
        currency: currency ?? 'YER',
      );
    }

    return await gateway.refundPayment(transactionId, amount, reason: reason);
  }

  /// ✅ التحقق من حالة الدفع
  Future<PaymentStatusResult> checkPaymentStatus(
    String transactionId,
    PaymentGatewayType? gatewayType,
  ) async {
    final type = gatewayType ?? PaymentGatewayType.hyperpay;
    final gateway = _manager.getGateway(type);

    if (gateway == null) {
      return PaymentStatusResult(
        status: 'failed',
        message: 'tr_local_67d525'.tr(),
      );
    }

    try {
      final status = await gateway.checkStatus(transactionId);
      return PaymentStatusResult(
        status: status.toString().split('.').last,
        message: 'tr_local_787108'.tr(),
      );
    } catch (e) {
      return PaymentStatusResult(
        status: 'failed',
        message: 'فشل التحقق: $e',
      );
    }
  }

  /// ✅ معالجة Webhook
  Future<WebhookResult> handleWebhook(
    Map<String, dynamic> payload,
    PaymentGatewayType? gatewayType,
  ) async {
    try {
      final type = gatewayType ?? PaymentGatewayType.hyperpay;
      final gateway = _manager.getGateway(type);

      if (gateway == null) {
        return WebhookResult(
          success: false,
          message: 'tr_local_67d525'.tr(),
        );
      }

      await gateway.handleWebhook(payload);

      return WebhookResult(
        success: true,
        message: 'tr_local_54dace'.tr(),
      );
    } catch (e) {
      return WebhookResult(
        success: false,
        message: 'فشل معالجة Webhook: $e',
      );
    }
  }

  /// ✅ الحصول على قائمة البوابات المتاحة
  List<PaymentGatewayType> getAvailableGateways() {
    return _manager._gateways.keys.toList();
  }

  /// ✅ الحصول على قائمة العملات المدعومة
  List<String> getSupportedCurrencies() {
    return ['YER', 'SAR', 'USD', 'AED', 'EUR']; // ✅ الريال اليمني أولاً
  }
}

// ==================== النماذج المحسنة ====================

class PaymentResult {
  final bool success;
  final String? transactionId;
  final String message;
  final double amount;
  final String currency; // ✅ إضافة العملة
  final PaymentStatus status;
  final Map<String, dynamic>? rawResponse;

  PaymentResult({
    required this.success,
    this.transactionId,
    required this.message,
    required this.amount,
    this.currency = 'YER', // ✅ العملة الافتراضية
    this.status = PaymentStatus.pending,
    this.rawResponse,
  });
}

class RefundResult {
  final bool success;
  final String? refundId;
  final String message;
  final double amount;
  final String currency; // ✅ إضافة العملة

  RefundResult({
    required this.success,
    this.refundId,
    required this.message,
    required this.amount,
    this.currency = 'YER', // ✅ العملة الافتراضية
  });
}

class PaymentStatusResult {
  final String status;
  final String message;

  PaymentStatusResult({
    required this.status,
    required this.message,
  });
}

class WebhookResult {
  final bool success;
  final String message;

  WebhookResult({
    required this.success,
    required this.message,
  });
}

class CartItem {
  final String name;
  final int quantity;
  final double price;

  CartItem({
    required this.name,
    required this.quantity,
    required this.price,
  });

  double get total => quantity * price;

  Map<String, dynamic> toJson() => {
        'name': name,
        'quantity': quantity,
        'price': price,
        'total': total,
      };
}

// ==================== مثال الاستخدام ====================

class PaymentExample extends StatelessWidget {
  const PaymentExample({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('lbl_مثال_الدفع_الريال_اليمني'.tr())),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ElevatedButton(
              onPressed: () => _processPayment(context),
              child: Text('lbl_دفع_10000_ريال_يمني'.tr()),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: () => _processTabbyPayment(context),
              child: Text('lbl_دفع_بالتقسيط_عبر_tabby'.tr()),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => _checkStatus(context),
              child: Text('lbl_التحقق_من_حالة_الدفع'.tr()),
            ),
          ],
        ),
      ),
    );
  }

  void _processPayment(BuildContext context) async {
    final service = PaymentGatewayService.instance;

    final result = await service.processCreditCardPayment(
      amount: 10000.0, // ✅ ريال يمني
      cardNumber: '4111111111111111',
      cardHolderName: 'Test User',
      expiryMonth: '12',
      expiryYear: '2026',
      cvv: '123',
      invoiceNumber: 'INV-001',
      customerEmail: 'test@example.com',
      currency: 'YER', // ✅ تحديد العملة
      gatewayType: PaymentGatewayType.hyperpay,
    );

    if (result.success) {
      debugPrint(
          '✅ Payment successful: ${result.transactionId} - ${result.amount} ${result.currency}');
      // عرض رسالة نجاح للمستخدم
    } else {
      debugPrint('❌ Payment failed: ${result.message}');
      // عرض رسالة خطأ للمستخدم
    }
  }

  void _processTabbyPayment(BuildContext context) async {
    final service = PaymentGatewayService.instance;

    final result = await service.processTabbyPayment(
      amount: 15000.0,
      invoiceNumber: 'INV-002',
      customerName: 'tr_local_dd0875'.tr(),
      customerEmail: 'ahmed@example.com',
      customerPhone: '777777777',
      currency: 'YER',
      items: [
        CartItem(name: 'tr_local_b8288a'.tr(), quantity: 2, price: 5000.0),
        CartItem(name: 'tr_local_cab0dd'.tr(), quantity: 1, price: 5000.0),
      ],
    );

    if (result.success) {
      debugPrint('✅ Tabby session created: ${result.transactionId}');
    } else {
      debugPrint('❌ Tabby failed: ${result.message}');
    }
  }

  void _checkStatus(BuildContext context) async {
    final service = PaymentGatewayService.instance;

    final result = await service.checkPaymentStatus(
      'txn_123456',
      PaymentGatewayType.hyperpay,
    );

    debugPrint('Status: ${result.status} - ${result.message}');
  }
}
