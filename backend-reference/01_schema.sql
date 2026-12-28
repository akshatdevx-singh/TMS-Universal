-- TMS Universal SQL V1.2.4 (see CHANGELOG.md)
create extension if not exists btree_gist;
create schema app; revoke all on schema app from public;
-- ===== workspace =====
create table workspaces(id uuid primary key default gen_random_uuid(), name text not null, owner_id uuid not null references auth.users,
  upi_id text, upi_name text, created_at timestamptz not null default now());
create table workspace_members(workspace_id uuid references workspaces on delete cascade, user_id uuid references auth.users,
  role text not null check(role in('owner','co_owner')), primary key(workspace_id,user_id));
create unique index one_owner on workspace_members(workspace_id) where role='owner';
create unique index one_co_owner on workspace_members(workspace_id) where role='co_owner';
create table invitations(id uuid primary key default gen_random_uuid(), workspace_id uuid not null references workspaces,
  email text not null, token_hash text not null unique, expires_at timestamptz not null, accepted_at timestamptz, revoked_at timestamptz);
-- ===== property =====
create table properties(id uuid primary key default gen_random_uuid(), workspace_id uuid not null references workspaces,
  name text not null, address text, city text, state text, pin text, description text,
  structure text not null check(structure in('entire','floor','room','mixed')),
  elec_rate numeric(10,4) not null default 0 check(elec_rate>=0), water_rate numeric(10,4) not null default 0 check(water_rate>=0),
  archived_at timestamptz, unique(id,workspace_id));
create table floors(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, property_id uuid not null,
  name text not null, sort int not null default 0, unique(id,property_id), foreign key(property_id,workspace_id) references properties(id,workspace_id));
create table units(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, property_id uuid not null, floor_id uuid,
  name text not null, scope text not null check(scope in('building','floor','room')), default_rent numeric(12,2) not null default 0,
  elec_mode text not null default 'meter' check(elec_mode in('meter','manual','fixed','included')), elec_fixed numeric(12,2) not null default 0,
  water_mode text not null default 'manual' check(water_mode in('meter','common','manual')), archived_at timestamptz,
  check((scope='building')=(floor_id is null)), unique(id,workspace_id), unique(id,property_id),
  foreign key(property_id,workspace_id) references properties(id,workspace_id), foreign key(floor_id,property_id) references floors(id,property_id));
-- ===== tenants =====
create table tenant_profiles(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, property_id uuid not null,
  full_name text not null, language text not null default 'en' check(language in('en','hi')), address text, occupation text,
  emergency_contact text, notes text, archived_at timestamptz, unique(id,workspace_id), unique(id,property_id),
  foreign key(property_id,workspace_id) references properties(id,workspace_id));
create table tenant_phones(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, tenant_id uuid not null,
  phone text not null check(phone ~ '^[1-9][0-9]{9,14}$'), slot text not null check(slot in('primary','additional')),
  added_at timestamptz not null default now(), released_at timestamptz,
  foreign key(tenant_id,workspace_id) references tenant_profiles(id,workspace_id));
create unique index phone_unique on tenant_phones(workspace_id,phone) where released_at is null;
create unique index phone_slot on tenant_phones(tenant_id,slot) where released_at is null;
create table rent_accounts(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, property_id uuid not null,
  tenant_id uuid not null, unit_id uuid not null, joined_on date not null, billing_anchor date not null,
  rent numeric(12,2) not null check(rent>=0), occupants int not null check(occupants>=1), deposit numeric(12,2) not null default 0 check(deposit>=0),
  elec_rate numeric(10,4), water_rate numeric(10,4), status text not null default 'active' check(status in('active','settlement_pending','closed')),
  exited_on date, refund_due numeric(12,2) not null default 0, transferred_from uuid references rent_accounts,
  unique(id,workspace_id), unique(id,tenant_id),
  foreign key(tenant_id,property_id) references tenant_profiles(id,property_id),   -- one profile = one property
  foreign key(unit_id,property_id) references units(id,property_id),
  foreign key(tenant_id,workspace_id) references tenant_profiles(id,workspace_id));
create unique index one_active_per_unit on rent_accounts(unit_id) where status='active';
-- ===== meters =====
create table meters(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, property_id uuid not null,
  utility text not null check(utility in('electricity','water')), is_common boolean not null default false, label text not null,
  retired_at timestamptz, check(utility='water' or not is_common), unique(id,workspace_id), unique(id,property_id),
  foreign key(property_id,workspace_id) references properties(id,workspace_id));
create table meter_units(meter_id uuid not null, property_id uuid not null, unit_id uuid not null, utility text not null,
  active daterange not null default daterange(current_date,null),
  foreign key(meter_id,property_id) references meters(id,property_id), foreign key(unit_id,property_id) references units(id,property_id),
  exclude using gist(unit_id with =, utility with =, active with &&));
