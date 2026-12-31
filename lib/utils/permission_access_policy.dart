class PermissionAccessPolicy {
 const PermissionAccessPolicy._();
 static bool allows({required String permission,required Iterable<String> grantedPermissions,bool isPlatformOwner=false}) => isPlatformOwner || grantedPermissions.contains(permission);
 static TrustedPermissionSnapshot? resolveTrustedSnapshot({required String expectedUserId,required String? authUserId,required String? authCompanyId,required Map<String,dynamic>? profile,required Iterable<String> permissions,String? role}) {
  if(expectedUserId.isEmpty || authUserId!=expectedUserId || authCompanyId==null || authCompanyId.isEmpty || profile==null || profile['id']?.toString()!=expectedUserId || profile['is_active']!=true || profile['company_id']?.toString()!=authCompanyId) return null;
  final values=permissions.where((v)=>v.trim().isNotEmpty && v!='system.owner').toSet().toList()..sort();
  return TrustedPermissionSnapshot(companyId:authCompanyId,role:role ?? profile['role']?.toString() ?? 'user',roleId:profile['role_id']?.toString(),permissions:values);
 }
}
class TrustedPermissionSnapshot { const TrustedPermissionSnapshot({required this.companyId,required this.role,required this.roleId,required this.permissions}); final String companyId; final String role; final String? roleId; final List<String> permissions; }
