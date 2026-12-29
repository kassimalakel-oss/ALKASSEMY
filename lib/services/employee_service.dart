// lib/services/employee_service.dart
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../data/offline/offline_cache_repository.dart';
import '../models/employee_model.dart';
import '../models/party_model.dart';
import 'accounting_service.dart';
import 'employee_advance_service.dart';
import 'employee_account_service.dart';
import 'party_service.dart';

import 'package:easy_localization/easy_localization.dart';

class EmployeeService extends ChangeNotifier {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final OfflineCacheRepository _offlineCache = OfflineCacheRepository();
  final AccountingService _accountingService = AccountingService();
  final EmployeeAdvanceService _advanceService = EmployeeAdvanceService();
  final EmployeeAccountService _accountService = EmployeeAccountService();
  final PartyService _partyService = PartyService();

  bool _isLoading = false;
  String? _error;

  bool get isLoading => _isLoading;
  String? get error => _error;

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  void _setError(String? error) {
    _error = error;
    if (error != null) debugPrint('❌ EmployeeService: $error');
    notifyListeners();
  }

// ============================================================
// 📋 جلب جميع الموظفين لشركة معينة
// ============================================================
  Future<List<EmployeeModel>> getEmployees(
    String companyId, {
    bool activeOnly = true,
    int? limit,
    int? offset,
  }) async {
    _setLoading(true);
    _error = null;
    notifyListeners();
    final cacheType =
        'employees_${activeOnly}_${offset ?? 0}_${limit?.toString() ?? 'all'}';

    try {
      dynamic query = _supabase
          .from(SupabaseConfig.tableEmployees)
          .select('*')
          .eq('company_id', companyId);
      if (activeOnly) query = query.eq('is_active', true);
      query = query.order('code');
      if (offset != null) {
        query = query.range(offset, offset + (limit ?? 50) - 1);
      } else if (limit != null) {
        query = query.limit(limit);
      }

      final response = await query;
      final employees = List<Map<String, dynamic>>.from(response ?? const []);

      final partyIds = employees
          .map((employee) => employee['party_id'] as String?)
          .where((id) => id != null && id.isNotEmpty)
          .cast<String>()
          .toList();

      final partiesMap = <String, Map<String, dynamic>>{};
      if (partyIds.isNotEmpty) {
        final partiesResponse = await _supabase
            .from('parties')
            .select('*')
            .inFilter('id', partyIds);
        for (final partyRow in partiesResponse) {
          final party = Map<String, dynamic>.from(partyRow);
          partiesMap[party['id'] as String] = party;
        }
      }

      for (final employee in employees) {
        final partyId = employee['party_id'] as String?;
        if (partyId != null && partiesMap.containsKey(partyId)) {
          employee['party'] = partiesMap[partyId];
        }
      }

      await _offlineCache.replaceScope(
        companyId: companyId,
        entityType: cacheType,
        records: employees.map((employee) => OfflineCacheRecord(
              companyId: companyId,
              branchId: '',
              entityType: cacheType,
              entityId: employee['id'].toString(),
              payload: employee,
              fetchedAt: DateTime.now().toUtc(),
            )),
      );
      await _offlineCache.putAll(
        employees.map((employee) => OfflineCacheRecord(
              companyId: companyId,
              branchId: '',
              entityType: 'employee_by_id',
              entityId: employee['id'].toString(),
              payload: employee,
              fetchedAt: DateTime.now().toUtc(),
            )),
      );
      _setLoading(false);
      return employees.map(EmployeeModel.fromJson).toList();
    } catch (e) {
      debugPrint('❌ getEmployees: $e');
      _setError(e.toString());
      final cached = await _offlineCache.getAll(
        companyId: companyId,
        entityType: cacheType,
      );
      _setLoading(false);
      return cached
          .map((record) => EmployeeModel.fromJson(record.payload))
          .toList();
    }
  }

