// lib/ai/adapters/party_adapter.dart

import '../utils/party_resolver.dart';
import '../../services/party_service.dart';
import '../../services/currency_service.dart';
import '../../models/party_model.dart';

import 'package:easy_localization/easy_localization.dart';
/// ربط الذكاء الاصطناعي بخدمة الجهات
class PartyAdapter {
  final PartyService _partyService;

  PartyAdapter({
    PartyService? partyService,
    CurrencyService? currencyService,
  })  : _partyService = partyService ?? PartyService();

  // ============================================================
  // 🔍 جلب الجهات
  // ============================================================
  Future<Map<String, dynamic>> getParties(Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String;
      final search = params['search'] as String?;
      final role = params['role'] as String?;
      final limit = params['limit'] as int? ?? 50;
      final onlyActive = params['onlyActive'] as bool? ?? true;

      List<PartyModel> parties;

      if (search != null && search.isNotEmpty) {
        parties = await _partyService.searchParties(
          companyId,
          search,
          role: role,
        );
      } else if (role != null) {
        switch (role) {
          case 'customer':
            parties = await _partyService.getCustomers(companyId);
            break;
          case 'supplier':
            parties = await _partyService.getSuppliers(companyId);
            break;
          case 'employee':
            parties = await _partyService.getEmployees(companyId);
            break;
          default:
            parties = await _partyService.getPartiesForSales(companyId);
        }
      } else {
        parties = await _partyService.getPartiesForSales(companyId);
      }

      // تطبيق التصفية حسب النشاط
      if (onlyActive) {
        parties = parties.where((p) => p.isActive).toList();
      }

      // تطبيق الحد
      if (parties.length > limit) {
        parties = parties.take(limit).toList();
      }

      return {
        'success': true,
        'message': '✅ تم جلب ${parties.length} جهة',
        'data': {
          'count': parties.length,
          'parties': parties
              .map((p) => {
                    'id': p.id,
                    'code': p.code,
                    'name': p.displayName,
                    'fullName': p.fullName,
                    'roles': p.roles,
                    'type': p.typeDisplayAr,
                    'isCustomer': p.isCustomer,
                    'isSupplier': p.isSupplier,
                    'isEmployee': p.isEmployee,
                    'email': p.email,
                    'phone': p.phone ?? p.mobile,
                    'companyName': p.companyName,
                    'taxNumber': p.taxNumber,
                    'preferredCurrency': p.preferredCurrency,
                    'creditLimit': p.creditLimit,
                    'creditDays': p.creditDays,
                    'isActive': p.isActive,
                    'address': p.fullAddress,
                  })
              .toList(),
        },
        'command': 'get_parties',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب الجهات: $e',
      };
    }
  }

  // ============================================================
  // 🆕 إنشاء جهة جديدة
  // ============================================================
  Future<Map<String, dynamic>> createParty(Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String;
      final name = params['name'] as String;
      final role = params['role'] as String? ?? 'customer';
      final requestedRoles = params['roles'] is List
          ? (params['roles'] as List)
              .map((value) => value.toString().trim().toLowerCase())
              .where((value) => value.isNotEmpty)
              .toSet()
              .toList()
          : <String>[role.trim().toLowerCase()];
      const allowedRoles = {'customer', 'supplier', 'employee'};
      if (requestedRoles.isEmpty ||
          requestedRoles.any((value) => !allowedRoles.contains(value))) {
        return {
          'success': false,
          'message': 'الأدوار غير صالحة. الأدوار المدعومة: customer, supplier, employee.',
        };
      }
      final partyType = requestedRoles.length > 1 ? 'all' : requestedRoles.first;

      // توليد كود تلقائي
      final code = await _generatePartyCode(companyId, role);

      final party = PartyModel(
        companyId: companyId,
        partyType: partyType,
        roles: requestedRoles,
        code: code,
        firstName: name,
        fullName: name,
        email: params['email'] as String?,
        phone: params['phone'] as String?,
        mobile: params['mobile'] as String?,
        companyName: params['companyName'] as String?,
        taxNumber: params['taxNumber'] as String?,
        vatNumber: params['vatNumber'] as String?,
        address: params['address'] as String?,
        city: params['city'] as String?,
        country: params['country'] as String?,
        preferredCurrencyCode: params['preferredCurrency'] as String?,
        creditLimit: (params['creditLimit'] as num?)?.toDouble(),
        creditDays: params['creditDays'] as int? ?? 30,
        isActive: true,
        notes: params['notes'] as String?,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      final created = await _partyService.createParty(party);

      if (created == null) {
        return {
          'success': false,
          'message': 'tr_local_c97f43'.tr(),
        };
      }

      // Provision both subledger accounts when the same party has both roles.
      if (created.isCustomer) {
        final account = await _partyService.createCustomerAccount(created);
        if (account == null) {
          throw StateError('تعذر إنشاء حساب العميل للجهة.');
        }
      }
      if (created.isSupplier) {
        final account = await _partyService.createSupplierAccount(created);
        if (account == null) {
          throw StateError('تعذر إنشاء حساب المورد للجهة.');
        }
      }

      return {
        'success': true,
        'message': 'tr_local_293c31'.tr(),
        'data': {
          'id': created.id,
          'code': created.code,
          'name': created.displayName,
          'roles': created.roles,
          'preferredCurrency': created.preferredCurrency,
        },
        'command': 'create_party',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في إنشاء الجهة: $e',
      };
    }
  }

  // ============================================================
  // 🔍 البحث عن جهة محددة
  // ============================================================
  Future<Map<String, dynamic>> findParty(Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String;
      final query = params['query'] as String;
      final role = params['role'] as String?;
      final targetCurrency = params['currency'] as String?;

      final resolution = await AIPartyResolver.resolve(
        service: _partyService,
        companyId: companyId,
        query: query,
        entityLabel: role == 'supplier'
            ? 'المورد'
            : role == 'customer'
                ? 'العميل'
                : 'الجهة',
        role: role,
      );

      if (!resolution.success) {
        return {
          'success': false,
          'message': resolution.error,
          'data': {'candidates': resolution.candidates},
        };
      }

      final party = resolution.party!;

      // Resolve the balance by the requested transaction role, not by
      // whichever role happens to be checked first on a multi-role party.
      Map<String, dynamic>? balanceData;
      final resolvedRole = role ??
          (party.isCustomer && !party.isSupplier
              ? 'customer'
              : party.isSupplier && !party.isCustomer
                  ? 'supplier'
                  : null);
      if (resolvedRole == 'customer' && party.isCustomer) {
        balanceData = await _partyService.getCustomerBalanceWithCurrency(
          party.id!,
          targetCurrencyCode: targetCurrency,
        );
      } else if (resolvedRole == 'supplier' && party.isSupplier) {
        balanceData = await _partyService.getSupplierBalanceWithCurrency(
          party.id!,
          targetCurrencyCode: targetCurrency,
        );
      } else if (resolvedRole == null &&
          party.isCustomer &&
          party.isSupplier) {
        return {
          'success': false,
          'message': 'الجهة تحمل دور العميل والمورد؛ حدد الدور المطلوب لعرض رصيده.',
          'data': {'id': party.id, 'roles': party.roles},
        };
      }

      return {
        'success': true,
        'message': 'tr_local_1ee3cf'.tr(),
        'data': {
          'id': party.id,
          'code': party.code,
          'name': party.displayName,
          'fullName': party.fullName,
          'roles': party.roles,
          'type': party.typeDisplayAr,
          'email': party.email,
          'phone': party.phone ?? party.mobile,
          'companyName': party.companyName,
          'taxNumber': party.taxNumber,
          'preferredCurrency': party.preferredCurrency,
          'creditLimit': party.creditLimit,
          'creditDays': party.creditDays,
          'address': party.fullAddress,
          'balance': balanceData?['formattedBalance'] ?? '0.00',
          'balanceRaw': balanceData?['balance'] ?? 0,
          'currency': balanceData?['currencyCode'] ?? party.preferredCurrency,
        },
        'command': 'find_party',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في البحث: $e',
      };
    }
  }

  // ============================================================
  // 💰 أرصدة الجهات
  // ============================================================
  Future<Map<String, dynamic>> getPartyBalances(
      Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String;
      final role = params['role'] as String?;
      final targetCurrency = params['currency'] as String?;
      final partyId = params['partyId'] as String?;

      List<Map<String, dynamic>> balances = [];

      // إذا تم تحديد جهة محددة
      if (partyId != null && partyId.isNotEmpty) {
        final party = await _partyService.getPartyById(partyId);
        if (party == null) {
          return {
            'success': false,
            'message': 'tr_local_000ce2'.tr(),
          };
        }

        Map<String, dynamic>? balanceData;
        final resolvedRole = role ??
            (party.isCustomer && !party.isSupplier
                ? 'customer'
                : party.isSupplier && !party.isCustomer
                    ? 'supplier'
                    : null);
        if (resolvedRole == 'customer' && party.isCustomer) {
          balanceData = await _partyService.getCustomerBalanceWithCurrency(
            partyId,
            targetCurrencyCode: targetCurrency,
          );
        } else if (resolvedRole == 'supplier' && party.isSupplier) {
          balanceData = await _partyService.getSupplierBalanceWithCurrency(
            partyId,
            targetCurrencyCode: targetCurrency,
          );
        } else if (resolvedRole == null &&
            party.isCustomer &&
            party.isSupplier) {
          return {
            'success': false,
            'message': 'الجهة متعددة الأدوار؛ حدد role = customer أو supplier لقراءة الرصيد الصحيح.',
            'data': {'id': party.id, 'roles': party.roles},
          };
        } else {
          return {
            'success': false,
            'message': 'الجهة لا تحمل الدور المطلوب لقراءة هذا الرصيد.',
          };
        }

        if (balanceData != null) {
          balances = [balanceData];
        }
      } else {
        // جلب جميع الأرصدة
        if (role == 'customer' || role == null) {
          final customerBalances = await _partyService.getCustomersWithBalance(
            companyId,
            targetCurrencyCode: targetCurrency,
          );
          balances.addAll(customerBalances);
        }

        if (role == 'supplier' || role == null) {
          final supplierBalances = await _partyService.getSuppliersWithBalance(
            companyId,
            targetCurrencyCode: targetCurrency,
          );
          balances.addAll(supplierBalances);
        }
      }

      // ✅ تصحيح الشروط - استخدام متغيرات منفصلة
      double totalDebt = 0;
      double totalCredit = 0;

      for (final b in balances) {
        final balanceValue = (b['balance'] as double?) ?? 0;
        if (balanceValue > 0) {
          totalDebt += balanceValue;
        } else if (balanceValue < 0) {
          totalCredit += balanceValue.abs();
        }
      }

      return {
        'success': true,
        'message': 'tr_local_bcc74d'.tr(),
        'data': {
          'count': balances.length,
          'totalDebt': totalDebt,
          'totalCredit': totalCredit,
          'netPosition': totalDebt - totalCredit,
          'currency': targetCurrency ?? 'YER',
          'balances': balances
              .map((b) => {
                    'partyId': b['partyId'],
                    'name': b['partyName'],
                    'code': b['partyCode'] ?? '',
                    'role': b['partyType'] ?? '',
                    'balance': b['balance'],
                    'formattedBalance': b['formattedBalance'],
                    'currency': b['currencyCode'],
                    'type': (b['balance'] ?? 0) > 0 ? 'مدين' : 'دائن',
                  })
              .toList(),
        },
        'command': 'get_party_balances',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب الأرصدة: $e',
      };
    }
  }

  // ============================================================
  // 📊 إحصائيات الجهات
  // ============================================================
  Future<Map<String, dynamic>> getPartyStats(
      Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String;
      final stats = await _partyService.getPartyStats(companyId);

      return {
        'success': true,
        'message': 'tr_local_9cc44c'.tr(),
        'data': stats,
        'command': 'get_party_stats',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب الإحصائيات: $e',
      };
    }
  }

  // ============================================================
  // 📊 إحصائيات العملاء والموردين مع الأرصدة
  // ============================================================
  Future<Map<String, dynamic>> getCustomerSupplierStats(
      Map<String, dynamic> params) async {
    try {
      final companyId = params['companyId'] as String;
      final targetCurrency = params['currency'] as String?;

      final stats = await _partyService.getCustomerSupplierStatsWithCurrency(
        companyId,
        targetCurrencyCode: targetCurrency,
      );

      return {
        'success': true,
        'message': 'tr_local_c0eac3'.tr(),
        'data': stats,
        'command': 'get_customer_supplier_stats',
      };
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في جلب الإحصائيات: $e',
      };
    }
  }

  // ============================================================
  // 💰 تحديث العملة المفضلة
  // ============================================================
  Future<Map<String, dynamic>> updatePreferredCurrency(
      Map<String, dynamic> params) async {
    try {
      final partyId = params['partyId'] as String;
      final currencyCode = params['currencyCode'] as String;

      final success = await _partyService.updatePartyPreferredCurrency(
        partyId,
        currencyCode,
      );

      if (success) {
        return {
          'success': true,
          'message': '✅ تم تحديث العملة المفضلة إلى $currencyCode',
          'command': 'update_preferred_currency',
        };
      } else {
        return {
          'success': false,
          'message': 'tr_local_e92660'.tr(),
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تحديث العملة: $e',
      };
    }
  }

  // ============================================================
  // 🔄 تغيير حالة الجهة
  // ============================================================
  Future<Map<String, dynamic>> togglePartyStatus(
      Map<String, dynamic> params) async {
    try {
      final partyId = params['partyId'] as String;
      final isActive = params['isActive'] as bool;

      final updated = await _partyService.updateParty(partyId, {
        'is_active': isActive,
      });

      if (updated != null) {
        return {
          'success': true,
          'message': isActive ? '✅ تم تفعيل الجهة' : 'tr_local_2dab78'.tr(),
          'data': {
            'id': updated.id,
            'name': updated.displayName,
            'isActive': updated.isActive,
          },
          'command': 'toggle_party_status',
        };
      } else {
        return {
          'success': false,
          'message': 'tr_local_cb6e50'.tr(),
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تحديث الحالة: $e',
      };
    }
  }

  // ============================================================
  // 🔄 تحديث معلومات الجهة
  // ============================================================
  Future<Map<String, dynamic>> updateParty(Map<String, dynamic> params) async {
    try {
      final partyId = params['partyId'] as String;

      final data = <String, dynamic>{};
      if (params.containsKey('name')) data['full_name'] = params['name'];
      if (params.containsKey('phone')) data['phone'] = params['phone'];
      if (params.containsKey('email')) data['email'] = params['email'];
      if (params.containsKey('address')) data['address'] = params['address'];
      if (params.containsKey('companyName')) {
        data['company_name'] = params['companyName'];
      }
      if (params.containsKey('taxNumber')) {
        data['tax_number'] = params['taxNumber'];
      }

      if (data.isEmpty) {
        return {
          'success': false,
          'message': 'tr_local_7e9956'.tr(),
        };
      }

      final updated = await _partyService.updateParty(partyId, data);

      if (updated != null) {
        return {
          'success': true,
          'message': 'tr_local_288106'.tr(),
          'data': {
            'id': updated.id,
            'name': updated.displayName,
          },
          'command': 'update_party',
        };
      } else {
        return {
          'success': false,
          'message': 'tr_local_8aed45'.tr(),
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': '❌ خطأ في تحديث الجهة: $e',
      };
    }
  }

  // ============================================================
  // 🏭 دوال مساعدة
  // ============================================================
  Future<String> _generatePartyCode(String companyId, String role) async {
    final prefix = role == 'customer'
        ? 'CUST'
        : role == 'supplier'
            ? 'SUPP'
            : 'EMPL';

    // جلب آخر رقم مستخدم
    final parties = await _partyService.searchParties(
      companyId,
      '',
      role: role,
    );

    final count = parties.length + 1;
    return '$prefix-${count.toString().padLeft(5, '0')}';
  }
}
