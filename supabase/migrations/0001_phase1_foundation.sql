-- =====================================================================
-- UMMAH PHARMACY ERP — PHASE 1 FOUNDATION (COMPLETE HARDENED MIGRATION)
-- Target project: ummah-pharmacy-erp (DO NOT run on TVET HNS2)
-- =====================================================================

create extension if not exists "pgcrypto";

-- 1. Organizations (independent of physical branches)
create table if not exists public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  legal_name text,
  slug text unique not null,
  tax_id text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 2. Branches (HQ is optional; at most one HQ per organization)
create table if not exists public.branches (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  code text not null,
  name text not null,
  address text not null,
  city text not null default 'Addis Ababa',
  subcity text,
  phone text,
  email text,
  is_headquarters boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, code),
  unique (id, organization_id)
);

create unique index if not exists idx_one_hq_per_org
  on public.branches (organization_id)
  where (is_headquarters = true);

-- 3. Roles & Permissions (read-only for authenticated users in Phase 1)
create table if not exists public.roles (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  name text not null,
  description text,
  is_system boolean not null default false,
  can_view_all_branches boolean not null default false,
  created_at timestamptz not null default now(),
  unique (organization_id, name),
  unique (id, organization_id)
);

create table if not exists public.permissions (
  id uuid primary key default gen_random_uuid(),
  code text unique not null,
  description text not null
);

create table if not exists public.role_permissions (
  role_id uuid not null references public.roles(id) on delete cascade,
  permission_id uuid not null references public.permissions(id) on delete cascade,
  primary key (role_id, permission_id)
);

-- 4. User Profiles (linked to auth.users; composite FK enforces same-org role)
create table if not exists public.user_profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  organization_id uuid not null references public.organizations(id) on delete restrict,
  role_id uuid,
  full_name text not null,
  email text not null,
  phone text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (id, organization_id),
  constraint fk_user_profile_role_same_org
    foreign key (role_id, organization_id)
    references public.roles (id, organization_id)
    on delete set null (role_id)
);

-- 5. User Branch Assignments (composite FKs guarantee same org structurally)
create table if not exists public.user_branch_assignments (
  user_id uuid not null,
  branch_id uuid not null,
  organization_id uuid not null references public.organizations(id) on delete cascade,
  is_primary boolean not null default false,
  assigned_at timestamptz not null default now(),
  primary key (user_id, branch_id),
  constraint fk_uba_user_same_org
    foreign key (user_id, organization_id)
    references public.user_profiles (id, organization_id)
    on delete cascade,
  constraint fk_uba_branch_same_org
    foreign key (branch_id, organization_id)
    references public.branches (id, organization_id)
    on delete cascade
);

-- 6. Organization Settings (configurable localization)
create table if not exists public.organization_settings (
  organization_id uuid primary key references public.organizations(id) on delete cascade,
  country text not null default 'Ethiopia',
  city text not null default 'Addis Ababa',
  currency_code text not null default 'ETB',
  currency_symbol text not null default 'Br',
  timezone text not null default 'Africa/Addis_Ababa',
  initial_business_location text not null default 'Arat Menta, near Tero Usman Ibn Affan Mosque',
  date_format text not null default 'YYYY-MM-DD',
  updated_at timestamptz not null default now()
);

-- 7. Audit Logs (append-only; ON DELETE RESTRICT preserves history)
create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  branch_id uuid,
  actor_id uuid references public.user_profiles(id) on delete restrict,
  action text not null,
  entity_type text not null,
  entity_id uuid,
  metadata jsonb not null default '{}'::jsonb,
  ip_address inet,
  created_at timestamptz not null default now(),
  constraint fk_audit_branch_same_org
    foreign key (branch_id, organization_id)
    references public.branches (id, organization_id)
    on delete restrict
);

create index if not exists idx_audit_logs_org_created
  on public.audit_logs (organization_id, created_at desc);

-- ============================================================
-- Security Helper Functions
-- ============================================================

-- Uses session_user (unaffected by SECURITY DEFINER) + JWT role claim.
-- Never uses current_user or auth.uid() IS NULL alone.
create or replace function public.is_trusted_server_role()
returns boolean
language sql
stable
as $$
  select (
    session_user in ('postgres', 'supabase_admin')
    or coalesce(nullif(current_setting('request.jwt.claim.role', true), ''), '') = 'service_role'
  );