  // ============================================================
  // 🔍 جلب موظف بالمعرف
  // ============================================================
  Future<EmployeeModel?> getEmployeeById(String id) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableEmployees)
          .select('*, party:parties(*)')
          .eq('id', id)
          .maybeSingle();
      if (response == null) return null;
      final row = Map<String, dynamic>.from(response);
      final companyId = row['company_id']?.toString();
      if (companyId != null && companyId.isNotEmpty) {
        await _offlineCache.put(OfflineCacheRecord(
          companyId: companyId,
          branchId: '',
          entityType: 'employee_by_id',
          entityId: id,
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        ));
      }
      return EmployeeModel.fromJson(row);
    } catch (e) {
      _setError(e.toString());
      final cached = await _offlineCache.getByEntityId(
        entityType: 'employee_by_id',
        entityId: id,
      );
      return cached == null ? null : EmployeeModel.fromJson(cached.payload);
    }
  }

  // ============================================================
  // 🔍 جلب موظف بـ party_id
  // ============================================================
  Future<EmployeeModel?> getEmployeeByPartyId(String partyId) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableEmployees)
          .select('*, party:parties(*)')
          .eq('party_id', partyId)
          .eq('is_active', true)
          .maybeSingle();
      if (response == null) return null;
      final row = Map<String, dynamic>.from(response);
      final companyId = row['company_id']?.toString();
      if (companyId != null && companyId.isNotEmpty) {
        await _offlineCache.put(OfflineCacheRecord(
          companyId: companyId,
          entityType: 'employee_by_party_id',
          entityId: partyId,
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        ));
      }
      return EmployeeModel.fromJson(row);
    } catch (e) {
      _setError(e.toString());
      final cached = await _offlineCache.getByEntityId(
        entityType: 'employee_by_party_id',
        entityId: partyId,
      );
      return cached == null ? null : EmployeeModel.fromJson(cached.payload);
    }
  }

  // ============================================================
  // 📧 جلب موظف بالبريد الإلكتروني
  // ============================================================
  Future<EmployeeModel?> getEmployeeByEmail(
      String companyId, String email) async {
    try {
      final party = await _supabase
          .from('parties')
          .select('id')
          .eq('company_id', companyId)
          .eq('email', email)
          .eq('is_active', true)
          .maybeSingle();

      if (party == null) return null;
      return await getEmployeeByPartyId(party['id']);
    } catch (e) {
      return null;
    }
  }

  // ============================================================
  // 👤 جلب موظف مرتبط بمستخدم معين
  // ============================================================
  Future<EmployeeModel?> getEmployeeByUserId(String userId) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableEmployees)
          .select('*, party:parties(*)')
          .eq('user_id', userId)
          .eq('is_active', true)
          .maybeSingle();
      if (response == null) return null;
      final row = Map<String, dynamic>.from(response);
      final companyId = row['company_id']?.toString();
      if (companyId != null && companyId.isNotEmpty) {
        await _offlineCache.put(OfflineCacheRecord(
          companyId: companyId,
          entityType: 'employee_by_user_id',
          entityId: userId,
          payload: row,
          fetchedAt: DateTime.now().toUtc(),
        ));
      }
      return EmployeeModel.fromJson(row);
    } catch (e) {
      final cached = await _offlineCache.getByEntityId(
        entityType: 'employee_by_user_id',
        entityId: userId,
      );
      return cached == null ? null : EmployeeModel.fromJson(cached.payload);
    }
  }

  // ============================================================
  // 🔗 جلب موظفين غير مرتبطين بأي حساب مستخدم
  // ============================================================
  Future<List<EmployeeModel>> getUnlinkedEmployees(String companyId) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableEmployees)
          .select('*, party:parties(*)')
          .eq('company_id', companyId)
          .filter('user_id', 'is', null)
          .eq('is_active', true)
          .order('code');

      final list = response as List;
      return list
          .map((json) => EmployeeModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      return [];
    }
  }

  // ============================================================
  // 🔢 إنشاء كود موظف تلقائي (تسلسلي)
  // ============================================================
  Future<String> generateEmployeeCode(String companyId) async {
    try {
      final response = await _supabase
          .from(SupabaseConfig.tableEmployees)
          .select('code')
          .eq('company_id', companyId)
          .order('code', ascending: false);

      final codes = (response as List).map((e) => e['code'] as String).toSet();

      if (codes.isEmpty) return '0001';

      int lastNumber = 0;
      for (var code in codes) {
        final match = RegExp(r'(\d+)').firstMatch(code);
        if (match != null) {
          final num = int.parse(match.group(1)!);
          if (num > lastNumber) lastNumber = num;
        }
      }

      int nextNumber = lastNumber + 1;
      String newCode = nextNumber.toString().padLeft(4, '0');
      while (codes.contains(newCode)) {
        nextNumber++;
        newCode = nextNumber.toString().padLeft(4, '0');
      }

      return newCode;
    } catch (e) {
      debugPrint('❌ generateEmployeeCode: $e');
      return DateTime.now().millisecondsSinceEpoch.toString().substring(5);
    }
  }

