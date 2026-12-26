// lib/ai/ai.dart

// ============================================================
// 📦 تصدير جميع ملفات الذكاء الاصطناعي
// ============================================================

// النماذج
export 'models/ai_capability.dart';
export 'models/ai_parameter.dart';
export 'models/ai_response.dart';

// القدرات
export 'capabilities/party_capabilities.dart';
export 'capabilities/product_capabilities.dart';
export 'capabilities/sales_capabilities.dart';
export 'capabilities/purchase_capabilities.dart';
export 'capabilities/sales_return_capabilities.dart';
export 'capabilities/purchase_return_capabilities.dart';
export 'capabilities/voucher_capabilities.dart';
export 'capabilities/payment_capabilities.dart';
export 'capabilities/pos_capabilities.dart';
export 'capabilities/accounting_capabilities.dart';

// السجل والمحرك
export 'registry/command_registry.dart';
export 'engine/command_engine.dart';

// الواجهة والتعليمات
export 'interface/ai_interface.dart';
//export 'prompts/system_prompt.dart';

// الـ Adapters
export 'adapters/party_adapter.dart';
export 'adapters/product_adapter.dart';
export 'adapters/sales_adapter.dart';
export 'adapters/purchase_adapter.dart';
export 'adapters/sales_return_adapter.dart';
export 'adapters/purchase_return_adapter.dart';
export 'adapters/voucher_adapter.dart';
export 'adapters/payment_adapter.dart';
export 'adapters/pos_adapter.dart';
export 'adapters/accounting_adapter.dart';