$$;

revoke all on function public.is_trusted_server_role() from public, anon, authenticated;
grant execute on function public.is_trusted_server_role() to service_role;

create or replace function public.current_org_id()
returns uuid
language sql
stable
security definer
set search_path = public, pg_temp as $$
  select organization_id
  from public.user_profiles
  where id = auth.uid()
    and is_active = true;
$$;

revoke all on function public.current_org_id() from public, anon;
grant execute on function public.current_org_id() to authenticated, service_role;

create or replace function public.has_permission(perm_code text)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp as $$
  select exists (
    select 1
    from public.user_profiles up
    join public.roles r on r.id = up.role_id
      and r.organization_id = up.organization_id
    join public.role_permissions rp on rp.role_id = r.id
    join public.permissions p on p.id = rp.permission_id
    where up.id = auth.uid()
      and up.is_active = true
      and p.code = perm_code
  );
$$;

revoke all on function public.has_permission(text) from public, anon;
grant execute on function public.has_permission(text) to authenticated, service_role;

create or replace function public.can_access_all_branches()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp as $$
  select exists (
    select 1
    from public.user_profiles up
    join public.roles r on r.id = up.role_id
      and r.organization_id = up.organization_id
    where up.id = auth.uid()
      and up.is_active = true
      and r.can_view_all_branches = true
  );
$$;

revoke all on function public.can_access_all_branches() from public, anon;
grant execute on function public.can_access_all_branches() to authenticated, service_role;

-- Trusted server-side audit logger (service_role only; validates org, branch, and actor)
create or replace function public.log_audit_event(
  p_action text,
  p_entity_type text,
  p_entity_id uuid default null,
  p_branch_id uuid default null,
  p_organization_id uuid default null,
  p_actor_id uuid default null,
  p_metadata jsonb default '{}'::jsonb
)
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp as $$
declare
  v_org_id uuid;
  v_actor_id uuid;
  v_log_id uuid;
begin
  if not public.is_trusted_server_role() then
    raise exception 'Direct audit event creation is restricted to trusted server operations';
  end if;

  v_org_id := p_organization_id;
  v_actor_id := p_actor_id;

  if v_org_id is null then
    raise exception 'organization_id is required to record an audit event';
  end if;

  if p_branch_id is not null and not exists (
    select 1 from public.branches b
    where b.id = p_branch_id and b.organization_id = v_org_id
  ) then
    raise exception 'branch_id does not belong to the specified organization';
  end if;

  if v_actor_id is not null and not exists (
    select 1 from public.user_profiles up
    where up.id = v_actor_id and up.organization_id = v_org_id
  ) then
    raise exception 'actor_id does not belong to the specified organization';
  end if;

  insert into public.audit_logs (
    organization_id, branch_id, actor_id, action, entity_type, entity_id, metadata
  ) values (
    v_org_id, p_branch_id, v_actor_id, p_action, p_entity_type, p_entity_id, coalesce(p_metadata, '{}'::jsonb)
  )
  returning id into v_log_id;

  return v_log_id;
end;
$$;

revoke all on function public.log_audit_event(text, text, uuid, uuid, uuid, uuid, jsonb) from public, anon, authenticated;
grant execute on function public.log_audit_event(text, text, uuid, uuid, uuid, uuid, jsonb) to service_role;

-- ============================================================
-- Triggers
-- ============================================================

create or replace function public.prevent_profile_privilege_escalation()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp as $$
begin
  if public.is_trusted_server_role() then
    new.updated_at = now();
    return new;
  end if;

  if auth.uid() is null then
    raise exception 'Unauthenticated profile modifications are not permitted';
  end if;

  if new.id is distinct from old.id then
    raise exception 'Profile identity (id) cannot be modified';
  end if;

  if auth.uid() = old.id then
    if new.role_id is distinct from old.role_id
       or new.organization_id is distinct from old.organization_id
       or new.is_active is distinct from old.is_active then
      raise exception 'Users and administrators cannot change their own role, organization, or account status. Use another administrator or service_role.';
    end if;
  elsif not public.has_permission('users.manage') then
    if new.role_id is distinct from old.role_id
       or new.organization_id is distinct from old.organization_id
       or new.is_active is distinct from old.is_active then
      raise exception 'Insufficient permissions to modify role, organization, or account status';
    end if;
  end if;

  new.updated_at = now();
  return new;