// ============================================================
// 🆕 إنشاء موظف جديد
// ============================================================
  Future<EmployeeModel?> createEmployee({
    required String companyId,
    PartyModel? partyData,
    String? existingPartyId,
    required EmployeeModel employeeData,
    required String createdBy,
  }) async {
    try {
      _setLoading(true);

      String code = employeeData.code;
      if (code.isEmpty) {
        code = await generateEmployeeCode(companyId);
      }

      int attempts = 0;
      while (attempts < 10) {
        final existingCode = await _supabase
            .from(SupabaseConfig.tableEmployees)
            .select('id')
            .eq('company_id', companyId)
            .eq('code', code)
            .maybeSingle();
        if (existingCode == null) break;
        code = await generateEmployeeCode(companyId);
        attempts++;
      }

      // 1. Reuse the existing unified party when requested. Never create a
      // second customer/supplier identity for a person who becomes an employee.
      String? partyId;
      if (existingPartyId != null && existingPartyId.isNotEmpty) {
        final existingParty = await _partyService.getPartyById(existingPartyId);
        if (existingParty == null || existingParty.companyId != companyId) {
          throw StateError('الجهة المحددة غير موجودة أو لا تتبع الشركة الحالية.');
        }

        final existingEmployee = await _supabase
            .from(SupabaseConfig.tableEmployees)
            .select('id')
            .eq('company_id', companyId)
            .eq('party_id', existingPartyId)
            .maybeSingle();
        if (existingEmployee != null) {
          throw StateError('هذه الجهة مرتبطة بسجل موظف بالفعل.');
        }

        final partyWithEmployeeRole = existingParty.withRole('employee');
        final mergedRoles = partyWithEmployeeRole.roles;
        final partyUpdate = <String, dynamic>{
          'roles': mergedRoles,
          'party_type': mergedRoles.length > 1 ? 'all' : 'employee',
          'updated_at': DateTime.now().toIso8601String(),
        };
        if (partyData != null) {
          partyUpdate.addAll({
            'first_name': partyData.firstName,
            'last_name': partyData.lastName,
            'full_name': partyData.fullName,
            'email': partyData.email,
            'phone': partyData.phone,
            'mobile': partyData.mobile,
            'address': partyData.address,
            'city': partyData.city,
            'country': partyData.country,
            'postal_code': partyData.postalCode,
          });
        }
        final updatedParty =
            await _partyService.updateParty(existingPartyId, partyUpdate);
        if (updatedParty == null) {
          throw StateError('تعذر إضافة دور الموظف إلى الجهة المحددة.');
        }
        partyId = existingPartyId;
      } else if (partyData != null) {
        final party = await _partyService.createParty(partyData);
        if (party == null) {
          throw StateError('تعذر إنشاء سجل الجهة الموحد للموظف.');
        }
        partyId = party.id;
      } else {
        final fullName =
            '${employeeData.firstName} ${employeeData.lastName}'.trim();
        final autoParty = await _partyService.createParty(PartyModel(
          companyId: companyId,
          partyType: 'employee',
          roles: ['employee'],
          code: 'EMP-$code',
          firstName: employeeData.firstName.isNotEmpty
              ? employeeData.firstName
              : 'tr_local_841e1a'.tr(),
          lastName: employeeData.lastName.isNotEmpty == true
              ? employeeData.lastName
              : '-',
          fullName: fullName.isNotEmpty ? fullName : 'tr_local_a7a620'.tr(),
          email: employeeData.email,
          phone: employeeData.phone,
          mobile: employeeData.mobile,
          address: employeeData.address,
          city: employeeData.city,
          country: employeeData.country,
          isActive: employeeData.isActive,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ));
        if (autoParty != null) partyId = autoParty.id;
      }

      // 2. إنشاء employee (باستخدام toJson بدون first_name/last_name)
      final employeeJson = employeeData.toJson();
      employeeJson['company_id'] = companyId;
      employeeJson['code'] = code;
      if (partyId != null) employeeJson['party_id'] = partyId;
      employeeJson['created_by'] = createdBy;

      final response = await _supabase
          .from(SupabaseConfig.tableEmployees)
          .insert(employeeJson)
          .select('*, party:parties(*)')
          .single();

      final newEmployee = EmployeeModel.fromJson(response);

      // 3. ربط عكسي
      if (partyId != null && newEmployee.id != null) {
        await _supabase
            .from('parties')
            .update({'employee_id': newEmployee.id}).eq('id', partyId);
      }

      // 4. حسابات شجرة الحسابات
      if (newEmployee.id != null) {
        await _accountService.createEmployeeAccounts(
            companyId: companyId, employee: newEmployee);
      }

      _setLoading(false);
      notifyListeners();
      return newEmployee;
    } catch (e) {
      _setLoading(false);
      _setError(e.toString());
      return null;
    }
  }

  // ============================================================
  // ✏️ تحديث بيانات موظف
  // ============================================================
  Future<EmployeeModel?> updateEmployee({
    required String employeeId,
    PartyModel? partyData,
    Map<String, dynamic>? employeeData,
    String? updatedBy,
  }) async {
    try {
      _setLoading(true);
      final current = await getEmployeeById(employeeId);
      if (current == null) throw Exception('tr_local_d2307c'.tr());

      if (partyData != null && current.partyId != null) {
        final currentParty = current.party ??
            await _partyService.getPartyById(current.partyId!);
        if (currentParty == null) {
          throw StateError('تعذر تحميل الجهة المرتبطة بالموظف.');
        }
        final partyWithEmployeeRole = currentParty.withRole('employee');
        final hasOtherRoles = partyWithEmployeeRole.roles
            .any((role) => role != 'employee');
        final partyUpdate = <String, dynamic>{
          'first_name': partyData.firstName,
          'last_name': partyData.lastName,
          'full_name': partyData.fullName,
          'email': partyData.email,
          'phone': partyData.phone,
          'mobile': partyData.mobile,
          'address': partyData.address,
          'city': partyData.city,
          'country': partyData.country,
          'postal_code': partyData.postalCode,
          'roles': partyWithEmployeeRole.roles,
          'party_type': partyWithEmployeeRole.partyType,
          // Employee status must not deactivate a party still used as a
          // customer or supplier.
          'is_active': hasOtherRoles
              ? currentParty.isActive
              : partyData.isActive,
          'updated_at': DateTime.now().toIso8601String(),
        };
        final updatedParty =
            await _partyService.updateParty(current.partyId!, partyUpdate);
        if (updatedParty == null) {
          throw StateError('تعذر تحديث بيانات الجهة المرتبطة بالموظف.');
        }
      }

      EmployeeModel? updatedEmployee = current;
      if (employeeData != null) {
        employeeData['updated_at'] = DateTime.now().toIso8601String();
        employeeData['updated_by'] = updatedBy;

        final response = await _supabase
            .from(SupabaseConfig.tableEmployees)
            .update(employeeData)
            .eq('id', employeeId)
            .select('*, party:parties(*)')
            .single();

        updatedEmployee = EmployeeModel.fromJson(response);
      }

      _setLoading(false);
      notifyListeners();
      return updatedEmployee;
    } catch (e) {
      _setLoading(false);
      _setError(e.toString());
      return null;
    }
  }

  Future<void> _removeEmployeeRoleFromParty(EmployeeModel employee) async {
    final partyId = employee.partyId;
    if (partyId == null || partyId.isEmpty) return;

    final party = employee.party ?? await _partyService.getPartyById(partyId);
    if (party == null || !party.isEmployee) return;

    final updatedParty = party.withoutRole('employee');
    final saved = await _partyService.updateParty(partyId, {
      'roles': updatedParty.roles,
      'party_type': updatedParty.partyType,
      'is_active': updatedParty.isActive,
      'updated_at': DateTime.now().toIso8601String(),
    });
    if (saved == null) {
      throw StateError('تعذر إزالة دور الموظف مع الحفاظ على بقية أدوار الجهة.');
    }
  }

  // ============================================================
  // 🗑️ حذف منطقي للموظف دون تعطيل أدوار الجهة الأخرى
  // ============================================================
  Future<bool> deleteEmployee(String id) async {
    try {
      _setLoading(true);
      final employee = await getEmployeeById(id);
      if (employee == null) {
        _setLoading(false);
        return false;
      }

      await _supabase.from(SupabaseConfig.tableEmployees).update({
        'is_active': false,
        'updated_at': DateTime.now().toIso8601String()
      }).eq('id', id);

      try {
        await _removeEmployeeRoleFromParty(employee);
      } catch (_) {
        await _supabase.from(SupabaseConfig.tableEmployees).update({
          'is_active': true,
          'updated_at': DateTime.now().toIso8601String()
        }).eq('id', id);
        rethrow;
      }

      _setLoading(false);
      notifyListeners();
      return true;
    } catch (e) {
      _setLoading(false);
      _setError(e.toString());
      return false;
    }
  }

  // ============================================================
  // 🔄 حذف سجل الموظف نهائياً مع الاحتفاظ بهوية الجهة
  // ============================================================
  Future<bool> deleteEmployeePermanently(String id) async {
    try {
      _setLoading(true);
      final employee = await getEmployeeById(id);
      if (employee == null) {
        _setLoading(false);
        return false;
      }

      final party = employee.party ??
          (employee.partyId == null
              ? null
              : await _partyService.getPartyById(employee.partyId!));

      // Mark inactive first so the role guard can distinguish a deliberate
      // employee removal from deleting the role of an active employee.
      await _supabase.from(SupabaseConfig.tableEmployees).update({
        'is_active': false,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', id);

      try {
        if (party != null && party.isEmployee) {
          await _removeEmployeeRoleFromParty(employee);
        }
        await _supabase.from(SupabaseConfig.tableEmployees).delete().eq('id', id);
      } catch (_) {
        if (party != null && employee.partyId != null) {
          final restored = party.withRole('employee');
          await _partyService.updateParty(employee.partyId!, {
            'roles': restored.roles,
            'party_type': restored.partyType,
            'is_active': party.isActive,
            'updated_at': DateTime.now().toIso8601String(),
          });
        }
        await _supabase.from(SupabaseConfig.tableEmployees).update({
          'is_active': true,
          'updated_at': DateTime.now().toIso8601String(),
        }).eq('id', id);
        rethrow;
      }

      _setLoading(false);
      notifyListeners();
      return true;
    } catch (e) {
      _setLoading(false);
      _setError(e.toString());
      return false;
    }
  }

  // ============================================================
  // 🔗 ربط موظف بمستخدم
  // ============================================================
  Future<bool> linkEmployeeToUser(String employeeId, String userId) async {
    try {
      final employee = await getEmployeeById(employeeId);
      if (employee == null) return false;

      await _supabase.from(SupabaseConfig.tableEmployees).update({
        'user_id': userId,
        'updated_at': DateTime.now().toIso8601String()
      }).eq('id', employeeId);

      if (employee.partyId != null) {
        await _supabase.from('parties').update({
          'user_id': userId,
          'updated_at': DateTime.now().toIso8601String()
        }).eq('id', employee.partyId!);
      }

      notifyListeners();
      return true;
    } catch (e) {
      _setError(e.toString());
      return false;
    }
  }

  // ============================================================
  // 🔓 إلغاء ربط الموظف بالمستخدم
  // ============================================================
  Future<bool> unlinkEmployeeFromUser(String employeeId) async {
    try {
      final employee = await getEmployeeById(employeeId);
      if (employee == null) return false;

      await _supabase.from(SupabaseConfig.tableEmployees).update({
        'user_id': null,
        'updated_at': DateTime.now().toIso8601String()
      }).eq('id', employeeId);

      if (employee.partyId != null) {
        await _supabase.from('parties').update({
          'user_id': null,
          'updated_at': DateTime.now().toIso8601String()
        }).eq('id', employee.partyId!);
      }

      notifyListeners();
      return true;
    } catch (e) {
      _setError(e.toString());
      return false;
    }
  }

  // ============================================================
  // 🔍 البحث عن موظفين
  // ============================================================
  Future<List<EmployeeModel>> searchEmployees(
      String companyId, String query) async {
    try {
      final parties = await _supabase
          .from('parties')
          .select('id')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .or('full_name.ilike.%$query%,code.ilike.%$query%,email.ilike.%$query%,phone.ilike.%$query%')
          .limit(20);

      if ((parties as List).isEmpty) return [];
      final partyIds = parties.map((p) => p['id'] as String).toList();
      final response = await _supabase
          .from(SupabaseConfig.tableEmployees)
          .select('*, party:parties(*)')
          .eq('company_id', companyId)
          .eq('is_active', true)
          .inFilter('party_id', partyIds)
          .order('code');
      final rows = List<Map<String, dynamic>>.from(response);
      await _offlineCache.putAll(rows.map((row) => OfflineCacheRecord(
            companyId: companyId,
            entityType: 'employee_by_id',
            entityId: row['id'].toString(),
            payload: row,
            fetchedAt: DateTime.now().toUtc(),
          )));
      return rows.map(EmployeeModel.fromJson).toList();
    } catch (e) {
      final cached = await _offlineCache.getAll(
        companyId: companyId,
        entityType: 'employees',
      );
      final needle = query.trim().toLowerCase();
      return cached
          .where((record) {
            final row = record.payload;
            final party = row['party'] is Map
                ? Map<String, dynamic>.from(row['party'] as Map)
                : <String, dynamic>{};
            final values = [
              row['code'],
              row['first_name'],
              row['last_name'],
              row['email'],
              row['phone'],
              party['full_name'],
              party['code'],
              party['email'],
              party['phone'],
            ];
            return values.any((value) =>
                value != null &&
                value.toString().toLowerCase().contains(needle));
          })
          .map((record) => EmployeeModel.fromJson(record.payload))
          .toList();
    }
  }

  // ============================================================
  // 👤 جلب بيانات مستخدم من auth.users
  // ============================================================
  Future<Map<String, dynamic>?> getUserByEmail(String email) async {
    try {
      final response =
          await _supabase.rpc('get_user_by_email', params: {'p_email': email});
      if (response == null) return null;
      return Map<String, dynamic>.from(response as Map);
    } catch (e) {
      return null;
    }
  }

  // ============================================================
  // 📊 إحصائيات الموظفين
  // ============================================================
  Future<Map<String, dynamic>> getEmployeeStats(String companyId) async {
    try {
      final employees = await getEmployees(companyId, activeOnly: false);
      final advances = await _advanceService.getAdvancesStats(companyId);
      return {
        'total': employees.length,
        'active': employees.where((e) => e.isActive).length,
        'inactive': employees.where((e) => !e.isActive).length,
        'linked': employees.where((e) => e.userId != null).length,
        'unlinked': employees.where((e) => e.userId == null).length,
        'with_advances': advances['total_count'] ?? 0,
        'total_advances': advances['total_remaining'] ?? 0,
      };
    } catch (e) {
      return {
        'total': 0,
        'active': 0,
        'inactive': 0,
        'linked': 0,
        'unlinked': 0,
        'with_advances': 0,
        'total_advances': 0
      };
    }
  }

  // ============================================================
  // 💰 حساب صافي راتب موظف
  // ============================================================
  Map<String, double> calculateEmployeeNetSalary({
    required double basicSalary,
    double allowances = 0,
    double bonusPercent = 0,
    double socialInsurancePercent = 11,
    double advanceDeduction = 0,
  }) {
    final bonus = basicSalary * (bonusPercent / 100);
    final socialInsuranceDeduction =
        basicSalary * (socialInsurancePercent / 100);
    final companySocialInsurance = basicSalary * (socialInsurancePercent / 100);
    final totalEarnings = basicSalary + allowances + bonus;
    final totalDeductions = socialInsuranceDeduction + advanceDeduction;
    final netSalary = totalEarnings - totalDeductions;
    return {
      'basic_salary': basicSalary,
      'allowances': allowances,
      'bonus': bonus,
      'total_earnings': totalEarnings,
      'social_insurance_deduction': socialInsuranceDeduction,
      'company_social_insurance': companySocialInsurance,
      'advance_deduction': advanceDeduction,
      'total_deductions': totalDeductions,
      'net_salary': netSalary,
    };
  }

  // ============================================================
  // 💰 معالجة راتب موظف واحد (مصلح)
  // ============================================================
  Future<Map<String, dynamic>> processSingleEmployeePayroll({
    required String companyId,
    required String employeeId,
    required DateTime date,
    required String userId,
    double bonusPercent = 0,
    double socialInsurancePercent = 11,
  }) async {
    try {
      EmployeeModel? employee = await getEmployeeById(employeeId);
      employee ??= await getEmployeeByPartyId(employeeId);
      if (employee == null) {
        return {'success': false, 'error': 'tr_local_d2307c'.tr()};
      }

      final basicSalary = employee.salary ?? 0;
      final allowances = employee.allowances ?? 0;
      final bonus = basicSalary * (bonusPercent / 100);
      final employeeSocialInsurance =
          basicSalary * (socialInsurancePercent / 100);
      final companySocialInsurance =
          basicSalary * (socialInsurancePercent / 100);

      String? salaryAccountId = employee.salaryAccountId;
      String? advanceAccountId = employee.advanceAccountId;
      String? payableAccountId = employee.payableAccountId;

      if (salaryAccountId == null ||
          advanceAccountId == null ||
          payableAccountId == null) {
        final accountResult = await _accountService.createEmployeeAccounts(
            companyId: companyId, employee: employee);
        if (accountResult['success'] == true) {
          salaryAccountId = accountResult['salary_account']?.id;
          advanceAccountId = accountResult['advance_account']?.id;
          payableAccountId = accountResult['payable_account']?.id;
        }
      }

      double advanceDeduction = 0;
      List<Map<String, dynamic>> advanceDetails = [];
      final advanceResult = await _advanceService.deductAdvanceFromSalary(
        employeeId: employee.id!,
        monthlySalary: basicSalary + allowances,
        date: date,
        userId: userId,
        employeeAdvanceAccountId: advanceAccountId,
      );
      if (advanceResult['has_deductions'] == true) {
        advanceDeduction = (advanceResult['total_deduction'] as num).toDouble();
        advanceDetails =
            List<Map<String, dynamic>>.from(advanceResult['details']);
      }

      final netSalary = basicSalary +
          allowances +
          bonus -
          employeeSocialInsurance -
          advanceDeduction;

      // ✅ استخدام accrueSalariesWithDetails (الموجودة الآن)
      final result = await _accountingService.accrueSalariesWithDetails(
        companyId: companyId,
        date: date,
        userId: userId,
        employeeDetails: [
          {
            'employee_id': employee.id,
            'employee_name': employee.fullName,
            'employee_code': employee.code,
            'basic_salary': basicSalary,
            'allowances': allowances,
            'bonus': bonus,
            'social_insurance_deduction': employeeSocialInsurance,
            'company_social_insurance': companySocialInsurance,
            'advance_deduction': advanceDeduction,
            'advance_details': advanceDetails,
            'net_salary': netSalary,
            'salary_account_id': salaryAccountId,
            'advance_account_id': advanceAccountId,
            'payable_account_id': payableAccountId,
          }
        ],
      );

      return {
        'success': result['success'],
        'error': result['error'],
        'employee_name': employee.fullName,
        'basic_salary': basicSalary,
        'allowances': allowances,
        'bonus': bonus,
        'social_insurance_deduction': employeeSocialInsurance,
        'company_social_insurance': companySocialInsurance,
        'advance_deduction': advanceDeduction,
        'advance_details': advanceDetails,
        'net_salary': netSalary,
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================================
  // 💰 معالجة كشف رواتب كل الموظفين (مصلح)
  // ============================================================
  Future<Map<String, dynamic>> processPayroll({
    required String companyId,
    required DateTime date,
    required String userId,
    double bonusPercent = 0,
    double socialInsurancePercent = 11,
    bool deductAdvances = true,
  }) async {
    try {
      _setLoading(true);
      final employees = await getEmployees(companyId, activeOnly: true);
      if (employees.isEmpty) {
        _setLoading(false);
        return {'success': false, 'error': 'tr_local_e95387'.tr()};
      }

      double totalSalaries = 0, totalAllowances = 0, totalDeductions = 0;
      double totalSocialInsurance = 0, totalAdvanceDeductions = 0;
      final List<Map<String, dynamic>> payrollDetails = [];

      for (var employee in employees) {
        final basicSalary = employee.salary ?? 0;
        final allowances = employee.allowances ?? 0;
        final bonus = basicSalary * (bonusPercent / 100);
        final employeeSocialInsurance =
            basicSalary * (socialInsurancePercent / 100);
        final companySocialInsurance =
            basicSalary * (socialInsurancePercent / 100);

        String? salaryAccountId = employee.salaryAccountId;
        String? advanceAccountId = employee.advanceAccountId;
        String? payableAccountId = employee.payableAccountId;

        if (salaryAccountId == null ||
            advanceAccountId == null ||
            payableAccountId == null) {
          final accountResult = await _accountService.createEmployeeAccounts(
              companyId: companyId, employee: employee);
          if (accountResult['success'] == true) {
            salaryAccountId = accountResult['salary_account']?.id;
            advanceAccountId = accountResult['advance_account']?.id;
            payableAccountId = accountResult['payable_account']?.id;
          }
        }

        double advanceDeduction = 0;
        List<Map<String, dynamic>> advanceDetails = [];
        if (deductAdvances) {
          final advanceResult = await _advanceService.deductAdvanceFromSalary(
            employeeId: employee.id!,
            monthlySalary: basicSalary + allowances,
            date: date,
            userId: userId,
            employeeAdvanceAccountId: advanceAccountId,
          );
          if (advanceResult['has_deductions'] == true) {
            advanceDeduction =
                (advanceResult['total_deduction'] as num).toDouble();
            advanceDetails =
                List<Map<String, dynamic>>.from(advanceResult['details']);
            totalAdvanceDeductions += advanceDeduction;
          }
        }

        final netSalary = basicSalary +
            allowances +
            bonus -
            employeeSocialInsurance -
            advanceDeduction;
        totalSalaries += basicSalary;
        totalAllowances += allowances + bonus;
        totalDeductions += employeeSocialInsurance;
        totalSocialInsurance += companySocialInsurance;

        payrollDetails.add({
          'employee_id': employee.id,
          'employee_name': employee.fullName,
          'employee_code': employee.code,
          'basic_salary': basicSalary,
          'allowances': allowances,
          'bonus': bonus,
          'social_insurance_deduction': employeeSocialInsurance,
          'company_social_insurance': companySocialInsurance,
          'advance_deduction': advanceDeduction,
          'advance_details': advanceDetails,
          'net_salary': netSalary,
          'salary_account_id': salaryAccountId,
          'advance_account_id': advanceAccountId,
          'payable_account_id': payableAccountId,
        });
      }

      // ✅ استخدام accrueSalariesWithDetails (الموجودة الآن)
      final result = await _accountingService.accrueSalariesWithDetails(
        companyId: companyId,
        date: date,
        userId: userId,
        employeeDetails: payrollDetails,
      );

      _setLoading(false);
      return {
        'success': result['success'],
        'error': result['error'],
        'total_salaries': totalSalaries,
        'total_allowances': totalAllowances,
        'total_deductions': totalDeductions,
        'total_social_insurance': totalSocialInsurance,
        'total_advance_deductions': totalAdvanceDeductions,
        'net_payable': totalSalaries +
            totalAllowances +
            totalSocialInsurance -
            totalDeductions -
            totalAdvanceDeductions,
        'employee_count': employees.length,
        'payroll_details': payrollDetails,
      };
    } catch (e) {
      _setLoading(false);
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================================
  // 💰 دفع الرواتب المستحقة (مصلح)
  // ============================================================
  Future<Map<String, dynamic>> payAccruedSalaries({
    required String companyId,
    required DateTime date,
    required double amount,
    required String paymentMethod,
    required String userId,
  }) async {
    // ✅ استخدام paySalaries (الموجودة الآن)
    return await _accountingService.paySalaries(
        companyId: companyId,
        date: date,
        amount: amount,
        paymentMethod: paymentMethod,
        userId: userId);
  }

  // ============================================================
  // 💾 إنشاء وتخزين كشف رواتب (مصلح)
  // ============================================================
  Future<Map<String, dynamic>> createPayrollRecord({
    required String companyId,
    String? branchId,
    required DateTime periodStart,
    required DateTime periodEnd,
    required List<EmployeeModel> employees,
    required double bonusPercent,
    required double socialInsurancePercent,
    required String createdBy,
  }) async {
    try {
      _setLoading(true);
      final payrollNumber = await _generatePayrollNumber(companyId);

      double totalBasic = 0, totalAllowances = 0, totalBonus = 0;
      double totalDeductions = 0,
          totalAdvances = 0,
          totalSocial = 0,
          totalNet = 0;
      final List<Map<String, dynamic>> details = [];

      for (var emp in employees) {
        final basicSalary = emp.salary ?? 0;
        final allowances = emp.allowances ?? 0;
        final bonus = basicSalary * (bonusPercent / 100);
        final socialEmp = basicSalary * (socialInsurancePercent / 100) * 0.4;
        final socialCompany =
            basicSalary * (socialInsurancePercent / 100) * 0.6;

        double monthlyDeductions = 0;
        try {
          monthlyDeductions = await getEmployeeMonthlyDeductions(emp.id!);
        } catch (_) {}
        double advanceDeduction = 0;
        try {
          advanceDeduction = await getEmployeeUnpaidInstallments(emp.id!);
        } catch (_) {}

        final totalEarnings = basicSalary + allowances + bonus;
        final totalDeduct = socialEmp + monthlyDeductions + advanceDeduction;
        final netSalary = totalEarnings - totalDeduct;

        totalBasic += basicSalary;
        totalAllowances += allowances;
        totalBonus += bonus;
        totalDeductions += monthlyDeductions;
        totalAdvances += advanceDeduction;
        totalSocial += socialEmp + socialCompany;
        totalNet += netSalary;

        String? salaryAccountId = emp.salaryAccountId;
        String? advanceAccountId = emp.advanceAccountId;
        String? payableAccountId = emp.payableAccountId;

        if (salaryAccountId == null ||
            advanceAccountId == null ||
            payableAccountId == null) {
          final accountResult = await _accountService.createEmployeeAccounts(
              companyId: companyId, employee: emp);
          if (accountResult['success'] == true) {
            salaryAccountId ??= accountResult['salary_account']?.id;
            advanceAccountId ??= accountResult['advance_account']?.id;
            payableAccountId ??= accountResult['payable_account']?.id;
          }
        }

        details.add({
          'employee_id': emp.id,
          'employee_code': emp.code,
          'employee_name': emp.fullName,
          'department': emp.department,
          'job_title': emp.jobTitle,
          'basic_salary': basicSalary,
          'allowances': allowances,
          'bonus': bonus,
          'total_earnings': totalEarnings,
          'deductions': monthlyDeductions,
          'advance_deductions': advanceDeduction,
          'social_insurance_employee': socialEmp,
          'social_insurance_company': socialCompany,
          'total_deductions': totalDeduct,
          'net_salary': netSalary,
          'salary_account_id': salaryAccountId,
          'advance_account_id': advanceAccountId,
          'payable_account_id': payableAccountId,
        });
      }

      final payrollResponse = await _supabase
          .from('payrolls')
          .insert({
            'company_id': companyId,
            'branch_id': branchId,
            'payroll_number': payrollNumber,
            'period_start': periodStart.toIso8601String().split('T').first,
            'period_end': periodEnd.toIso8601String().split('T').first,
            'total_basic_salary': totalBasic,
            'total_allowances': totalAllowances + totalBonus,
            'total_bonus': totalBonus,
            'total_deductions': totalDeductions,
            'total_advance_deductions': totalAdvances,
            'total_social_insurance': totalSocial,
            'total_net_salary': totalNet,
            'status': 'draft',
            'created_by': createdBy,
          })
          .select()
          .single();

      final payrollId = payrollResponse['id'] as String;
      for (var detail in details) {
        detail['payroll_id'] = payrollId;
        await _supabase.from('payroll_details').insert(detail);
      }

      // ✅ استخدام accrueSalariesWithDetails (الموجودة الآن)
      try {
        final entryResult = await _accountingService.accrueSalariesWithDetails(
          companyId: companyId,
          date: periodEnd,
          userId: createdBy,
          employeeDetails: details,
        );

        if (entryResult['success'] == true) {
          await _supabase.from('payrolls').update({
            'journal_entry_id': entryResult['entry_id'],
            'is_accrued': true,
            'accrued_date': DateTime.now().toIso8601String().split('T').first,
            'status': 'accrued',
          }).eq('id', payrollId);

          debugPrint(
              '✅ تم إنشاء قيد استحقاق الرواتب: ${entryResult['entry_number']}');
        } else {
          debugPrint(
              '⚠️ فشل إنشاء قيد استحقاق الرواتب: ${entryResult['error']}');
        }
      } catch (e) {
        debugPrint('⚠️ خطأ في إنشاء قيد استحقاق الرواتب: $e');
      }

      _setLoading(false);
      notifyListeners();
      return {
        'success': true,
        'payroll_id': payrollId,
        'payroll_number': payrollNumber
      };
    } catch (e) {
      _setLoading(false);
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================================
  // 🆕 جلب سلف الموظف
  // ============================================================
  Future<List<Map<String, dynamic>>> getEmployeeAdvances(
      String employeeId) async {
    try {
      final advances = await _advanceService.getEmployeeAdvances(employeeId);
      return advances.map((a) => a.toJson()).toList();
    } catch (e) {
      return [];
    }
  }

  // ============================================================
  // 🆕 إنشاء سلفة للموظف
  // ============================================================
  Future<Map<String, dynamic>> createEmployeeAdvance({
    required String companyId,
    required String employeeId,
    required String type,
    required double amount,
    required String createdBy,
    String? description,
    int? installmentsCount,
  }) async {
    try {
      EmployeeModel? employee = await getEmployeeById(employeeId);
      employee ??= await getEmployeeByPartyId(employeeId);
      if (employee == null) {
        return {'success': false, 'error': 'tr_local_d2307c'.tr()};
      }

      String? advanceAccountId = employee.advanceAccountId;
      if (advanceAccountId == null) {
        final accountResult = await _accountService.createEmployeeAccounts(
            companyId: companyId, employee: employee);
        if (accountResult['success'] == true) {
          advanceAccountId = accountResult['advance_account']?.id;
        }
      }

      return await _advanceService.createAdvance(
        companyId: companyId,
        employeeId: employee.id!,
        type: type,
        amount: amount,
        createdBy: createdBy,
        description: description,
        installmentsCount: installmentsCount,
        employeeAdvanceAccountId: advanceAccountId,
      );
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================================
  // 🆕 إنشاء فاتورة مشتريات للموظف
  // ============================================================
  Future<Map<String, dynamic>> createEmployeePurchase({
    required String companyId,
    required String employeeId,
    required double amount,
    required String createdBy,
    String? description,
  }) async {
    try {
      EmployeeModel? employee = await getEmployeeById(employeeId);
      employee ??= await getEmployeeByPartyId(employeeId);
      if (employee == null) {
        return {'success': false, 'error': 'tr_local_d2307c'.tr()};
      }

      String? advanceAccountId = employee.advanceAccountId;
      if (advanceAccountId == null) {
        final accountResult = await _accountService.createEmployeeAccounts(
            companyId: companyId, employee: employee);
        if (accountResult['success'] == true) {
          advanceAccountId = accountResult['advance_account']?.id;
        }
      }
      if (advanceAccountId == null) {
        return {'success': false, 'error': 'tr_local_acaa25'.tr()};
      }

      return await _advanceService.createEmployeePurchase(
        companyId: companyId,
        employeeId: employee.id!,
        amount: amount,
        createdBy: createdBy,
        employeeAdvanceAccountId: advanceAccountId,
        description: description,
      );
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ============================================================
  // 🆕 موافقة/رفض سلفة
  // ============================================================
  Future<bool> approveAdvance(String advanceId, String approvedBy) async {
    try {
      final advance = await _supabase
          .from('employee_advances')
          .select('employee_id')
          .eq('id', advanceId)
          .maybeSingle();
      if (advance == null) return false;
      final employee = await getEmployeeById(advance['employee_id']);
      return await _advanceService.approveAdvance(
          advanceId: advanceId,
          approvedBy: approvedBy,
          employeeAdvanceAccountId: employee?.advanceAccountId);
    } catch (e) {
      _setError(e.toString());
      return false;
    }
  }

  Future<bool> rejectAdvance(String advanceId, String rejectedBy) async {
    return await _advanceService.rejectAdvance(advanceId, rejectedBy);
  }

  // ============================================================
  // 🆕 كشف حساب الموظف
  // ============================================================
  Future<Map<String, dynamic>> getEmployeeAccountStatement({
    required String employeeId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    return await _accountService.getEmployeeAccountStatement(
        employeeId: employeeId, startDate: startDate, endDate: endDate);
  }

  // ============================================================
  // 🆕 جلب إجمالي سلف الموظف
  // ============================================================
  Future<double> getEmployeeTotalAdvances(String employeeId) async {
    try {
      final result = await _supabase.rpc('get_employee_total_advances',
          params: {'p_employee_id': employeeId});
      return (result ?? 0).toDouble();
    } catch (e) {
      return 0;
    }
  }

  // ============================================================
  // 🆕 التحقق من إمكانية ترحيل الرواتب
  // ============================================================
  Future<Map<String, dynamic>> canProcessPayroll(
      {required String companyId, required String paymentMethod}) async {
    try {
      final employees = await getEmployees(companyId, activeOnly: true);
      if (employees.isEmpty) {
        return {'can_process': false, 'reason': 'tr_local_e95387'.tr()};
      }
      double estimatedPayroll = 0;
      for (var emp in employees) {
        estimatedPayroll += (emp.salary ?? 0) + (emp.allowances ?? 0);
      }
      return {
        'can_process': true,
        'estimated_payroll': estimatedPayroll,
        'employee_count': employees.length
      };
    } catch (e) {
      return {'can_process': false, 'reason': e.toString()};
    }
  }

  // ============================================================
  // 🏢 جلب موظفين حسب الفرع
  // ============================================================
  Future<List<EmployeeModel>> getEmployeesByBranch(
      {required String branchId, bool activeOnly = true}) async {
    try {
      dynamic query = _supabase
          .from(SupabaseConfig.tableEmployees)
          .select('*, party:parties(*)')
          .eq('branch_id', branchId);
      if (activeOnly) query = query.eq('is_active', true);
      query = query.order('code');
      final response = await query;
      final list = response as List;
      return list
          .map((json) => EmployeeModel.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _setError(e.toString());
      return [];
    }
  }

  // ============================================================
  // 📋 جلب تاريخ رواتب الموظف
  // ============================================================
  Future<List<Map<String, dynamic>>> getEmployeePayrollHistory(
      String employeeId) async {
    try {
      final response = await _supabase
          .from('payroll_details')
          .select(
              '*, payroll:payroll_id(payroll_number, period_start, period_end, status)')
          .eq('employee_id', employeeId)
          .order('created_at', ascending: false);

      final List<dynamic> list = response as List;

      return list.map((item) {
        final Map<String, dynamic> json =
            Map<String, dynamic>.from(item as Map);
        final payroll = json['payroll'] as Map<String, dynamic>?;

        return {
          'payroll_number': payroll?['payroll_number'] ?? '',
          'period_start': payroll?['period_start'],
          'period_end': payroll?['period_end'],
          'basic_salary': json['basic_salary'],
          'allowances': json['allowances'],
          'bonus': json['bonus'],
          'deductions': json['deductions'],
          'advance_deductions': json['advance_deductions'],
          'social_insurance_employee': json['social_insurance_employee'],
          'social_insurance_company': json['social_insurance_company'],
          'net_salary': json['net_salary'],
          'payment_status': json['payment_status'],
        };
      }).toList();
    } catch (e) {
      debugPrint('❌ getEmployeePayrollHistory: $e');
      return [];
    }
  }

  // ============================================================
  // 📋 جلب أقساط الموظف
  // ============================================================
  Future<List<Map<String, dynamic>>> getEmployeeInstallments(
      String employeeId) async {
    try {
      final response = await _supabase
          .from('employee_advance_installments')
          .select('*, advance:advance_id(*)')
          .eq('advance.employee_id', employeeId)
          .order('due_date', ascending: true);

      return (response as List)
          .map((json) => {
                'id': json['id'],
                'advance_id': json['advance_id'],
                'installment_number': json['installment_number'],
                'amount': json['amount'],
                'due_date': json['due_date'],
                'paid_amount': json['paid_amount'],
                'status': json['status'],
                'paid_date': json['paid_date'],
              })
          .toList();
    } catch (e) {
      return [];
    }
  }

  // ============================================================
  // 📋 جلب قائمة خصومات الموظف
  // ============================================================
  Future<List<Map<String, dynamic>>> getEmployeeDeductionsList(
      String employeeId) async {
    try {
      final response = await _supabase
          .from('employee_deductions')
          .select('*')
          .eq('employee_id', employeeId)
          .order('created_at', ascending: false);

      return (response as List)
          .map((json) => {
                'id': json['id'],
                'name': json['name'],
                'amount': json['amount'],
                'type': json['type'],
                'percentage': json['percentage'],
                'is_active': json['is_active'],
                'start_date': json['start_date'],
                'end_date': json['end_date'],
              })
          .toList();
    } catch (e) {
      return [];
    }
  }

  // ============================================================
  // 🔢 إنشاء رقم كشف راتب فريد
  // ============================================================
  Future<String> _generatePayrollNumber(String companyId) async {
    try {
      final response = await _supabase
          .from('payrolls')
          .select('payroll_number')
          .eq('company_id', companyId)
          .order('created_at', ascending: false)
          .limit(1);

      if (response.isEmpty) return 'PAY-0001';
      final lastNumber = response[0]['payroll_number'] as String;
      final match = RegExp(r'PAY-(\d+)').firstMatch(lastNumber);
      if (match != null) {
        final num = int.parse(match.group(1)!) + 1;
        return 'PAY-${num.toString().padLeft(4, '0')}';
      }
      return 'PAY-0001';
    } catch (e) {
      return 'PAY-${DateTime.now().millisecondsSinceEpoch}';
    }
  }
// أضف هاتين الدالتين في employee_service.dart قبل dispose()

  // ============================================================
  // 📋 جلب الخصومات الشهرية النشطة للموظف
  // ============================================================
  Future<double> getEmployeeMonthlyDeductions(String employeeId) async {
    try {
      final now = DateTime.now();
      final response = await _supabase
          .from('employee_deductions')
          .select('amount')
          .eq('employee_id', employeeId)
          .eq('is_active', true)
          .lte('start_date', now.toIso8601String().split('T').first)
          .or('end_date.is.null,end_date.gte.${now.toIso8601String().split('T').first}');

      double total = 0;
      for (var d in response as List) {
        total += (d['amount'] ?? 0).toDouble();
      }
      return total;
    } catch (e) {
      return 0;
    }
  }

  // ============================================================
  // 📋 جلب إجمالي أقساط السلف غير المسددة للموظف
  // ============================================================
  Future<double> getEmployeeUnpaidInstallments(String employeeId) async {
    try {
      final now = DateTime.now().toIso8601String().split('T').first;

      final response = await _supabase
          .from('employee_advance_installments')
          .select(
              'amount, paid_amount, status, advance:advance_id(employee_id)')
          .eq('advance.employee_id', employeeId)
          .neq('status', 'paid')
          .lte('due_date', now);

      double total = 0;
      for (var i in response as List) {
        final amount = (i['amount'] ?? 0).toDouble();
        final paidAmount = (i['paid_amount'] ?? 0).toDouble();
        total += (amount - paidAmount);
      }
      return total;
    } catch (e) {
      return 0;
    }
  }

  @override
  void dispose() {
    _accountingService.dispose();
    _advanceService.dispose();
    _accountService.dispose();
    _partyService.dispose();
    super.dispose();
  }
}