create table meter_readings(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, meter_id uuid not null,
  value numeric(14,3) not null check(value>=0), read_at timestamptz not null default clock_timestamp(), is_initial boolean not null default false,
  recorded_by uuid default auth.uid(), foreign key(meter_id,workspace_id) references meters(id,workspace_id));
-- each account's own baseline, so a same-day move-in never pays for the previous tenant's units
create table account_meter_starts(workspace_id uuid not null, account_id uuid not null references rent_accounts, meter_id uuid not null references meters,
  reading_id uuid not null references meter_readings, primary key(account_id,meter_id));
-- ===== bills =====
create table bills(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, account_id uuid not null,
  period_start date, period_end date, rent_policy text check(rent_policy in('advance','arrears')), check(period_end>=period_start),
  kind text not null check(kind in('cycle','opening','transfer','final')), cycle_no int, bill_date date not null,
  generated_on date not null, due_date date not null, status text not null default 'active' check(status in('active','cancelled')),
  cancel_reason text, created_at timestamptz not null default clock_timestamp(), unique(id,workspace_id),
  check((kind='cycle')=(cycle_no is not null)), foreign key(account_id,workspace_id) references rent_accounts(id,workspace_id));
create unique index one_bill_per_cycle on bills(account_id,cycle_no) where status='active' and kind='cycle';
create table bill_lines(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, bill_id uuid not null,
  kind text not null check(kind in('rent','electricity','water','maintenance','other','opening','transfer')),
  amount numeric(12,2) not null check(amount>=0), units numeric(14,3), rate numeric(10,4), note text,
  foreign key(bill_id,workspace_id) references bills(id,workspace_id));
create table bill_readings(bill_id uuid not null references bills, meter_id uuid not null references meters,
  from_id uuid not null references meter_readings, to_id uuid not null references meter_readings, primary key(bill_id,meter_id));
-- One row per account per common-meter period or manual property total.
create table water_batches(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, property_id uuid not null,
  meter_id uuid references meters, from_id uuid references meter_readings, to_id uuid unique references meter_readings,
  total_units numeric(14,3), total_amount numeric(12,2), created_at timestamptz not null default now(),
  check((total_units is null)<>(total_amount is null)), foreign key(property_id,workspace_id) references properties(id,workspace_id));
create table water_shares(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, batch_id uuid not null references water_batches,
  account_id uuid not null references rent_accounts, occupants int not null, units numeric(14,3), amount numeric(12,2),
  override_amount numeric(12,2) check(override_amount>=0), bill_id uuid references bills, unique(batch_id,account_id));
-- ===== money =====
create table payments(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, tenant_id uuid not null,
  account_id uuid, source text not null default 'received' check(source in('received','deposit','transfer','opening_credit','prepaid_adjustment')),
  amount numeric(12,2) not null check(amount>0), mode text check(mode in('cash','upi','bank')), paid_on date not null,
  reference text, notes text, request_id uuid not null unique, incorrect_reason text, created_at timestamptz not null default clock_timestamp(),
  unique(id,workspace_id), check(source<>'received' or mode is not null),
  foreign key(tenant_id,workspace_id) references tenant_profiles(id,workspace_id), foreign key(account_id,tenant_id) references rent_accounts(id,tenant_id));
create table payment_allocations(id uuid primary key default gen_random_uuid(), workspace_id uuid not null,
  payment_id uuid not null, bill_id uuid not null, amount numeric(12,2) not null check(amount>0), released_at timestamptz,
  foreign key(payment_id,workspace_id) references payments(id,workspace_id), foreign key(bill_id,workspace_id) references bills(id,workspace_id));
create index on payment_allocations(bill_id) where released_at is null;
create index on payment_allocations(payment_id) where released_at is null;
create table refunds(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, payment_id uuid not null,
  amount numeric(12,2) not null check(amount>0), refunded_at timestamptz not null default now(), request_id uuid not null unique,
  foreign key(payment_id,workspace_id) references payments(id,workspace_id));
create table deposit_refunds(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, account_id uuid not null,
  amount numeric(12,2) not null check(amount>0), refunded_at timestamptz not null default now(),
  foreign key(account_id,workspace_id) references rent_accounts(id,workspace_id));
-- ===== portal, documents, audit =====
create table portal_links(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, tenant_id uuid not null,
  token_hash text not null unique, revoked_at timestamptz, created_at timestamptz not null default now(),
  foreign key(tenant_id,workspace_id) references tenant_profiles(id,workspace_id));
create table documents(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, tenant_id uuid not null,
  kind text not null check(kind in('aadhaar_front','aadhaar_back','id_front','id_back','photo','agreement')),
  path text not null unique, archived_at timestamptz, check(path like workspace_id||'/'||tenant_id||'/%'),
  foreign key(tenant_id,workspace_id) references tenant_profiles(id,workspace_id));
create table audit_log(id bigint generated always as identity primary key, workspace_id uuid, at timestamptz not null default now(),
  actor uuid, table_name text not null, action text not null, old_row jsonb, new_row jsonb);