end;
$$;

revoke all on function public.prevent_profile_privilege_escalation() from public, anon, authenticated;

drop trigger if exists trg_prevent_profile_privilege_escalation on public.user_profiles;
create trigger trg_prevent_profile_privilege_escalation
  before update on public.user_profiles
  for each row execute function public.prevent_profile_privilege_escalation();

create or replace function public.prevent_audit_log_mutation()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp as $$
begin
  raise exception 'audit_logs is append-only; UPDATE and DELETE operations are forbidden';
end;
$$;

revoke all on function public.prevent_audit_log_mutation() from public, anon, authenticated;

drop trigger if exists trg_prevent_audit_log_mutation on public.audit_logs;
create trigger trg_prevent_audit_log_mutation
  before update or delete on public.audit_logs
  for each row execute function public.prevent_audit_log_mutation();

drop trigger if exists trg_prevent_audit_log_truncate on public.audit_logs;
create trigger trg_prevent_audit_log_truncate
  before truncate on public.audit_logs
  for each statement execute function public.prevent_audit_log_mutation();

-- ============================================================
-- Explicit Least-Privilege PostgreSQL Table Grants
-- ============================================================
revoke all on table
  public.organizations,
  public.branches,
  public.roles,
  public.permissions,
  public.role_permissions,
  public.user_profiles,
  public.user_branch_assignments,
  public.organization_settings,
  public.audit_logs
from public, anon, authenticated;

grant select on public.organizations to authenticated;
grant select, insert, update, delete on public.branches to authenticated;
grant select on public.roles to authenticated;
grant select on public.permissions to authenticated;
grant select on public.role_permissions to authenticated;
grant select, update on public.user_profiles to authenticated;
grant select, insert, update, delete on public.user_branch_assignments to authenticated;
grant select, update on public.organization_settings to authenticated;
-- audit_logs is strictly READ-ONLY for authenticated users
grant select on public.audit_logs to authenticated;

grant all on table
  public.organizations,
  public.branches,
  public.roles,
  public.permissions,
  public.role_permissions,
  public.user_profiles,
  public.user_branch_assignments,
  public.organization_settings
to service_role;

revoke insert, update, delete, truncate on table public.audit_logs from public, anon, authenticated, service_role;
grant select on public.audit_logs to service_role;

-- ============================================================
-- Enable Row Level Security (RLS)
-- ============================================================
alter table public.organizations enable row level security;
alter table public.branches enable row level security;
alter table public.roles enable row level security;
alter table public.permissions enable row level security;
alter table public.role_permissions enable row level security;
alter table public.user_profiles enable row level security;
alter table public.user_branch_assignments enable row level security;
alter table public.organization_settings enable row level security;
alter table public.audit_logs enable row level security;

-- Organizations
drop policy if exists "org_select_own" on public.organizations;
create policy "org_select_own" on public.organizations
  for select using (id = public.current_org_id());

-- Branches
drop policy if exists "branches_select" on public.branches;
create policy "branches_select" on public.branches
  for select using (
    organization_id = public.current_org_id()
    and (
      public.can_access_all_branches()
      or exists (
        select 1 from public.user_branch_assignments uba
        where uba.branch_id = branches.id
          and uba.organization_id = branches.organization_id
          and uba.user_id = auth.uid()
      )
    )
  );

drop policy if exists "branches_manage" on public.branches;
create policy "branches_manage" on public.branches
  for all
  using (
    organization_id = public.current_org_id()
    and public.has_permission('branches.manage')
  )
  with check (
    organization_id = public.current_org_id()
    and public.has_permission('branches.manage')
  );

-- Roles & Permissions (read-only in Phase 1)
drop policy if exists "roles_select" on public.roles;
create policy "roles_select" on public.roles
  for select using (organization_id = public.current_org_id());

drop policy if exists "permissions_select" on public.permissions;
create policy "permissions_select" on public.permissions
  for select using (auth.role() = 'authenticated' and public.current_org_id() is not null);

