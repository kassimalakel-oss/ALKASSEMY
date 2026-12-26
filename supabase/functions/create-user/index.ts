import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (body: Record<string, unknown>, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ success: false, error: "Method not allowed" }, 405);

  const authorization = req.headers.get("Authorization");
  if (!authorization?.startsWith("Bearer ")) {
    return json({ success: false, error: "Authentication required" }, 401);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !anonKey || !serviceKey) {
    return json({ success: false, error: "Server authentication is not configured" }, 500);
  }

  const caller = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authorization } },
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const admin = createClient(supabaseUrl, serviceKey, {
    auth: { autoRefreshToken: false, persistSession: false },
  });

  try {
    const { data: authData, error: authError } = await caller.auth.getUser();
    if (authError || !authData.user) return json({ success: false, error: "Invalid session" }, 401);
    const actor = authData.user;

    const body = await req.json();
    const email = String(body.email ?? "").trim().toLowerCase();
    const fullName = String(body.full_name ?? "").trim();
    const phone = String(body.phone ?? "").trim();
    const jobTitle = String(body.job_title ?? "").trim();
    const department = String(body.department ?? "").trim();
    const roleId = String(body.role_id ?? "").trim();
    const requestedBranches = Array.isArray(body.branch_ids)
      ? body.branch_ids.map((value: unknown) => String(value))
      : [];
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || !fullName || !roleId) {
      return json({ success: false, error: "Email, full name and role are required" }, 400);
    }
    if (body.send_invitation === false) {
      return json({ success: false, error: "Employee accounts must be created through a verified invitation" }, 400);
    }
    if (new Set(requestedBranches).size !== requestedBranches.length) {
      return json({ success: false, error: "Duplicate branch assignment" }, 400);
    }

    const { data: profile, error: profileError } = await admin
      .from("user_profiles")
      .select("id, company_id, role_id, role, user_type, is_active")
      .eq("id", actor.id)
      .maybeSingle();
    if (profileError || !profile || profile.is_active !== true || !profile.company_id) {
      return json({ success: false, error: "Active company user required" }, 403);
    }
    const companyId = String(profile.company_id);

    const { data: company, error: companyError } = await admin
      .from("companies")
      .select("id, owner_id, is_active")
      .eq("id", companyId)
      .maybeSingle();
    if (companyError || !company || company.is_active !== true) {
      return json({ success: false, error: "Company is unavailable" }, 403);
    }

    const isCompanyAdmin =
      company.owner_id === actor.id &&
      String(profile.user_type).toLowerCase() === "admin" &&
      String(profile.role).toLowerCase() === "admin";

    let actorPermissionNames = new Set<string>();
    if (profile.role_id) {
      const { data: actorRole, error: actorRoleError } = await admin
        .from("roles")
        .select("id, company_id, is_active")
        .eq("id", profile.role_id)
        .eq("company_id", companyId)
        .eq("is_active", true)
        .maybeSingle();
      if (actorRoleError) return json({ success: false, error: "Unable to verify actor role" }, 500);
      if (actorRole) {
        const { data: actorRolePermissions, error: actorRpError } = await admin
          .from("role_permissions")
          .select("permission_id")
          .eq("role_id", profile.role_id);
        if (actorRpError) return json({ success: false, error: "Unable to verify actor permissions" }, 500);
        const ids = (actorRolePermissions ?? []).map((row) => row.permission_id);
        if (ids.length) {
          const { data: permissions, error: permissionsError } = await admin
            .from("permissions")
            .select("name")
            .in("id", ids)
            .eq("is_active", true);
          if (permissionsError) return json({ success: false, error: "Unable to verify actor permissions" }, 500);
          actorPermissionNames = new Set((permissions ?? []).map((row) => String(row.name)));
        }
      }
    }

    if (!isCompanyAdmin &&
        !actorPermissionNames.has("users.create") &&
        !actorPermissionNames.has("settings.manage_users")) {
      return json({ success: false, error: "User management permission required" }, 403);
    }

    const { data: targetRole, error: targetRoleError } = await admin
      .from("roles")
      .select("id, name, company_id, is_active, is_system, is_super_admin")
      .eq("id", roleId)
      .eq("company_id", companyId)
      .eq("is_active", true)
      .maybeSingle();
    if (targetRoleError || !targetRole ||
        String(targetRole.name).toLowerCase() === "admin" ||
        targetRole.is_super_admin === true) {
      return json({ success: false, error: "Selected role is invalid or protected" }, 400);
    }

    const { data: targetRolePermissions, error: targetRpError } = await admin
      .from("role_permissions")
      .select("permission_id")
      .eq("role_id", roleId);
    if (targetRpError) return json({ success: false, error: "Unable to verify selected role" }, 500);
    const targetPermissionIds = (targetRolePermissions ?? []).map((row) => row.permission_id);
    if (targetPermissionIds.length) {
      const { data: targetPermissions, error: targetPermissionsError } = await admin
        .from("permissions")
        .select("name")
        .in("id", targetPermissionIds)
        .eq("is_active", true);
      if (targetPermissionsError) return json({ success: false, error: "Unable to verify selected role" }, 500);
      if ((targetPermissions ?? []).some((row) => String(row.name) === "system.owner")) {
        return json({ success: false, error: "Platform-only permissions cannot be assigned to company roles" }, 403);
      }
      if (!isCompanyAdmin &&
          (targetPermissions ?? []).some((row) => !actorPermissionNames.has(String(row.name)))) {
        return json({ success: false, error: "You cannot assign permissions you do not possess" }, 403);
      }
    }

    let branchIds = requestedBranches;
    if (!branchIds.length) {
      const { data: headquarters, error: headquartersError } = await admin
        .from("company_branches")
        .select("id")
        .eq("company_id", companyId)
        .eq("is_headquarters", true)
        .eq("is_active", true)
        .limit(1)
        .maybeSingle();
      if (headquartersError) return json({ success: false, error: "Unable to resolve company branch" }, 500);
      if (headquarters?.id) branchIds = [String(headquarters.id)];
    }
    if (!branchIds.length) return json({ success: false, error: "At least one active branch is required" }, 400);

    const { data: branches, error: branchesError } = await admin
      .from("company_branches")
      .select("id")
      .eq("company_id", companyId)
      .eq("is_active", true)
      .in("id", branchIds);
    if (branchesError || (branches ?? []).length !== branchIds.length) {
      return json({ success: false, error: "One or more branches do not belong to this active company" }, 400);
    }

    const redirectTo = Deno.env.get("INVITE_REDIRECT_URL");
    const { data: invitation, error: invitationError } = await admin.auth.admin.inviteUserByEmail(email, {
      data: { full_name: fullName },
      ...(redirectTo ? { redirectTo } : {}),
    });
    if (invitationError || !invitation.user) {
      return json({ success: false, error: invitationError?.message ?? "Invitation could not be created" }, 400);
    }

    const newUserId = invitation.user.id;
    const rollback = async () => {
      await admin.from("user_branches").delete().eq("user_id", newUserId).eq("company_id", companyId);
      await admin.from("user_profiles").delete().eq("id", newUserId);
      await admin.auth.admin.deleteUser(newUserId);
    };

    const { error: newProfileError } = await admin.from("user_profiles").upsert({
      id: newUserId,
      company_id: companyId,
      email,
      full_name: fullName,
      phone: phone || null,
      job_title: jobTitle || null,
      department: department || null,
      role: targetRole.name,
      role_id: roleId,
      user_type: "user",
      is_active: true,
      is_verified: false,
    }, { onConflict: "id" });
    if (newProfileError) {
      await rollback();
      return json({ success: false, error: newProfileError.message }, 400);
    }

    const membershipRows = branchIds.map((branchId, index) => ({
      user_id: newUserId,
      branch_id: branchId,
      company_id: companyId,
      is_default: index === 0,
      access_level: "write",
      assigned_by: actor.id,
    }));
    const { error: membershipError } = await admin.from("user_branches").insert(membershipRows);
    if (membershipError) {
      await rollback();
      return json({ success: false, error: membershipError.message }, 400);
    }

    const { error: auditError } = await admin.from("audit_logs").insert({
      company_id: companyId,
      table_name: "user_profiles",
      record_id: newUserId,
      action: "INSERT",
      old_data: null,
      new_data: {
        email,
        full_name: fullName,
        role_id: roleId,
        branch_ids: branchIds,
        invitation_sent: true,
      },
      changed_by: actor.id,
      changed_at: new Date().toISOString(),
      data: { source: "create-user-edge-function" },
    });
    if (auditError) {
      await rollback();
      return json({ success: false, error: "User created but audit logging failed; invitation was rolled back" }, 500);
    }

    return json({
      success: true,
      user_id: newUserId,
      invitation_sent: true,
      message: "Invitation sent",
    });
  } catch (error) {
    return json({
      success: false,
      error: error instanceof Error ? error.message : "Unexpected error",
    }, 500);
  }
});