-- V1.2.1: effective-dated rent policy. account_id null = workspace default; policy null = account follows the default again.
create table rent_policies(id uuid primary key default gen_random_uuid(), workspace_id uuid not null references workspaces,
  account_id uuid references rent_accounts, policy text check(policy in('advance','arrears')), effective_from date not null,
  created_at timestamptz not null default clock_timestamp(), created_by uuid default auth.uid(), check(account_id is not null or policy is not null));
-- V1.2.1: who occupied which unit, with how many people, when. [start, end)
create table unit_occupancy(id uuid primary key default gen_random_uuid(), workspace_id uuid not null, unit_id uuid not null references units,
  account_id uuid not null references rent_accounts, occupants int not null check(occupants>=1), during daterange not null check(not isempty(during)),
  exclude using gist(unit_id with =, during with &&));
create table portal_rate(key text not null, window_start timestamptz not null, hits int not null default 1, primary key(key,window_start));

-- V1.2.2: compensating records. Original rows are never edited to undo them.
create table bill_reversals(id uuid primary key default gen_random_uuid(), workspace_id uuid not null references workspaces,
  bill_id uuid not null unique references bills, replacement_bill_id uuid unique references bills, reason text not null check(length(trim(reason))>0),
  reversed_by uuid not null default auth.uid(), reversed_at timestamptz not null default now(), water_snapshot jsonb);
create table credit_reversals(id uuid primary key default gen_random_uuid(), workspace_id uuid not null references workspaces,
  payment_id uuid not null unique references payments, replacement_payment_id uuid unique references payments, bill_reversal_id uuid references bill_reversals,
  reason text not null check(length(trim(reason))>0), reversed_by uuid not null default auth.uid(), reversed_at timestamptz not null default now());
alter table payments add origin_bill_id uuid references bills, add request_fingerprint jsonb;
alter table payment_allocations add reversal_id uuid references bill_reversals;

-- V1.2.3
alter table rent_accounts add departure_on date;
alter table workspaces add deleted_at timestamptz, add deleted_by uuid;
alter table meters add unique(id,utility);
alter table meter_units add foreign key(meter_id,utility) references meters(id,utility);   -- utility must match the meter
alter table bill_lines add water_share_id uuid references water_shares;
alter table water_batches add check(total_units>=0), add check(total_amount>=0);
alter table water_shares add check(units>=0), add check(amount>=0);
alter table refunds add request_fingerprint jsonb;
create table share_corrections(id uuid primary key default gen_random_uuid(), workspace_id uuid not null references workspaces,
  share_id uuid not null references water_shares, old_units numeric(14,3), new_units numeric(14,3) not null check(new_units>=0),
  old_amount numeric(12,2), new_amount numeric(12,2) not null check(new_amount>=0), reason text not null check(length(trim(reason))>0),
  corrected_by uuid not null default auth.uid(), corrected_at timestamptz not null default now());

-- V1.2.4
alter table units add check(default_rent>=0), add check(elec_fixed>=0);
alter table rent_accounts add departure_snapshot jsonb;
alter table bill_lines add reading_from date, add reading_to date;
alter table water_batches add request_fingerprint jsonb;
create unique index one_live_invitation on invitations(workspace_id) where accepted_at is null and revoked_at is null;
-- Effective-dated prices. rent and fixed charges compare effective_from with the period start;
-- metered and common-water rates compare effective_at with the START reading of the interval.
create table rate_history(id uuid primary key default gen_random_uuid(), workspace_id uuid not null references workspaces,
  property_id uuid references properties, unit_id uuid references units, account_id uuid references rent_accounts,
  kind text not null check(kind in('rent','elec_fixed','elec_rate','water_rate')), amount numeric(12,4) check(amount>=0),
  effective_from date not null default '-infinity', effective_at timestamptz not null default '-infinity',
  created_at timestamptz not null default clock_timestamp(), created_by uuid default auth.uid());
create table deposit_entries(id uuid primary key default gen_random_uuid(), workspace_id uuid not null references workspaces,
  account_id uuid not null references rent_accounts, kind text not null check(kind in('opening','receipt','adjustment')),
  amount numeric(12,2) not null check(amount<>0), mode text check(mode in('cash','upi','bank')), entry_date date not null,
  reference text, reason text, request_id uuid not null unique, created_at timestamptz not null default clock_timestamp(), created_by uuid default auth.uid(),
  check((kind='receipt')=(mode is not null)), check(kind='adjustment' or amount>0), check(kind<>'adjustment' or length(trim(reason))>0));
create table water_variances(id uuid primary key default gen_random_uuid(), workspace_id uuid not null references workspaces,
  batch_id uuid not null references water_batches on delete cascade, share_id uuid, units numeric(14,3), amount numeric(12,2),
  reason text not null, created_at timestamptz not null default clock_timestamp(), created_by uuid default auth.uid());