drop policy if exists "role_permissions_select" on public.role_permissions;
create policy "role_permissions_select" on public.role_permissions
  for select using (
    exists (
      select 1 from public.roles r
      where r.id = role_permissions.role_id
        and r.organization_id = public.current_org_id()
    )
  );

-- User Profiles
drop policy if exists "profiles_select" on public.user_profiles;
create policy "profiles_select" on public.user_profiles
  for select using (
    organization_id = public.current_org_id()
    and (
      id = auth.uid()
      or public.has_permission('users.manage')
    )
  );

drop policy if exists "profiles_update_self" on public.user_profiles;
create policy "profiles_update_self" on public.user_profiles
  for update
  using (id = auth.uid() and is_active = true)
  with check (id = auth.uid() and is_active = true);

drop policy if exists "profiles_manage_admin" on public.user_profiles;
create policy "profiles_manage_admin" on public.user_profiles
  for update
  using (
    organization_id = public.current_org_id()
    and public.has_permission('users.manage')
  )
  with check (
    organization_id = public.current_org_id()
    and public.has_permission('users.manage')
  );

-- User Branch Assignments
drop policy if exists "uba_select" on public.user_branch_assignments;
create policy "uba_select" on public.user_branch_assignments
  for select using (
    (user_id = auth.uid() and organization_id = public.current_org_id())
    or (
      organization_id = public.current_org_id()
      and public.has_permission('users.manage')
    )
  );

drop policy if exists "uba_manage_admin" on public.user_branch_assignments;
create policy "uba_manage_admin" on public.user_branch_assignments
  for all
  using (
    organization_id = public.current_org_id()
    and public.has_permission('users.manage')
  )
  with check (
    organization_id = public.current_org_id()
    and public.has_permission('users.manage')
  );

-- Organization Settings
drop policy if exists "settings_select" on public.organization_settings;
create policy "settings_select" on public.organization_settings
  for select using (organization_id = public.current_org_id());

drop policy if exists "settings_update" on public.organization_settings;
create policy "settings_update" on public.organization_settings
  for update
  using (
    organization_id = public.current_org_id()
    and public.has_permission('settings.manage')
  )
  with check (
    organization_id = public.current_org_id()
    and public.has_permission('settings.manage')
  );

-- Audit Logs: SELECT only for authorized users; NO INSERT/UPDATE/DELETE policies
drop policy if exists "audit_select" on public.audit_logs;
create policy "audit_select" on public.audit_logs
  for select using (
    organization_id = public.current_org_id()
    and public.has_permission('audit.read')
  );

drop policy if exists "audit_insert" on public.audit_logs;

-- ============================================================
-- Idempotent Foundation Seeding (Safe to Rerun)
-- ============================================================
insert into public.permissions (code, description) values
  ('branches.manage', 'Create, update, and toggle branches'),
  ('users.manage', 'Manage staff profiles, roles, and branch assignments'),
  ('settings.manage', 'Update organization and regional settings'),
  ('audit.read', 'View immutable organization audit logs')
on conflict (code) do nothing;

do $$
declare
  v_org_id uuid;
  v_role_admin uuid;
begin
  insert into public.organizations (name, legal_name, slug)
  values ('Ummah Pharmacy', 'Ummah Pharmacy PLC', 'ummah-pharmacy')
  on conflict (slug) do nothing;

  select id into v_org_id
  from public.organizations
  where slug = 'ummah-pharmacy';

  insert into public.organization_settings (organization_id)
  values (v_org_id)
  on conflict (organization_id) do nothing;

  insert into public.roles (organization_id, name, description, is_system, can_view_all_branches)
  values (v_org_id, 'Administrator', 'Full access across all branches and settings', true, true)
  on conflict (organization_id, name) do nothing;

  select id into v_role_admin
  from public.roles
  where organization_id = v_org_id and name = 'Administrator';

  insert into public.role_permissions (role_id, permission_id)
  select v_role_admin, id from public.permissions
  on conflict do nothing;

  insert into public.branches (organization_id, code, name, address, subcity, is_headquarters)
  values (
    v_org_id,
    'UMM-01',
    'Arat Menta Branch',
    'Arat Menta, near Tero Usman Ibn Affan Mosque',
    'Addis Ababa',
    false
  )
  on conflict (organization_id, code) do nothing;
end $$;
