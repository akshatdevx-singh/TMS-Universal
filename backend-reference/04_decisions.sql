-- TMS Universal SQL V1.2.4 (see CHANGELOG.md)
-- Decisions C1-C13. Runs after 03. Nothing is deployed yet, so these are not data migrations.
alter table rent_accounts add check (billing_anchor>=joined_on);                                        -- C3
alter table water_batches add period_start date, add period_end date, add rate numeric(10,4);           -- C1
alter table water_shares add reserved_cycle int;                                                        -- C9
alter table portal_links add key_version int not null default 1;                                        -- C2
create unique index one_live_link on portal_links(tenant_id) where revoked_at is null;
create table account_transfers(id uuid primary key default gen_random_uuid(), workspace_id uuid not null,  -- C5
  from_account uuid not null references rent_accounts, to_account uuid not null references rent_accounts,
  amount numeric(12,2) not null check(amount>=0), transferred_on date not null);
alter table payments add transfer_id uuid references account_transfers, add check((source='transfer')=(transfer_id is not null));
alter table bills add transfer_id uuid references account_transfers;
alter table refunds add mode text check(mode in('cash','upi','bank')), add refunded_on date, add reference text;           -- C6
alter table deposit_refunds add mode text check(mode in('cash','upi','bank')), add refunded_on date, add reference text;
create table tenant_verifications(id uuid primary key default gen_random_uuid(), workspace_id uuid not null,  -- C7
  tenant_id uuid not null references tenant_profiles, previous_tenant_id uuid not null references tenant_profiles,
  note text not null, verified_by uuid not null, verified_at timestamptz not null default now());
create table reading_corrections(id uuid primary key default gen_random_uuid(), workspace_id uuid not null,   -- C9
  reading_id uuid not null references meter_readings, old_value numeric(14,3) not null, new_value numeric(14,3) not null,
  reason text not null check(length(trim(reason))>0), corrected_by uuid default auth.uid(), corrected_at timestamptz not null default now());
update storage.buckets set allowed_mime_types=array['image/jpeg','image/png','application/pdf'] where id='documents';  -- C10
alter table documents add check(lower(path) ~ '\.(jpg|jpeg|png|pdf)$');

create function app.is_owner(w uuid) returns boolean language sql stable security definer set search_path=public as
$$ select exists(select 1 from workspace_members where workspace_id=w and user_id=auth.uid() and role='owner') and app.member(w) $$;







-- C7
create function register_tenant(p uuid,name_ text,phone_ text,lang text default 'en',extra text default null,previous uuid default null,note_ text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare w uuid; t uuid; begin
  select workspace_id into w from properties where id=p and archived_at is null; perform app.need(w);
  perform 1 from workspaces where id=w for update;
  if exists(select 1 from tenant_phones ph join rent_accounts a on a.tenant_id=ph.tenant_id
      where ph.workspace_id=w and ph.phone in(phone_,extra) and a.status='settlement_pending') then raise exception 'previous_settlement_pending'; end if;
  if previous is not null then
    if not app.is_owner(w) or nullif(trim(note_),'') is null then raise exception 'owner_verification_required'; end if;
    if not exists(select 1 from tenant_profiles where id=previous and workspace_id=w) then raise exception 'previous_not_found'; end if;
    if exists(select 1 from rent_accounts where tenant_id=previous and status<>'closed') then raise exception 'previous_settlement_pending'; end if;
  end if;
  insert into tenant_profiles(workspace_id,property_id,full_name,language) values(w,p,name_,lang) returning id into t;
  insert into tenant_phones(workspace_id,tenant_id,phone,slot) values(w,t,phone_,'primary');
  if extra is not null then insert into tenant_phones(workspace_id,tenant_id,phone,slot) values(w,t,extra,'additional'); end if;
  if previous is not null then insert into tenant_verifications(workspace_id,tenant_id,previous_tenant_id,note,verified_by) values(w,t,previous,note_,auth.uid()); end if;
  return t; end $$;
create function change_phone(t uuid,slot_ text,phone_ text) returns void language plpgsql security definer set search_path=public as $$
declare w uuid; begin w:=app.lock_tenant(t);
  update tenant_phones set released_at=now() where tenant_id=t and slot=slot_ and released_at is null;
  if phone_ is not null then insert into tenant_phones(workspace_id,tenant_id,phone,slot) values(w,t,phone_,slot_); end if;
  if not exists(select 1 from tenant_phones where tenant_id=t and slot='primary' and released_at is null) then raise exception 'primary_required'; end if; end $$;

-- C9
create function reading_impact(r uuid) returns table(bill_id uuid,account_id uuid,bill_date date,total numeric,paid numeric)
language plpgsql security definer set search_path=public as $$
#variable_conflict use_column
declare rd meter_readings; begin
  select * into rd from meter_readings where id=r; perform app.need(rd.workspace_id);
  return query select b.id,b.account_id,b.bill_date,app.bill_total(b.id),app.bill_paid(b.id) from bills b where b.status='active' and (
    exists(select 1 from bill_readings br join meter_readings x on x.id=br.to_id where br.bill_id=b.id and br.meter_id=rd.meter_id and x.read_at>=rd.read_at)
    or exists(select 1 from water_shares s join water_batches wb on wb.id=s.batch_id join meter_readings x on x.id=wb.to_id
              where s.bill_id=b.id and wb.meter_id=rd.meter_id and x.read_at>=rd.read_at))
    order by b.created_at desc; end $$;
create function correct_reading(r uuid,v numeric,reason_ text) returns void language plpgsql security definer set search_path=public as $$
declare rd meter_readings; begin
  select * into rd from meter_readings where id=r; perform app.need(rd.workspace_id);
  perform 1 from meters where id=rd.meter_id for update;
  if exists(select 1 from reading_impact(r)) then raise exception 'bills_depend_on_reading'; end if;
  if v<(select value from meter_readings where meter_id=rd.meter_id and read_at<rd.read_at order by read_at desc limit 1)
     or v>(select value from meter_readings where meter_id=rd.meter_id and read_at>rd.read_at order by read_at limit 1)
  then raise exception 'reading_out_of_sequence'; end if;
  -- unbilled water periods built on this reading are discarded; close the meter again
  delete from water_shares where batch_id in(select wb.id from water_batches wb join meter_readings x on x.id=wb.to_id where wb.meter_id=rd.meter_id and x.read_at>=rd.read_at);
  delete from water_batches wb using meter_readings x where x.id=wb.to_id and wb.meter_id=rd.meter_id and x.read_at>=rd.read_at;
  insert into reading_corrections(workspace_id,reading_id,old_value,new_value,reason) values(rd.workspace_id,r,rd.value,v,reason_);
  update meter_readings set value=v where id=r; end $$;

-- C2: only the portal Edge Function (service_role) issues links, after checking the caller's membership.
create function revoke_portal_link(t uuid) returns void language plpgsql security definer set search_path=public as $$
begin perform app.lock_tenant(t); update portal_links set revoked_at=now() where tenant_id=t and revoked_at is null; end $$;
-- C13
create function set_upi(w uuid,id_ text,name_ text) returns void language plpgsql security definer set search_path=public as $$
begin if not app.is_owner(w) then raise exception 'owner_only' using errcode='42501'; end if;
  update workspaces set upi_id=id_,upi_name=name_ where id=w; end $$;

-- money movement, with adjustments kept out of collections
create view cash_flow with(security_invoker=true) as
  select workspace_id,paid_on as on_date,'collection' as direction,mode,amount from payments where source='received' and incorrect_reason is null
  union all select workspace_id,coalesce(refunded_on,(refunded_at at time zone 'Asia/Kolkata')::date),'refund',mode,amount from refunds
  union all select workspace_id,coalesce(refunded_on,(refunded_at at time zone 'Asia/Kolkata')::date),'refund',mode,amount from deposit_refunds;


-- ===== V1.2.1 =====
alter table water_shares add rate numeric(10,4), add estimated boolean not null default false, add occupant_days int;

create function app.guard_snapshot() returns trigger language plpgsql set search_path=public as $$
begin if old.period_start is not null and (new.period_start,new.period_end,new.rent_policy) is distinct from (old.period_start,old.period_end,old.rent_policy)
  then raise exception 'bill_snapshot_is_immutable'; end if; return new; end $$;
create trigger snapshot before update on bills for each row execute function app.guard_snapshot();
create function app.guard_cancel() returns trigger language plpgsql set search_path=public as $$
begin
  if new.status='cancelled' and old.status='active' then
    if exists(select 1 from bill_readings mine join bill_readings later on later.meter_id=mine.meter_id
         join bills b on b.id=later.bill_id and b.status='active' and b.account_id=old.account_id and b.created_at>old.created_at
         where mine.bill_id=old.id) then raise exception 'cancel_newer_bill_first'; end if;
    update water_shares set reserved_cycle=old.cycle_no where bill_id=old.id;
  end if; return new; end $$;
create trigger cancel_order before update on bills for each row execute function app.guard_cancel();

-- occupancy history follows the account
create function set_occupants(a uuid,n int,on_ date) returns void language plpgsql security definer set search_path=public as $$
declare r rent_accounts; o unit_occupancy; begin
  select * into r from rent_accounts where id=a; perform app.lock_tenant(r.tenant_id);
  if r.status<>'active' or on_>app.today() or n<1 or r.departure_on is not null then raise exception 'invalid_change'; end if;
  if exists(select 1 from water_shares s join water_batches b on b.id=s.batch_id where s.account_id=a and b.period_end>on_) then raise exception 'water_period_frozen'; end if;
  select * into o from unit_occupancy where account_id=a and upper_inf(during);
  if on_<lower(o.during) then raise exception 'invalid_change'; end if;
  if on_=lower(o.during) then update unit_occupancy set occupants=n where id=o.id;
  else update unit_occupancy set during=daterange(lower(during),on_) where id=o.id;
       insert into unit_occupancy(workspace_id,unit_id,account_id,occupants,during) values(o.workspace_id,o.unit_id,a,n,daterange(on_,null)); end if;
  update rent_accounts set occupants=n where id=a; end $$;

-- One call closes ONE segment: previous closing reading -> next actual reading.


create function app.advance(t uuid) returns numeric language sql stable set search_path=public as
$$ select coalesce(sum(app.free(id)),0) from payments where tenant_id=t and app.is_credit(source) $$;
create function app.last_account(a uuid) returns boolean language sql stable set search_path=public as
$$ select not exists(select 1 from rent_accounts o join rent_accounts me on me.tenant_id=o.tenant_id where me.id=a and o.id<>a and o.status='active') $$;


-- old account: rent debt moves, deposit stays; it remains pending until the deposit is settled


-- portal (service_role only)
create function portal_issue(actor uuid,t uuid,link uuid,kv int,hash text) returns void language plpgsql security definer set search_path=public as $$
declare w uuid; begin
  select workspace_id into w from tenant_profiles where id=t and archived_at is null for update;
  if not exists(select 1 from workspace_members m join workspaces x on x.id=m.workspace_id and x.deleted_at is null where m.workspace_id=w and m.user_id=actor) then raise exception 'not_authorised' using errcode='42501'; end if;
  update portal_links set revoked_at=now() where tenant_id=t and revoked_at is null;
  insert into portal_links(id,workspace_id,tenant_id,token_hash,key_version) values(link,w,t,hash,kv); end $$;
create function portal_current(actor uuid,t uuid) returns table(link_id uuid,key_version int) language sql stable security definer set search_path=public as $$
  select l.id,l.key_version from portal_links l join tenant_profiles p on p.id=l.tenant_id
  join workspace_members m on m.workspace_id=l.workspace_id and m.user_id=actor
  where l.tenant_id=t and l.revoked_at is null and p.archived_at is null
    and exists(select 1 from workspaces x where x.id=l.workspace_id and x.deleted_at is null) $$;
create function portal_rate_hit(k text,max_hits int) returns boolean language plpgsql security definer set search_path=public as $$
declare n int; begin
  delete from portal_rate where window_start<now()-interval '1 hour';
  insert into portal_rate(key,window_start) values(k,date_trunc('minute',now()))
    on conflict(key,window_start) do update set hits=portal_rate.hits+1 returning hits into n;
  return n<=max_hits; end $$;


-- ===== V1.2.2 =====
alter table account_transfers add final_bill_id uuid references bills, add reversal_id uuid references bill_reversals;
create function app.guard_noncash() returns trigger language plpgsql set search_path=public as $$
begin if new.released_at is not null and new.reversal_id is null and (select source from payments where id=old.payment_id) in('transfer','deposit')
  then raise exception 'bill_settled_by_transfer_or_deposit'; end if; return new; end $$;
create trigger noncash before update on payment_allocations for each row execute function app.guard_noncash();
create function app.track_occupancy() returns trigger language plpgsql security definer set search_path=public as $$
begin
  if tg_op='INSERT' then
    insert into unit_occupancy(workspace_id,unit_id,account_id,occupants,during)
    values(new.workspace_id,new.unit_id,new.id,new.occupants,daterange(new.billing_anchor,null));
  elsif old.status='active' and new.status<>'active' then
    delete from unit_occupancy where account_id=new.id and lower(during)>=new.exited_on;
    update unit_occupancy set during=daterange(lower(during),new.exited_on) where account_id=new.id and (upper_inf(during) or upper(during)>new.exited_on);
  end if; return null; end $$;
create trigger occupancy after insert or update of status on rent_accounts for each row execute function app.track_occupancy();
-- record the day someone left (before the meter is closed) so an estimate cannot charge later days



create function exit_account(a uuid,on_ date,final_rent numeric default null,elec_manual numeric default 0,water_manual numeric default 0,other numeric default 0,
  prepaid_credit numeric default null) returns numeric language plpgsql security definer set search_path=public as $$
declare r rent_accounts; b uuid; used numeric; due numeric; adv numeric:=0; begin
  select * into r from rent_accounts where id=a; perform app.lock_tenant(r.tenant_id);
  b:=app.move_out(a,on_,final_rent,elec_manual,water_manual,other,prepaid_credit);
  due:=app.account_due(a); used:=least(due,r.deposit);
  perform app.credit_account(a,used,'deposit',on_,b);
  update rent_accounts set exited_on=on_, refund_due=r.deposit-used, status='settlement_pending' where id=a;
  if app.last_account(a) then adv:=app.advance(r.tenant_id); end if;
  if due-used=0 and r.deposit-used=0 and adv=0 and not app.unresolved_water(r.tenant_id) then update rent_accounts set status='closed' where id=a; end if;
  perform app.maybe_archive(r.tenant_id);
  return (due-used)-(r.deposit-used)-adv;
end $$;

create function app.leave_for_move(a uuid,on_ date,final_rent numeric,prepaid_credit numeric) returns uuid language plpgsql set search_path=public as $$
declare b uuid; begin
  b:=app.move_out(a,on_,final_rent,0,0,0,prepaid_credit);
  update rent_accounts set exited_on=on_, refund_due=deposit, status=case when deposit>0 then 'settlement_pending' else 'closed' end where id=a;
  return b; end $$;
create function app.move_balance(old uuid,new_ uuid,on_ date,final_bill uuid) returns void language plpgsql set search_path=public as $$
declare r rent_accounts; b uuid; x uuid; due numeric; begin
  select * into r from rent_accounts where id=old; due:=app.account_due(old);
  insert into account_transfers(workspace_id,from_account,to_account,amount,transferred_on,final_bill_id) values(r.workspace_id,old,new_,due,on_,final_bill) returning id into x;
  if due>0 then
    insert into payments(workspace_id,tenant_id,account_id,source,amount,paid_on,request_id,transfer_id,origin_bill_id)
      values(r.workspace_id,r.tenant_id,old,'transfer',due,on_,gen_random_uuid(),x,final_bill);
    insert into payment_allocations(workspace_id,payment_id,bill_id,amount)
      select r.workspace_id,(select id from payments where transfer_id=x),bi.id,app.bill_total(bi.id)-app.bill_paid(bi.id)
      from bills bi where bi.account_id=old and bi.status='active' and app.bill_total(bi.id)>app.bill_paid(bi.id);
    b:=app.new_bill(new_,'transfer',on_); update bills set transfer_id=x where id=b;
    perform app.line(b,'transfer',due); perform app.allocate(r.tenant_id);
  end if; end $$;
create function app.arrive(old uuid,new_unit uuid,on_ date,rent_ numeric,elec_start numeric,water_start numeric,final_bill uuid) returns uuid language plpgsql set search_path=public as $$
declare r rent_accounts; n uuid; begin
  select * into r from rent_accounts where id=old;
  if not exists(select 1 from units where id=new_unit and property_id=r.property_id) then raise exception 'different_property'; end if;
  n:=add_account(r.tenant_id,new_unit,on_,on_,rent_,r.occupants,0,0,elec_start,water_start);
  update rent_accounts set transferred_from=old where id=n;
  perform app.move_balance(old,n,on_,final_bill);
  return n; end $$;
create function transfer_unit(a uuid,new_unit uuid,on_ date,rent_ numeric,elec_start numeric default null,water_start numeric default null,
  final_rent numeric default null,prepaid_credit numeric default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare b uuid; begin perform app.lock_tenant((select tenant_id from rent_accounts where id=a));
  b:=app.leave_for_move(a,on_,final_rent,prepaid_credit);
  return app.arrive(a,new_unit,on_,rent_,elec_start,water_start,b); end $$;


-- money already received or refunded stays on record; only the obligation is restated


create function correct_opening_credit(a uuid,correct_amount numeric,reason_ text) returns uuid language plpgsql security definer set search_path=public as $$
declare r rent_accounts; o payments; n uuid; x record; begin
  select * into r from rent_accounts where id=a;
  if r.id is null or not app.is_owner(r.workspace_id) then raise exception 'owner_only' using errcode='42501'; end if;
  perform app.lock_tenant(r.tenant_id);
  if nullif(trim(reason_),'') is null then raise exception 'reason_required'; end if;
  if correct_amount<0 or correct_amount<>round(correct_amount,2) then raise exception 'invalid_amount'; end if;
  select * into o from payments p where account_id=a and source='opening_credit' and not exists(select 1 from credit_reversals c where c.payment_id=p.id);
  if not found then raise exception 'no_opening_credit'; end if;
  if exists(select 1 from refunds where payment_id=o.id) then raise exception 'credit_already_refunded'; end if;
  insert into credit_reversals(workspace_id,payment_id,reason) values(r.workspace_id,o.id,reason_);
  update payment_allocations set released_at=now() where payment_id=o.id and released_at is null;
  if correct_amount>0 then
    insert into payments(workspace_id,tenant_id,account_id,source,amount,paid_on,reference,request_id)
      values(r.workspace_id,r.tenant_id,a,'opening_credit',correct_amount,o.paid_on,'opening-balance:'||a||':correction',gen_random_uuid()) returning id into n;
    update credit_reversals set replacement_payment_id=n where payment_id=o.id;
  end if;
  perform app.allocate(r.tenant_id);
  for x in select id from rent_accounts where tenant_id=r.tenant_id loop perform app.refresh_settlement(x.id); end loop;
  return n; end $$;


-- ===== V1.2.3 =====

-- assignment history: individual and common meters alike
create function app.guard_meter_units() returns trigger language plpgsql security definer set search_path=public as $$
declare mt meters; last_ meter_readings; last_day date; billed_to date; row_ meter_units; begin
  if tg_op='DELETE' then row_:=old; else row_:=new; end if;
  select * into mt from meters where id=row_.meter_id for update; perform app.need(mt.workspace_id);
  if tg_op<>'DELETE' and mt.retired_at is not null and tg_op='INSERT' then raise exception 'meter_retired'; end if;
  select * into last_ from meter_readings where meter_id=mt.id order by read_at desc limit 1;
  last_day:=(last_.read_at at time zone 'Asia/Kolkata')::date;
  select max((q.read_at at time zone 'Asia/Kolkata')::date) into billed_to from bill_readings br
    join meter_readings q on q.id=br.to_id join bills b on b.id=br.bill_id join rent_accounts ra on ra.id=b.account_id
    where br.meter_id=mt.id and ra.unit_id=row_.unit_id and b.status='active';
  if not mt.is_common then
    if tg_op='UPDATE' and (new.meter_id,new.unit_id,new.utility,new.property_id) is distinct from (old.meter_id,old.unit_id,old.utility,old.property_id)
     and exists(select 1 from meter_readings where meter_id=old.meter_id) then raise exception 'assignment_history_is_fixed'; end if;
    if tg_op='UPDATE' and lower(new.active) is distinct from lower(old.active) and exists(select 1 from meter_readings where meter_id=old.meter_id)
     then raise exception 'assignment_history_is_fixed'; end if;
    if tg_op='INSERT' then
      if exists(select 1 from meter_units o where o.meter_id=mt.id and o.active && new.active) then raise exception 'meter_already_assigned'; end if;
      if exists(select 1 from bill_readings br join meter_readings q on q.id=br.to_id where br.meter_id=mt.id
           and (q.read_at at time zone 'Asia/Kolkata')::date>=coalesce(lower(new.active),'-infinity')) then raise exception 'assignment_predates_billed_reading'; end if;
    elsif tg_op='UPDATE' then
      -- upper bound is exclusive, so a billed reading on day d needs upper > d
      if upper(new.active) is distinct from upper(old.active) and upper(new.active)<=billed_to then raise exception 'assignment_history_is_fixed'; end if;
    elsif exists(select 1 from bill_readings br join bills b on b.id=br.bill_id join rent_accounts ra on ra.id=b.account_id where br.meter_id=mt.id and ra.unit_id=old.unit_id)
       or exists(select 1 from account_meter_starts x join rent_accounts ra on ra.id=x.account_id where x.meter_id=mt.id and ra.unit_id=old.unit_id)
    then raise exception 'assignment_history_is_fixed'; end if;
    return row_;
  end if;
  if last_.id is null then return row_; end if;
  if exists(select 1 from meter_readings where meter_id=mt.id and read_at<last_.read_at)
     and not exists(select 1 from water_batches where to_id=last_.id) then raise exception 'close_water_period_first'; end if;
  if tg_op='INSERT' then
    if lower(new.active) is null or lower(new.active)<last_day then raise exception 'assignment_predates_reading'; end if;
  elsif tg_op='UPDATE' then
    if coalesce(upper(new.active),'infinity')<last_day then raise exception 'assignment_history_is_fixed'; end if;
    perform app.need_water_closed(old.unit_id,app.today());
    if tg_op='UPDATE' and (new.meter_id,new.unit_id,new.utility,new.property_id) is distinct from (old.meter_id,old.unit_id,old.utility,old.property_id)
     and exists(select 1 from meter_readings where meter_id=old.meter_id) then raise exception 'assignment_history_is_fixed'; end if;
    if tg_op='UPDATE' and lower(new.active) is distinct from lower(old.active) and exists(select 1 from meter_readings where meter_id=old.meter_id)
     then raise exception 'assignment_history_is_fixed'; end if;
  else
    if exists(select 1 from water_batches b where b.meter_id=mt.id and daterange(b.period_start,b.period_end) && old.active) then raise exception 'assignment_history_is_fixed'; end if;
  end if;
  return row_; end $$;

create trigger close_first before insert or update or delete on meter_units for each row execute function app.guard_meter_units();

create function app.guard_meter() returns trigger language plpgsql security definer set search_path=public as $$
declare used boolean; begin
  used:=exists(select 1 from meter_readings where meter_id=old.id) or exists(select 1 from meter_units where meter_id=old.id);
  if used and (new.utility,new.is_common,new.property_id,new.workspace_id) is distinct from (old.utility,old.is_common,old.property_id,old.workspace_id)
    then raise exception 'meter_identity_is_fixed'; end if;
  if new.retired_at is distinct from old.retired_at then
    if old.retired_at is not null and used then raise exception 'meter_retirement_is_final'; end if;
    if new.retired_at is not null then
      if new.retired_at<(select max(read_at) from meter_readings where meter_id=old.id) then raise exception 'retirement_predates_reading'; end if;
      if exists(select 1 from meter_units where meter_id=old.id and (upper_inf(active) or upper(active)>(new.retired_at at time zone 'Asia/Kolkata')::date+1))
        then raise exception 'end_assignments_first'; end if;
    end if;
  end if; return new; end $$;
create trigger identity before update on meters for each row execute function app.guard_meter();

create function reverse_final_bill(b uuid,reason_ text,new_rent numeric,new_other numeric default 0,new_prepaid numeric default 0)
returns uuid language plpgsql security definer set search_path=public as $$
declare ob bills; r rent_accounts; nb uuid; rv uuid; tr account_transfers; tbill uuid; used numeric; avail numeric; p record; begin
  select * into ob from bills where id=b; select * into r from rent_accounts where id=ob.account_id;
  if r.id is null or not app.is_owner(r.workspace_id) then raise exception 'owner_only' using errcode='42501'; end if;
  perform app.lock_tenant(r.tenant_id);
  select * into ob from bills where id=b;
  if ob.kind<>'final' or ob.status<>'active' then raise exception 'not_reversible'; end if;
  if nullif(trim(reason_),'') is null then raise exception 'reason_required'; end if;
  if new_rent<0 or new_other<0 then raise exception 'invalid_amount'; end if;
  if ob.period_start is null and new_rent<>0 then raise exception 'final_rent_must_be_zero'; end if;
  insert into bill_reversals(workspace_id,bill_id,reason,water_snapshot)
    values(r.workspace_id,b,reason_,(select jsonb_agg(to_jsonb(s)) from water_shares s where s.bill_id=b)) returning id into rv;
  select * into tr from account_transfers where final_bill_id=b and reversal_id is null;
  if tr.id is not null then
    select id into tbill from bills where transfer_id=tr.id and status='active';
    if exists(select 1 from payment_allocations al join payments x on x.id=al.payment_id
        where al.bill_id=tbill and al.released_at is null and x.source in('deposit','transfer')) then raise exception 'reverse_the_later_settlement_first'; end if;
  end if;
  -- compensate every non-cash entry this final bill created
  for p in select id from payments where (origin_bill_id=b or (tr.id is not null and transfer_id=tr.id))
      and not exists(select 1 from credit_reversals c where c.payment_id=payments.id) loop
    if exists(select 1 from refunds where payment_id=p.id) then raise exception 'credit_already_refunded'; end if;
    insert into credit_reversals(workspace_id,payment_id,bill_reversal_id,reason) values(r.workspace_id,p.id,rv,reason_);
    update payment_allocations set released_at=now(),reversal_id=rv where payment_id=p.id and released_at is null;
  end loop;
  update payment_allocations set released_at=now(),reversal_id=rv where bill_id in(b,tbill) and released_at is null;
  if tbill is not null then update bills set status='cancelled',cancel_reason='reversal: '||reason_ where id=tbill; end if;
  if tr.id is not null then update account_transfers set reversal_id=rv where id=tr.id; end if;
  update bills set status='cancelled',cancel_reason='reversal: '||reason_ where id=b;
  -- replacement keeps the measured utilities and only restates landlord-entered amounts
  nb:=app.new_bill(r.id,'final',ob.bill_date);
  update bills set period_start=ob.period_start,period_end=ob.period_end,rent_policy=ob.rent_policy where id=nb;
  perform app.line(nb,'rent',new_rent);
  insert into bill_lines(workspace_id,bill_id,kind,amount,units,rate,note)            -- hand-entered utility amounts
    select workspace_id,nb,kind,amount,units,rate,note from bill_lines where bill_id=b and kind in('electricity','water') and units is null and water_share_id is null;
  perform app.meter_lines(nb,r.id,m.utility,br.meter_id,br.from_id,br.to_id) from bill_readings br join meters m on m.id=br.meter_id where br.bill_id=b;
  insert into bill_lines(workspace_id,bill_id,kind,amount,units,rate,note,water_share_id,reading_from,reading_to)
    select s.workspace_id,nb,'water',coalesce(s.override_amount,s.amount),s.units,s.rate,case when s.estimated then 'estimated allocation' end,s.id,w.period_start,w.period_end
    from water_shares s join water_batches w on w.id=s.batch_id where s.bill_id=b;
  if new_other>0 then perform app.line(nb,'other',new_other); end if;
  insert into bill_readings select nb,meter_id,from_id,to_id from bill_readings where bill_id=b;
  update water_shares set bill_id=nb where bill_id=b;
  update bill_reversals set replacement_bill_id=nb where id=rv;
  -- after a room change the restated debt must move BEFORE freed money is reallocated
  if tr.id is null then perform app.allocate(r.tenant_id); end if;
  perform app.add_prepaid(r.id,new_prepaid,r.exited_on,nb);
  if tr.id is null then perform app.allocate(r.tenant_id); end if;
  if tr.id is not null then
    update rent_accounts set refund_due=greatest(0,deposit-coalesce((select sum(amount) from deposit_refunds where account_id=r.id),0)) where id=r.id;
    perform app.move_balance(r.id,tr.to_account,tr.transferred_on,nb);
    perform app.allocate(r.tenant_id);
  else
    avail:=greatest(0,r.deposit-coalesce((select sum(amount) from deposit_refunds where account_id=r.id),0));
    used:=least(app.account_due(r.id),avail);
    perform app.credit_account(r.id,used,'deposit',r.exited_on,nb);
    update rent_accounts set refund_due=avail-used where id=r.id;
  end if;
  perform app.refresh_settlement(r.id);
  return nb; end $$;

-- Owner: repair a wrong reading that only this final bill depends on, then restate the bill
create function correct_final_reading(b uuid,reading uuid,new_value numeric,reason_ text) returns uuid language plpgsql security definer set search_path=public as $$
declare ob bills; rd meter_readings; rent_ numeric; oth numeric; pre numeric; begin
  select * into ob from bills where id=b;
  if ob.id is null or not app.is_owner(ob.workspace_id) then raise exception 'owner_only' using errcode='42501'; end if;
  perform app.lock_tenant((select tenant_id from rent_accounts where id=ob.account_id));
  if ob.kind<>'final' or ob.status<>'active' then raise exception 'not_reversible'; end if;
  if nullif(trim(reason_),'') is null then raise exception 'reason_required'; end if;
  select * into rd from meter_readings where id=reading; perform 1 from meters where id=rd.meter_id for update;
  if not exists(select 1 from bill_readings where bill_id=b and reading in(from_id,to_id)) then raise exception 'reading_not_on_this_bill'; end if;
  if exists(select 1 from meters where id=rd.meter_id and is_common) then raise exception 'common_meter_use_share_correction'; end if;
  if exists(select 1 from bill_readings br join bills x on x.id=br.bill_id where x.status='active' and x.id<>b and reading in(br.from_id,br.to_id))
    then raise exception 'other_bills_depend_on_reading'; end if;
  if new_value<coalesce((select value from meter_readings where meter_id=rd.meter_id and read_at<rd.read_at order by read_at desc limit 1),0)
     or new_value>(select value from meter_readings where meter_id=rd.meter_id and read_at>rd.read_at order by read_at limit 1)
    then raise exception 'reading_out_of_sequence'; end if;
  select coalesce(sum(amount) filter(where kind='rent'),0), coalesce(sum(amount) filter(where kind='other'),0) into rent_,oth from bill_lines where bill_id=b;
  select coalesce(sum(amount),0) into pre from payments p where origin_bill_id=b and source='prepaid_adjustment' and not exists(select 1 from credit_reversals c where c.payment_id=p.id);
  insert into reading_corrections(workspace_id,reading_id,old_value,new_value,reason) values(rd.workspace_id,reading,rd.value,new_value,reason_);
  update meter_readings set value=new_value where id=reading;
  return reverse_final_bill(b,reason_,rent_,oth,pre); end $$;
-- Owner: restate one tenant's shared-water share on a final bill. Other tenants' shares do not change.

-- workspace lifecycle (Owner only). Deletion hides and locks; financial records are retained.
create function transfer_ownership(w uuid,new_owner uuid) returns void language plpgsql security definer set search_path=public as $$
begin
  perform 1 from workspaces where id=w for update;
  if not app.is_owner(w) then raise exception 'owner_only' using errcode='42501'; end if;
  if not exists(select 1 from workspace_members where workspace_id=w and user_id=new_owner and role='co_owner') then raise exception 'new_owner_must_be_co_owner'; end if;
  delete from workspace_members where workspace_id=w and user_id=new_owner;
  update workspace_members set role='co_owner' where workspace_id=w and user_id=auth.uid();
  insert into workspace_members values(w,new_owner,'owner');
  update workspaces set owner_id=new_owner where id=w; end $$;
create function restore_workspace(w uuid) returns void language plpgsql security definer set search_path=public as $$
begin update workspaces set deleted_at=null,deleted_by=null where id=w and owner_id=auth.uid() and deleted_at is not null;
  if not found then raise exception 'not_authorised' using errcode='42501'; end if; end $$;


-- ===== V1.2.4 =====
alter table refunds alter column mode set not null, alter column refunded_on set not null;
alter table deposit_refunds alter column mode set not null, alter column refunded_on set not null;
create function set_departure(a uuid,on_ date) returns void language plpgsql security definer set search_path=public as $$
declare r rent_accounts; begin
  select * into r from rent_accounts where id=a; perform app.lock_tenant(r.tenant_id);
  select * into r from rent_accounts where id=a;
  if r.status<>'active' or on_>app.today() or on_<r.billing_anchor or r.departure_on is not null then raise exception 'invalid_change'; end if;
  if exists(select 1 from water_shares s join water_batches b on b.id=s.batch_id where s.account_id=a and b.period_end>on_) then raise exception 'water_period_frozen'; end if;
  update rent_accounts set departure_on=on_, departure_snapshot=(select jsonb_agg(jsonb_build_object('occupants',occupants,'during',during::text) order by lower(during))
      from unit_occupancy where account_id=a) where id=a;
  delete from unit_occupancy where account_id=a and lower(during)>=on_;
  update unit_occupancy set during=daterange(lower(during),on_) where account_id=a and (upper_inf(during) or upper(during)>on_); end $$;
create function cancel_departure(a uuid) returns void language plpgsql security definer set search_path=public as $$
declare r rent_accounts; begin
  select * into r from rent_accounts where id=a; perform app.lock_tenant(r.tenant_id);
  select * into r from rent_accounts where id=a;
  if r.status<>'active' or r.departure_on is null then raise exception 'invalid_change'; end if;
  if exists(select 1 from meter_units mu join water_batches b on b.meter_id=mu.meter_id where mu.unit_id=r.unit_id and b.period_end>r.departure_on)
    then raise exception 'water_period_frozen'; end if;
  delete from unit_occupancy where account_id=a;
  insert into unit_occupancy(workspace_id,unit_id,account_id,occupants,during)
    select r.workspace_id,r.unit_id,a,(x->>'occupants')::int,(x->>'during')::daterange from jsonb_array_elements(r.departure_snapshot) x;
  update rent_accounts set departure_on=null,departure_snapshot=null where id=a; end $$;

create function close_common_water(m uuid,allow_estimate boolean default false) returns uuid language plpgsql security definer set search_path=public as $$
declare mt meters; f meter_readings; t meter_readings; fd date; td date; bid uuid; est boolean; s record; ids uuid[]; days int[]; parts numeric[]; rt numeric; rr numeric;
begin
  select * into mt from meters where id=m and is_common for update; perform app.need(mt.workspace_id);
  select r.* into f from water_batches x join meter_readings r on r.id=x.to_id where x.meter_id=m order by r.read_at desc limit 1;
  if f.id is null then select * into f from meter_readings where meter_id=m order by read_at limit 1; end if;
  fd:=(f.read_at at time zone 'Asia/Kolkata')::date;
  select * into t from meter_readings where meter_id=m and (read_at at time zone 'Asia/Kolkata')::date>fd order by read_at limit 1;
  if t.id is null then raise exception 'no_new_reading'; end if;
  td:=(t.read_at at time zone 'Asia/Kolkata')::date;
  select exists(select 1 from meter_units mu left join unit_occupancy o on o.unit_id=mu.unit_id
     cross join lateral unnest(array[lower(o.during),upper(o.during),lower(mu.active),upper(mu.active)]) d
     where mu.meter_id=m and mu.active && daterange(fd,td) and d>fd and d<td) into est;
  if est and not allow_estimate then raise exception 'occupancy_changed_without_reading'; end if;
  select array_agg(x.account_id order by x.account_id), array_agg(x.d order by x.account_id) into ids,days from (
    select o.account_id, sum(o.occupants*(upper(o.during*mu.active*daterange(fd,td))-lower(o.during*mu.active*daterange(fd,td))))::int d
    from unit_occupancy o join meter_units mu on mu.unit_id=o.unit_id and mu.meter_id=m
    where not isempty(o.during*mu.active*daterange(fd,td)) group by o.account_id) x;
  if exists(select 1 from rent_accounts where id=any(ids) and status<>'active') then raise exception 'settled_account_would_be_charged'; end if;
  -- the rate in force when this segment opened
  select amount into rt from rate_history where property_id=mt.property_id and account_id is null and kind='water_rate' and effective_at<=f.read_at
    order by effective_at desc,created_at desc limit 1;
  insert into water_batches(workspace_id,property_id,meter_id,from_id,to_id,total_units,period_start,period_end,rate)
    values(mt.workspace_id,mt.property_id,m,f.id,t.id,t.value-f.value,fd,td,rt) returning id into bid;
  if ids is null then
    insert into water_variances(workspace_id,batch_id,units,amount,reason) values(mt.workspace_id,bid,t.value-f.value,round((t.value-f.value)*rt,2),'vacant period');
    return bid; end if;
  parts:=app.split(t.value-f.value,days,3);
  for i in 1..array_length(ids,1) loop
    select * into s from rent_accounts where id=ids[i]; rr:=app.rate(s.id,'water_rate',f.read_at);
    insert into water_shares(workspace_id,batch_id,account_id,occupants,occupant_days,units,rate,amount,estimated)
      values(mt.workspace_id,bid,ids[i],s.occupants,days[i],parts[i],rr,round(parts[i]*rr,2),est);
  end loop;
  return bid; end $$;

-- Owner: restate one share; the difference is booked to the property, never to other tenants
create function correct_final_water_share(b uuid,share uuid,new_units numeric,reason_ text) returns uuid language plpgsql security definer set search_path=public as $$
declare ob bills; s water_shares; amt numeric; old_amt numeric; rent_ numeric; oth numeric; pre numeric; begin
  select * into ob from bills where id=b;
  if ob.id is null or not app.is_owner(ob.workspace_id) then raise exception 'owner_only' using errcode='42501'; end if;
  perform app.lock_tenant((select tenant_id from rent_accounts where id=ob.account_id));
  if ob.kind<>'final' or ob.status<>'active' then raise exception 'not_reversible'; end if;
  if nullif(trim(reason_),'') is null then raise exception 'reason_required'; end if;
  select * into s from water_shares where id=share and bill_id=b for update;
  if s.id is null or s.units is null then raise exception 'share_not_on_this_bill'; end if;
  if new_units is null or new_units<0 then raise exception 'invalid_units'; end if;
  amt:=round(new_units*s.rate,2); old_amt:=coalesce(s.override_amount,s.amount);
  insert into share_corrections(workspace_id,share_id,old_units,new_units,old_amount,new_amount,reason) values(s.workspace_id,share,s.units,new_units,old_amt,amt,reason_);
  insert into water_variances(workspace_id,batch_id,share_id,units,amount,reason) values(s.workspace_id,s.batch_id,share,s.units-new_units,old_amt-amt,reason_);
  update water_shares set units=new_units,amount=amt,override_amount=null where id=share;
  select coalesce(sum(amount) filter(where kind='rent'),0), coalesce(sum(amount) filter(where kind='other'),0) into rent_,oth from bill_lines where bill_id=b;
  select coalesce(sum(amount),0) into pre from payments p where origin_bill_id=b and source='prepaid_adjustment' and not exists(select 1 from credit_reversals c where c.payment_id=p.id);
  return reverse_final_bill(b,reason_,rent_,oth,pre); end $$;
create view water_reconciliation with(security_invoker=true) as
select w.id batch_id,w.workspace_id,w.property_id,w.total_units,
  coalesce((select sum(units) from water_shares where batch_id=w.id),0) tenant_units,
  coalesce((select sum(units) from water_variances where batch_id=w.id),0) variance_units,
  w.total_units-coalesce((select sum(units) from water_shares where batch_id=w.id),0)-coalesce((select sum(units) from water_variances where batch_id=w.id),0) unexplained_units
from water_batches w where w.total_units is not null;

-- deposits
create function app.deposit_left(a uuid) returns numeric language sql stable set search_path=public as $$
  select (select deposit from rent_accounts where id=a)
   - coalesce((select sum(amount) from payments p where account_id=a and source='deposit' and not exists(select 1 from credit_reversals c where c.payment_id=p.id)),0)
   - coalesce((select sum(amount) from deposit_refunds where account_id=a),0) $$;
create function record_deposit(a uuid,amt numeric,mode_ text,on_ date,req uuid,ref text default null) returns void language plpgsql security definer set search_path=public as $$
declare r rent_accounts; x deposit_entries; begin
  select * into r from rent_accounts where id=a; perform app.lock_tenant(r.tenant_id);
  select * into r from rent_accounts where id=a;
  select * into x from deposit_entries where request_id=req;
  if found then if (x.account_id,x.amount,x.mode,x.entry_date,x.reference) is not distinct from (a,amt,mode_,on_,ref) then return; end if; raise exception 'request_id_reused'; end if;
  if r.status<>'active' then raise exception 'deposit_locked_after_exit'; end if;
  if amt<=0 or amt<>round(amt,2) or mode_ is null or on_>app.today() then raise exception 'invalid_deposit'; end if;
  insert into deposit_entries(workspace_id,account_id,kind,amount,mode,entry_date,reference,request_id) values(r.workspace_id,a,'receipt',amt,mode_,on_,ref,req);
  update rent_accounts set deposit=deposit+amt where id=a; end $$;
create function adjust_deposit(a uuid,delta numeric,reason_ text,req uuid) returns void language plpgsql security definer set search_path=public as $$
declare r rent_accounts; begin
  select * into r from rent_accounts where id=a;
  if r.id is null or not app.is_owner(r.workspace_id) then raise exception 'owner_only' using errcode='42501'; end if;
  perform app.lock_tenant(r.tenant_id);
  if exists(select 1 from deposit_entries where request_id=req and account_id=a and amount=delta) then return; end if;
  if nullif(trim(reason_),'') is null then raise exception 'reason_required'; end if;
  if delta=0 or delta<>round(delta,2) or app.deposit_left(a)+delta<0 then raise exception 'invalid_deposit'; end if;
  insert into deposit_entries(workspace_id,account_id,kind,amount,entry_date,reason,request_id) values(r.workspace_id,a,'adjustment',delta,app.today(),reason_,req);
  update rent_accounts set deposit=deposit+delta where id=a;
  if r.status<>'active' then                                    -- dues are paid from the deposit before anything is refundable
    perform app.credit_account(a,least(app.account_due(a),app.deposit_left(a)),'deposit',app.today());
    update rent_accounts set refund_due=app.deposit_left(a) where id=a; perform app.refresh_settlement(a); end if; end $$;

create function app.refresh_settlement(a uuid) returns void language plpgsql set search_path=public as $$
declare r rent_accounts; s text; begin
  select * into r from rent_accounts where id=a;
  if r.status='active' then return; end if;
  s:=case when app.account_due(a)>0 or r.refund_due>0 or (app.last_account(a) and app.advance(r.tenant_id)>0) then 'settlement_pending' else 'closed' end;
  update rent_accounts set status=s where id=a;
  if s='settlement_pending' then update tenant_profiles set archived_at=null where id=r.tenant_id; end if; end $$;

create function settle_account(a uuid,mode_ text default null,on_ date default null,ref text default null,req uuid default gen_random_uuid())
returns numeric language plpgsql security definer set search_path=public as $$
declare r rent_accounts; due numeric; adv numeric:=0; p record; f numeric; begin
  select * into r from rent_accounts where id=a; perform app.lock_tenant(r.tenant_id);
  select * into r from rent_accounts where id=a;
  if r.status<>'settlement_pending' then return 0; end if;
  if app.unresolved_water(r.tenant_id) then raise exception 'unbilled_water'; end if;
  perform app.need_account_water(a,r.exited_on);
  on_:=coalesce(on_,app.today()); if on_>app.today() then raise exception 'future_date'; end if;
  if on_<r.exited_on then raise exception 'invalid_refund_date'; end if;
  due:=app.account_due(a); if app.last_account(a) then adv:=app.advance(r.tenant_id); end if;
  if adv>0 and exists(select 1 from payments where tenant_id=r.tenant_id and app.is_credit(source) and app.free(id)>0 and paid_on>on_) then raise exception 'invalid_refund_date'; end if;
  if (due>0 or r.refund_due>0 or adv>0) and mode_ is null then raise exception 'payment_mode_required'; end if;
  if due>0 then perform record_payment(r.tenant_id,due,mode_,on_,req,a,ref); end if;
  if r.refund_due>0 then
    if r.refund_due>app.deposit_left(a) then raise exception 'exceeds_deposit'; end if;
    insert into deposit_refunds(workspace_id,account_id,amount,mode,refunded_on,reference) values(r.workspace_id,a,r.refund_due,mode_,on_,ref); end if;
  if adv>0 then for p in select id from payments where tenant_id=r.tenant_id and app.is_credit(source) loop
      f:=app.free(p.id); if f>0 then insert into refunds(workspace_id,payment_id,amount,request_id,mode,refunded_on,reference)
        values(r.workspace_id,p.id,f,gen_random_uuid(),mode_,on_,ref); end if; end loop; end if;
  update rent_accounts set status='closed',refund_due=0 where id=a;
  perform app.maybe_archive(r.tenant_id);
  return due-r.refund_due-adv; end $$;

create function deactivate_workspace(w uuid,confirm_name text) returns void language plpgsql security definer set search_path=public as $$
begin
  perform 1 from workspaces where id=w for update;
  if not app.is_owner(w) then raise exception 'owner_only' using errcode='42501'; end if;
  if confirm_name is distinct from (select name from workspaces where id=w) then raise exception 'name_does_not_match'; end if;
  update portal_links set revoked_at=now() where workspace_id=w and revoked_at is null;
  update invitations set revoked_at=now() where workspace_id=w and accepted_at is null and revoked_at is null;
  update workspaces set deleted_at=now(),deleted_by=auth.uid() where id=w; end $$;

create or replace view cash_flow with(security_invoker=true) as
  select workspace_id,paid_on as on_date,'collection' as direction,mode,amount from payments where source='received' and incorrect_reason is null
  union all select workspace_id,entry_date,'collection',mode,amount from deposit_entries where kind='receipt'
  union all select workspace_id,refunded_on,'refund',mode,amount from refunds
  union all select workspace_id,refunded_on,'refund',mode,amount from deposit_refunds;

create function portal_view(hash text) returns jsonb language sql security definer set search_path=public as $$
  select jsonb_build_object('name',t.full_name,'upi_id',w.upi_id,'upi_name',w.upi_name,
   'accounts',(select jsonb_agg(jsonb_build_object('unit',u.name,'due',app.account_due(a.id),
       'bills',(select jsonb_agg(jsonb_build_object('date',b.bill_date,'due_date',b.due_date,'total',app.bill_total(b.id),'paid',app.bill_paid(b.id),
           'lines',(select jsonb_agg(jsonb_build_object('kind',l.kind,'amount',l.amount,'units',l.units,'rate',l.rate,'reading_from',l.reading_from,'reading_to',l.reading_to)) from bill_lines l where l.bill_id=b.id)) order by b.bill_date)
          from bills b where b.account_id=a.id and b.status='active')))
     from rent_accounts a join units u on u.id=a.unit_id where a.tenant_id=t.id),
   'transactions',(select jsonb_agg(jsonb_build_object('date',x.d,'type',x.k,'amount',x.amount,'mode',x.mode) order by x.d) from (
       select paid_on d,'payment' k,amount,mode from payments where tenant_id=t.id and source='received' and incorrect_reason is null
       union all select r.refunded_on,'refund',r.amount,r.mode from refunds r join payments p on p.id=r.payment_id where p.tenant_id=t.id
       union all select e.entry_date,'deposit',e.amount,e.mode from deposit_entries e join rent_accounts a on a.id=e.account_id where a.tenant_id=t.id and e.kind='receipt'
       union all select d.refunded_on,'deposit_refund',d.amount,d.mode from deposit_refunds d join rent_accounts a on a.id=d.account_id where a.tenant_id=t.id) x))
  from portal_links l join tenant_profiles t on t.id=l.tenant_id join workspaces w on w.id=t.workspace_id
  where l.token_hash=hash and l.revoked_at is null and t.archived_at is null and w.deleted_at is null $$;

-- seed and guard
create function app.seed_prices() returns trigger language plpgsql security definer set search_path=public as $$
begin
  if tg_table_name='properties' then
    insert into rate_history(workspace_id,property_id,kind,amount) values(new.workspace_id,new.id,'elec_rate',new.elec_rate),(new.workspace_id,new.id,'water_rate',new.water_rate);
  elsif tg_op='INSERT' then insert into rate_history(workspace_id,unit_id,kind,amount) values(new.workspace_id,new.id,'elec_fixed',new.elec_fixed);
  elsif new.elec_fixed<>old.elec_fixed then insert into rate_history(workspace_id,unit_id,kind,amount,effective_from) values(new.workspace_id,new.id,'elec_fixed',new.elec_fixed,app.today()+1);
  end if; return null; end $$;
create trigger seed after insert on properties for each row execute function app.seed_prices();
create trigger seed after insert or update on units for each row execute function app.seed_prices();
create function app.guard_unit() returns trigger language plpgsql security definer set search_path=public as $$
declare active_ boolean; begin
  active_:=exists(select 1 from rent_accounts where unit_id=old.id and status='active');
  if (new.property_id,new.floor_id,new.scope) is distinct from (old.property_id,old.floor_id,old.scope)
     and (exists(select 1 from rent_accounts where unit_id=old.id) or exists(select 1 from meter_units where unit_id=old.id)) then raise exception 'unit_structure_is_fixed'; end if;
  if active_ and (new.elec_mode,new.water_mode) is distinct from (old.elec_mode,old.water_mode) then raise exception 'unit_occupied'; end if;
  if active_ and new.archived_at is not null and old.archived_at is null then raise exception 'unit_occupied'; end if;
  return new; end $$;
create trigger structure before update on units for each row execute function app.guard_unit();
create function app.guard_structure() returns trigger language plpgsql security definer set search_path=public as $$
begin if new.structure<>old.structure and exists(select 1 from units where property_id=old.id and archived_at is null and
     case new.structure when 'entire' then scope<>'building' when 'floor' then scope<>'floor' when 'room' then scope<>'room' else scope='building' end)
  then raise exception 'structure_conflicts_with_units'; end if; return new; end $$;
create trigger structure before update on properties for each row execute function app.guard_structure();

-- ===== permissions: applied LAST, so every function created above is covered =====
revoke update on workspaces from authenticated; grant update(name) on workspaces to authenticated;
revoke insert,update on tenant_profiles,tenant_phones from authenticated;
grant update(full_name,language,address,occupation,emergency_contact,notes) on tenant_profiles to authenticated;
revoke update on rent_accounts from authenticated;   -- every change goes through a function
revoke all on water_reconciliation from anon,authenticated; grant select on water_reconciliation to authenticated;
do $$ declare t text; f record; begin
  foreach t in array array['account_transfers','tenant_verifications','reading_corrections','bill_reversals','credit_reversals','share_corrections','rate_history','deposit_entries','water_variances'] loop
    execute format('revoke all on %I from anon,authenticated',t);
    execute format('alter table %I enable row level security',t);
    execute format('grant select on %I to authenticated',t);
    execute format('create policy member_read on %I for select to authenticated using(app.member(workspace_id))',t);
    if not exists(select 1 from pg_trigger where tgrelid=t::regclass and tgname='audit') then execute format('create trigger audit after insert or update or delete on %I for each row execute function app.audit()',t); end if;
  end loop;
  revoke all on cash_flow from anon,authenticated; grant select on cash_flow to authenticated;
  for f in select p.oid::regprocedure sig, p.prosecdef from pg_proc p join pg_namespace n on n.oid=p.pronamespace
     where n.nspname in('public','app') and not exists(select 1 from pg_depend d where d.objid=p.oid and d.deptype='e') loop
    execute format('revoke execute on function %s from public,anon,authenticated,service_role',f.sig);
    if f.prosecdef then execute format('alter function %s set search_path=public,pg_temp',f.sig); end if;
  end loop;
  grant execute on function app.member(uuid) to authenticated;
  for f in select p.oid::regprocedure sig from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in
    ('create_workspace','invite_co_owner','accept_invitation','add_account','add_reading','set_property_rates','split_water_amount','override_water',
     'generate_bill','record_payment','edit_payment','mark_incorrect','edit_bill','cancel_bill','refund_advance','set_rent_policy','exit_preview',
     'close_common_water','set_occupants','exit_account','transfer_unit','set_departure','cancel_departure','correct_final_reading','correct_final_water_share','transfer_ownership','deactivate_workspace','restore_workspace','set_rent','set_account_rates','record_deposit','adjust_deposit','reverse_final_bill','correct_opening_credit','settle_account','register_tenant','change_phone',
     'reading_impact','correct_reading','revoke_portal_link','set_upi') loop
    execute format('grant execute on function %s to authenticated',f.sig); end loop;
  for f in select p.oid::regprocedure sig from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in
    ('portal_view','portal_issue','portal_current','portal_rate_hit') loop
    execute format('grant execute on function %s to service_role',f.sig); end loop;
end $$;
-- future objects get nothing until granted (applies to objects created by the role that runs these scripts)
alter default privileges revoke execute on functions from public;
alter default privileges in schema public revoke all on tables from anon,authenticated,service_role;
alter default privileges in schema public revoke all on sequences from anon,authenticated,service_role;
alter default privileges in schema public revoke all on functions from anon,authenticated,service_role;

-- ===== V1.2.5 (identical to upgrade_v1.2.4_to_v1.2.5.sql) =====
-- TMS Universal V1.2.4 -> V1.2.5. Additive only: no table or column is dropped, no financial row is changed.
-- Run once, in one transaction, as the SAME role that created V1.2.4:  psql --single-transaction -v ON_ERROR_STOP=1 -f <this file>
-- The identical text is appended to 04_decisions.sql for fresh installs.

-- ===== schema =====
alter table bills drop constraint bills_kind_check, add constraint bills_kind_check check(kind in('cycle','opening','transfer','final','adjustment'));
alter table payments drop constraint payments_source_check, add constraint payments_source_check
  check(source in('received','deposit','transfer','opening_credit','prepaid_adjustment','correction_credit'));
alter table share_corrections alter column new_units drop not null;
alter table deposit_entries add column request_fingerprint jsonb;
alter table meter_units add column closing_reading_id uuid references meter_readings;

create table correction_requests(request_id uuid primary key, workspace_id uuid not null references workspaces, fingerprint jsonb not null,
  result jsonb, created_by uuid default auth.uid(), created_at timestamptz not null default now());
create table financial_corrections(id uuid primary key default gen_random_uuid(), workspace_id uuid not null references workspaces,
  request_id uuid not null references correction_requests, account_id uuid not null references rent_accounts, original_bill_id uuid not null references bills,
  charge_kind text not null check(charge_kind in('rent','electricity','water','maintenance','other')), amount numeric(12,2) not null check(amount<>0),
  adjustment_bill_id uuid references bills, credit_payment_id uuid references payments, reason text not null check(length(trim(reason))>0),
  created_by uuid not null default auth.uid(), created_at timestamptz not null default clock_timestamp());
create table meter_replacements(id uuid primary key default gen_random_uuid(), workspace_id uuid not null references workspaces,
  request_id uuid not null references correction_requests, unit_id uuid not null references units, old_meter_id uuid not null references meters,
  new_meter_id uuid not null references meters, replaced_on date not null, closing_reading_id uuid not null references meter_readings,
  opening_reading_id uuid not null references meter_readings, reason text not null check(length(trim(reason))>0),
  replaced_by uuid not null default auth.uid(), created_at timestamptz not null default now());
comment on column rent_accounts.departure_on is 'First day NOT occupied. A tenant who stays all of 10 December has departure_on = 11 December.';

-- manual shares overridden before V1.2.5 had no variance row
insert into water_variances(workspace_id,batch_id,share_id,amount,reason)
  select s.workspace_id,s.batch_id,s.id,s.amount-s.override_amount,'override recorded before V1.2.5'
  from water_shares s join water_batches b on b.id=s.batch_id
  where b.total_amount is not null and s.override_amount is not null and s.override_amount<>s.amount
    and not exists(select 1 from water_variances v where v.share_id=s.id);

-- ===== P0.1 refund dates: one rule for every refund path =====
-- Account-linked money: that account's exit date. Profile-level money: the latest exit date, but only once no account is active.
create function app.refund_floor(pid uuid) returns date language sql stable set search_path=public,pg_temp as $$
  select greatest(p.paid_on, case
     when p.account_id is not null then (select exited_on from rent_accounts where id=p.account_id)
     when not exists(select 1 from rent_accounts where tenant_id=p.tenant_id and status='active')
       then (select max(exited_on) from rent_accounts where tenant_id=p.tenant_id) end)
  from payments p where p.id=pid $$;
create function app.guard_refund_date() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin if new.refunded_on<app.refund_floor(new.payment_id) or new.refunded_on>app.today() then raise exception 'invalid_refund_date'; end if; return new; end $$;
create trigger refund_date before insert on refunds for each row execute function app.guard_refund_date();

-- ===== corrections: shared machinery =====
create or replace function app.is_credit(src text) returns boolean language sql immutable as
$$ select src in('received','opening_credit','prepaid_adjustment','correction_credit') $$;

-- returns the stored result for an identical retry, null for a new request; concurrent duplicates wait on the row lock
create function app.claim(req uuid,w uuid,fp jsonb) returns jsonb language plpgsql set search_path=public,pg_temp as $$
declare x correction_requests; begin
  if req is null then raise exception 'request_id_required'; end if;
  insert into correction_requests(request_id,workspace_id,fingerprint) values(req,w,fp) on conflict(request_id) do nothing;
  select * into x from correction_requests where request_id=req for update;
  if x.workspace_id<>w or x.fingerprint<>fp then raise exception 'request_id_reused'; end if;
  return x.result; end $$;

-- append-only money effect of a correction. amt>0: tenant owes more. amt<0: tenant is owed.
create function app.post_adjustment(a uuid,orig uuid,kind_ text,amt numeric,reason_ text,req uuid) returns void
language plpgsql set search_path=public,pg_temp as $$
declare r rent_accounts; b uuid; p uuid; o record; begin
  if amt=0 then return; end if;
  select * into r from rent_accounts where id=a;
  if amt>0 then
    b:=app.new_bill(a,'adjustment',app.today()); perform app.line(b,kind_,amt); update bill_lines set note='correction: '||reason_ where bill_id=b;
  else
    insert into payments(workspace_id,tenant_id,account_id,source,amount,paid_on,reference,request_id)
      values(r.workspace_id,r.tenant_id,a,'correction_credit',-amt,app.today(),'correction:'||orig,gen_random_uuid()) returning id into p;
  end if;
  insert into financial_corrections(workspace_id,request_id,account_id,original_bill_id,charge_kind,amount,adjustment_bill_id,credit_payment_id,reason)
    values(r.workspace_id,req,a,orig,kind_,amt,b,p,reason_);
  perform app.allocate(r.tenant_id);
  if r.status<>'active' then
    perform app.credit_account(a,least(app.account_due(a),greatest(app.deposit_left(a),0)),'deposit',app.today());
    update rent_accounts set refund_due=greatest(app.deposit_left(a),0) where id=a;
  end if;
  for o in select id from rent_accounts where tenant_id=r.tenant_id and status<>'active' loop perform app.refresh_settlement(o.id); end loop;
end $$;

-- ===== P0.3 / P0.4: correct any charge on any live bill, whatever happened to the money since =====
create function correct_bill_charge(b uuid,kind_ text,correct_amount numeric,reason_ text,req uuid) returns numeric
language plpgsql security definer set search_path=public,pg_temp as $$
declare ob bills; t uuid; prior jsonb; cur numeric; diff numeric; begin
  select * into ob from bills where id=b;
  if ob.id is null or not app.is_owner(ob.workspace_id) then raise exception 'owner_only' using errcode='42501'; end if;
  select tenant_id into t from rent_accounts where id=ob.account_id; perform app.lock_tenant(t);
  prior:=app.claim(req,ob.workspace_id,jsonb_build_object('op','charge','bill',b,'kind',kind_,'amount',correct_amount::numeric(12,2),'reason',reason_));
  if prior is not null then return (prior->>'difference')::numeric; end if;
  select * into ob from bills where id=b;
  if ob.status<>'active' or ob.kind not in('cycle','final') then raise exception 'not_correctable'; end if;
  if nullif(trim(reason_),'') is null then raise exception 'reason_required'; end if;
  if kind_ not in('rent','electricity','water','maintenance','other') or correct_amount is null or correct_amount<0 or correct_amount<>round(correct_amount,2)
    then raise exception 'invalid_amount'; end if;
  if kind_='water' and exists(select 1 from bill_lines where bill_id=b and water_share_id is not null) then raise exception 'use_water_share_correction'; end if;
  cur:=coalesce((select sum(amount) from bill_lines where bill_id=b and kind=kind_),0)
      +coalesce((select sum(amount) from financial_corrections where original_bill_id=b and charge_kind=kind_),0);
  diff:=correct_amount-cur;
  if diff=0 then raise exception 'no_change'; end if;
  perform app.post_adjustment(ob.account_id,b,kind_,diff,reason_,req);
  update correction_requests set result=jsonb_build_object('difference',diff) where request_id=req;
  return diff; end $$;

-- ===== P0.3 / P1.1: correct one tenant's water share (units for metered batches, rupees for manual ones) =====
create function correct_water_share(share uuid,new_value numeric,reason_ text,req uuid) returns numeric
language plpgsql security definer set search_path=public,pg_temp as $$
declare s water_shares; wb water_batches; t uuid; prior jsonb; old_amt numeric; amt numeric; nu numeric; ob bills; diff numeric; begin
  select * into s from water_shares where id=share;
  if s.id is null or not app.is_owner(s.workspace_id) then raise exception 'owner_only' using errcode='42501'; end if;
  select tenant_id into t from rent_accounts where id=s.account_id; perform app.lock_tenant(t);
  prior:=app.claim(req,s.workspace_id,jsonb_build_object('op','share','share',share,'value',new_value::numeric(14,3),'reason',reason_));
  if prior is not null then return (prior->>'difference')::numeric; end if;
  select * into s from water_shares where id=share for update; select * into wb from water_batches where id=s.batch_id;
  if nullif(trim(reason_),'') is null then raise exception 'reason_required'; end if;
  if new_value is null or new_value<0 then raise exception 'invalid_amount'; end if;
  old_amt:=coalesce(s.override_amount,s.amount);
  if wb.total_units is not null then nu:=new_value; amt:=round(nu*s.rate,2);
  else if new_value<>round(new_value,2) then raise exception 'invalid_amount'; end if; amt:=new_value; end if;
  diff:=amt-old_amt;
  if diff=0 and nu is not distinct from s.units then raise exception 'no_change'; end if;
  insert into share_corrections(workspace_id,share_id,old_units,new_units,old_amount,new_amount,reason) values(s.workspace_id,share,s.units,nu,old_amt,amt,reason_);
  insert into water_variances(workspace_id,batch_id,share_id,units,amount,reason) values(s.workspace_id,s.batch_id,share,s.units-nu,-diff,reason_);
  update water_shares set units=nu,amount=amt,override_amount=null where id=share;
  if s.bill_id is not null then
    select * into ob from bills where id=s.bill_id;
    if ob.status='active' then perform app.post_adjustment(s.account_id,ob.id,'water',diff,reason_,req); end if;
  end if;
  update correction_requests set result=jsonb_build_object('difference',diff) where request_id=req;
  return diff; end $$;

create or replace function override_water(share uuid,amt numeric) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare s water_shares; begin select * into s from water_shares where id=share for update; perform app.need(s.workspace_id);
  if amt<0 or amt<>round(amt,2) then raise exception 'invalid_water_amount'; end if;
  if s.bill_id is not null then raise exception 'already_billed'; end if;
  if exists(select 1 from water_batches where id=s.batch_id and total_amount is not null) and amt is distinct from coalesce(s.override_amount,s.amount) then
    insert into water_variances(workspace_id,batch_id,share_id,amount,reason)
      values(s.workspace_id,s.batch_id,share,coalesce(s.override_amount,s.amount)-coalesce(amt,s.amount),'manual override'); end if;
  update water_shares set override_amount=amt where id=share; end $$;

-- ===== P0.2: wrong common-meter reading =====
create function correct_common_reading(reading uuid,new_value numeric,reason_ text,req uuid) returns int
language plpgsql security definer set search_path=public,pg_temp as $$
declare rd meter_readings; mt meters; prior jsonb; wb record; s record; t uuid; lo numeric; hi numeric; total numeric; old_total numeric;
  ids uuid[]; w int[]; parts numeric[]; amt numeric; old_eff numeric; new_eff numeric; posted int:=0; begin
  select * into rd from meter_readings where id=reading; select * into mt from meters where id=rd.meter_id for update;
  if mt.id is null or not app.is_owner(mt.workspace_id) then raise exception 'owner_only' using errcode='42501'; end if;
  prior:=app.claim(req,mt.workspace_id,jsonb_build_object('op','common','reading',reading,'value',new_value::numeric(14,3),'reason',reason_));
  if prior is not null then return (prior->>'adjustments')::int; end if;
  select * into rd from meter_readings where id=reading;
  if not mt.is_common then raise exception 'not_a_common_meter'; end if;
  if nullif(trim(reason_),'') is null then raise exception 'reason_required'; end if;
  if not exists(select 1 from water_batches where to_id=reading or from_id=reading) then raise exception 'use_correct_reading'; end if;
  select value into lo from meter_readings where meter_id=mt.id and read_at<rd.read_at order by read_at desc limit 1;
  select value into hi from meter_readings where meter_id=mt.id and read_at>rd.read_at order by read_at limit 1;
  if new_value is null or new_value<coalesce(lo,0) or new_value>coalesce(hi,new_value) then raise exception 'reading_out_of_sequence'; end if;
  if new_value=rd.value then raise exception 'no_change'; end if;
  for t in select distinct r.tenant_id from water_shares s2 join water_batches b2 on b2.id=s2.batch_id join rent_accounts r on r.id=s2.account_id
      where b2.to_id=reading or b2.from_id=reading order by 1 loop perform app.lock_tenant(t); end loop;
  insert into reading_corrections(workspace_id,reading_id,old_value,new_value,reason) values(mt.workspace_id,reading,rd.value,new_value,reason_);
  update meter_readings set value=new_value where id=reading;
  for wb in select * from water_batches where to_id=reading or from_id=reading order by period_start loop
    old_total:=wb.total_units;
    total:=(select value from meter_readings where id=wb.to_id)-(select value from meter_readings where id=wb.from_id);
    update water_batches set total_units=total where id=wb.id;
    select array_agg(id order by account_id),array_agg(occupant_days order by account_id) into ids,w from water_shares where batch_id=wb.id;
    if ids is null then
      insert into water_variances(workspace_id,batch_id,units,amount,reason) values(mt.workspace_id,wb.id,total-old_total,round((total-old_total)*wb.rate,2),'meter correction: '||reason_);
      continue;
    end if;
    -- the corrected meter supersedes earlier hand-made unit shares: cancel their variance, then re-split by occupant-days
    insert into water_variances(workspace_id,batch_id,units,amount,reason)
      select mt.workspace_id,wb.id,-sum(units),-sum(amount),'superseded by meter correction' from water_variances where batch_id=wb.id
      having coalesce(sum(units),0)<>0 or coalesce(sum(amount),0)<>0;
    parts:=app.split(total,w,3);
    for i in 1..array_length(ids,1) loop
      select * into s from water_shares where id=ids[i] for update;
      amt:=round(parts[i]*s.rate,2); old_eff:=coalesce(s.override_amount,s.amount); new_eff:=coalesce(s.override_amount,amt);
      insert into share_corrections(workspace_id,share_id,old_units,new_units,old_amount,new_amount,reason) values(s.workspace_id,s.id,s.units,parts[i],old_eff,new_eff,reason_);
      update water_shares set units=parts[i],amount=amt where id=s.id;
      if s.bill_id is not null and new_eff<>old_eff and exists(select 1 from bills where id=s.bill_id and status='active') then
        perform app.post_adjustment(s.account_id,s.bill_id,'water',new_eff-old_eff,reason_,req); posted:=posted+1; end if;
    end loop;
  end loop;
  update correction_requests set result=jsonb_build_object('adjustments',posted) where request_id=req;
  return posted; end $$;

-- a corrected bill keeps its lines: cancelling, editing or replacing it would apply the difference twice
create function app.guard_corrected() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare b uuid; begin
  if tg_table_name='bills' then if not(new.status='cancelled' and old.status='active') then return new; end if; b:=old.id;
  elsif tg_table_name='bill_lines' then b:=old.bill_id;
  else b:=new.bill_id; end if;
  if exists(select 1 from financial_corrections where original_bill_id=b) then raise exception 'bill_has_corrections'; end if;
  return case when tg_op='DELETE' then old else new end; end $$;
create trigger corrected before update on bills for each row execute function app.guard_corrected();
create trigger corrected before delete on bill_lines for each row execute function app.guard_corrected();
create trigger corrected before insert on bill_reversals for each row execute function app.guard_corrected();

-- ===== P0.5 meter replacement (individual meters). Boundary day D: old assignment [start,D), new [D, ...) =====
create or replace function app.bill_meters(b uuid,a uuid,ut text) returns void language plpgsql set search_path=public,pg_temp as $$
declare r rent_accounts; m record; f meter_readings; t meter_readings; cyc int; upto uuid; begin
  select * into r from rent_accounts where id=a; select cycle_no into cyc from bills where id=b;
  for m in select me.id,mu.active,mu.closing_reading_id as closing from meters me join meter_units mu on mu.meter_id=me.id
      where mu.unit_id=r.unit_id and me.utility=ut and not me.is_common and mu.active && daterange(r.billing_anchor,null) order by lower(mu.active) loop
    f:=null; t:=null; upto:=null;
    select mr.* into f from bill_readings br join bills bi on bi.id=br.bill_id join meter_readings mr on mr.id=br.to_id
      where bi.account_id=a and bi.status='active' and br.meter_id=m.id order by mr.read_at desc limit 1;
    if f.id is null then select mr.* into f from account_meter_starts x join meter_readings mr on mr.id=x.reading_id where x.account_id=a and x.meter_id=m.id; end if;
    if f.id is null then select * into f from meter_readings where meter_id=m.id
        and (read_at at time zone 'Asia/Kolkata')::date>=greatest(r.billing_anchor,lower(m.active))
        and (upper_inf(m.active) or (read_at at time zone 'Asia/Kolkata')::date<upper(m.active)) order by read_at limit 1; end if;
    select br.to_id into upto from bill_readings br join bills bi on bi.id=br.bill_id
      where bi.account_id=a and bi.cycle_no=cyc and bi.status='cancelled' and br.meter_id=m.id order by bi.created_at desc limit 1;
    select * into t from meter_readings where meter_id=m.id and read_at>f.read_at
      and (upper_inf(m.active) or (read_at at time zone 'Asia/Kolkata')::date<upper(m.active) or id=m.closing)   -- the closing reading belongs to the old meter
      and (r.departure_on is null or (read_at at time zone 'Asia/Kolkata')::date<=r.departure_on)
      and (upto is null or read_at<=(select read_at from meter_readings where id=upto)) order by read_at desc limit 1;
    if t.id is null then continue; end if;
    perform app.meter_lines(b,a,ut,m.id,f.id,t.id);
    insert into bill_readings values(b,m.id,f.id,t.id);
  end loop;
end $$;

create function replace_meter(old_meter uuid,new_label text,closing numeric,opening numeric,on_ date,reason_ text,req uuid) returns uuid
language plpgsql security definer set search_path=public,pg_temp as $$
declare mt meters; mu meter_units; last_ meter_readings; prior jsonb; nm uuid; c uuid; o uuid; at_ timestamptz; r rent_accounts; begin
  select * into mt from meters where id=old_meter for update; perform app.need(mt.workspace_id);
  prior:=app.claim(req,mt.workspace_id,jsonb_build_object('op','replace','meter',old_meter,'label',new_label,'closing',closing::numeric(14,3),
     'opening',opening::numeric(14,3),'on',on_,'reason',reason_));
  if prior is not null then return (prior->>'meter')::uuid; end if;
  if mt.is_common then raise exception 'common_meter_replacement_not_supported'; end if;
  if mt.retired_at is not null then raise exception 'meter_retired'; end if;
  if closing is null then raise exception 'closing_reading_required'; end if;
  if opening is null or opening<0 then raise exception 'opening_reading_required'; end if;
  if nullif(trim(reason_),'') is null then raise exception 'reason_required'; end if;
  if on_ is null or on_>app.today() then raise exception 'invalid_replacement_date'; end if;
  select * into mu from meter_units where meter_id=old_meter and active @> on_ and upper_inf(active);
  if not found then raise exception 'no_active_assignment'; end if;
  select * into r from rent_accounts where unit_id=mu.unit_id and status='active';
  if r.departure_on is not null then raise exception 'departure_already_recorded'; end if;
  if on_<=lower(mu.active) then raise exception 'invalid_replacement_date'; end if;
  select * into last_ from meter_readings where meter_id=old_meter order by read_at desc limit 1;
  if (last_.read_at at time zone 'Asia/Kolkata')::date>on_ then raise exception 'reading_exists_after_replacement_date'; end if;
  if closing<last_.value then raise exception 'reading_lower_than_previous'; end if;
  if exists(select 1 from bill_readings br join bills b on b.id=br.bill_id join meter_readings q on q.id=br.to_id
      where br.meter_id=old_meter and b.status='active' and (q.read_at at time zone 'Asia/Kolkata')::date>=on_ and q.value<>closing)
    then raise exception 'already_billed_past_replacement'; end if;
  at_:=case when on_=app.today() then clock_timestamp() else (on_+time '12:00') at time zone 'Asia/Kolkata' end;
  if at_<=last_.read_at then at_:=last_.read_at+interval '1 microsecond'; end if;
  insert into meter_readings(workspace_id,meter_id,value,read_at) values(mt.workspace_id,old_meter,closing,at_) returning id into c;
  update meter_units set active=daterange(lower(active),on_),closing_reading_id=c where meter_id=old_meter and unit_id=mu.unit_id;
  update meters set retired_at=at_ where id=old_meter;
  insert into meters(workspace_id,property_id,utility,label) values(mt.workspace_id,mt.property_id,mt.utility,new_label) returning id into nm;
  insert into meter_units(meter_id,property_id,unit_id,utility,active) values(nm,mt.property_id,mu.unit_id,mt.utility,daterange(on_,null));
  insert into meter_readings(workspace_id,meter_id,value,read_at,is_initial) values(mt.workspace_id,nm,opening,at_,true) returning id into o;
  if r.id is not null then insert into account_meter_starts values(mt.workspace_id,r.id,nm,o); end if;
  insert into meter_replacements(workspace_id,request_id,unit_id,old_meter_id,new_meter_id,replaced_on,closing_reading_id,opening_reading_id,reason)
    values(mt.workspace_id,req,mu.unit_id,old_meter,nm,on_,c,o,reason_);
  update correction_requests set result=jsonb_build_object('meter',nm) where request_id=req;
  return nm; end $$;

-- an occupied unit cannot get a second meter after an old one was ended by hand: its tail usage would be lost
create function app.guard_unsafe_replacement() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
  if exists(select 1 from meters where id=new.meter_id and not is_common)
     and exists(select 1 from rent_accounts where unit_id=new.unit_id and status='active')
     and exists(select 1 from meter_units o join meters m on m.id=o.meter_id and not m.is_common
                where o.unit_id=new.unit_id and o.utility=new.utility and o.closing_reading_id is null)
  then raise exception 'use_replace_meter'; end if;
  return new; end $$;
create trigger unsafe_replacement before insert on meter_units for each row execute function app.guard_unsafe_replacement();

-- ===== P1.1 manual water reconciliation =====
create view water_amount_reconciliation with(security_invoker=true) as
select w.id batch_id,w.workspace_id,w.property_id,w.total_amount batch_total,x.tenant_amount,y.variance_amount,
  w.total_amount-x.tenant_amount-y.variance_amount unexplained_amount,
  case when w.total_amount-x.tenant_amount-y.variance_amount<>0 then 'unreconciled' when y.variance_amount<>0 then 'reconciled_with_variance' else 'reconciled' end status,
  x.accounts
from water_batches w
cross join lateral(select coalesce(sum(coalesce(override_amount,amount)),0) tenant_amount, array_agg(account_id order by account_id) accounts from water_shares where batch_id=w.id) x
cross join lateral(select coalesce(sum(amount),0) variance_amount from water_variances where batch_id=w.id) y
where w.total_amount is not null;

-- ===== P1.3 deposit adjustment: the whole request is compared =====
create or replace function adjust_deposit(a uuid,delta numeric,reason_ text,req uuid) returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare r rent_accounts; x deposit_entries; fp jsonb:=jsonb_build_object('type','adjustment','account',a,'amount',delta::numeric(12,2),'reason',reason_); begin
  select * into r from rent_accounts where id=a;
  if r.id is null or not app.is_owner(r.workspace_id) then raise exception 'owner_only' using errcode='42501'; end if;
  perform app.lock_tenant(r.tenant_id); select * into r from rent_accounts where id=a;
  select * into x from deposit_entries where request_id=req;
  if found then
    if x.kind='adjustment' and coalesce(x.request_fingerprint,jsonb_build_object('type',x.kind,'account',x.account_id,'amount',x.amount,'reason',x.reason))=fp then return; end if;
    raise exception 'request_id_reused'; end if;
  if nullif(trim(reason_),'') is null then raise exception 'reason_required'; end if;
  if delta=0 or delta<>round(delta,2) or app.deposit_left(a)+delta<0 then raise exception 'invalid_deposit'; end if;
  insert into deposit_entries(workspace_id,account_id,kind,amount,entry_date,reason,request_id,request_fingerprint)
    values(r.workspace_id,a,'adjustment',delta,app.today(),reason_,req,fp);
  update rent_accounts set deposit=deposit+delta where id=a;
  if r.status<>'active' then
    perform app.credit_account(a,least(app.account_due(a),app.deposit_left(a)),'deposit',app.today());
    update rent_accounts set refund_due=app.deposit_left(a) where id=a; perform app.refresh_settlement(a); end if; end $$;

-- ===== P1.5 what the Owner should see before deactivating =====
create function deactivation_preview(w uuid) returns jsonb language plpgsql stable security definer set search_path=public,pg_temp as $$
begin if not app.is_owner(w) then raise exception 'owner_only' using errcode='42501'; end if;
  return jsonb_build_object('effect','Access stops and tenant links are revoked. Nothing is deleted. The owner can restore.',
    'retained',jsonb_build_object('properties',(select count(*) from properties where workspace_id=w),'tenants',(select count(*) from tenant_profiles where workspace_id=w),
      'bills',(select count(*) from bills where workspace_id=w),'payments',(select count(*) from payments where workspace_id=w),
      'deposit_entries',(select count(*) from deposit_entries where workspace_id=w),'documents',(select count(*) from documents where workspace_id=w),
      'meter_readings',(select count(*) from meter_readings where workspace_id=w))); end $$;

-- ===== permissions =====
do $$ declare t text; f record; begin
  foreach t in array array['correction_requests','financial_corrections','meter_replacements'] loop
    execute format('revoke all on %I from public,anon,authenticated,service_role',t);
    execute format('alter table %I enable row level security',t);
    execute format('grant select on %I to authenticated',t);
    execute format('create policy member_read on %I for select to authenticated using(app.member(workspace_id))',t);
    if t<>'correction_requests' then execute format('create trigger audit after insert or update or delete on %I for each row execute function app.audit()',t); end if;
  end loop;
  for f in select p.oid::regprocedure sig from pg_proc p join pg_namespace n on n.oid=p.pronamespace
     where (n.nspname='app' and p.proname in('refund_floor','guard_refund_date','claim','post_adjustment','guard_corrected','guard_unsafe_replacement'))
        or (n.nspname='public' and p.proname in('correct_bill_charge','correct_water_share','correct_common_reading','replace_meter','deactivation_preview')) loop
    execute format('revoke all on function %s from public,anon,authenticated,service_role',f.sig); end loop;
end $$;
grant execute on function correct_bill_charge(uuid,text,numeric,text,uuid), correct_water_share(uuid,numeric,text,uuid),
  correct_common_reading(uuid,numeric,text,uuid), replace_meter(uuid,text,numeric,numeric,date,text,uuid), deactivation_preview(uuid) to authenticated;
revoke all on water_amount_reconciliation from public,anon,authenticated,service_role; grant select on water_amount_reconciliation to authenticated;
-- meter_units columns that billing trusts cannot be written directly
revoke insert,update on meter_units from authenticated;
grant insert(meter_id,property_id,unit_id,utility,active), update(meter_id,property_id,unit_id,utility,active) on meter_units to authenticated;
-- P1.2 explicit rules for the app schema (the global PUBLIC revoke from V1.2.4 stays in force)
alter default privileges in schema app revoke all on functions from public,anon,authenticated,service_role;
alter default privileges in schema app revoke all on tables from public,anon,authenticated,service_role;
alter default privileges in schema app revoke all on sequences from public,anon,authenticated,service_role;

-- ===== V1.2.6 (identical to upgrade_v1.2.5_to_v1.2.6.sql) =====
-- TMS Universal V1.2.5 -> V1.2.6. Additive: no table, column or row is dropped or rewritten.
-- Run once, in one transaction, as the SAME role that installed V1.2.5:  psql --single-transaction -v ON_ERROR_STOP=1 -f <this file>

-- ===== 1. exit and room change after an advance bill was corrected =====
create or replace function app.guard_corrected() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare b uuid; begin
  if tg_table_name='bills' then
    if not(new.status='cancelled' and old.status='active') then return new; end if;
    -- allowed only when the corrections have been offset to zero, charge by charge
    if exists(select 1 from financial_corrections where original_bill_id=old.id group by charge_kind having sum(amount)<>0)
      then raise exception 'bill_has_corrections'; end if;
    return new;
  elsif tg_table_name='bill_lines' then b:=old.bill_id;
  else b:=new.bill_id; end if;
  if exists(select 1 from financial_corrections where original_bill_id=b) then raise exception 'bill_has_corrections'; end if;
  return case when tg_op='DELETE' then old else new end; end $$;

create or replace function app.move_out(a uuid,on_ date,final_rent numeric,elec_manual numeric,water_manual numeric,other numeric,prepaid_credit numeric)
returns uuid language plpgsql set search_path=public as $$
declare r rent_accounts; un units; b uuid; paid numeric; first_unbilled date; c record; k record; carry jsonb:='[]'; q uuid; dropped uuid[]:='{}'; ut text; m record; begin
  select * into r from rent_accounts where id=a;
  if r.status<>'active' then raise exception 'not_active'; end if;
  if on_>app.today() or on_<r.billing_anchor then raise exception 'invalid_exit_date'; end if;
  if r.departure_on is null then raise exception 'departure_not_recorded'; end if;
  if r.departure_on<>on_ then raise exception 'exit_date_differs_from_departure'; end if;
  perform app.need_account_water(a,on_);
  for c in select id from bills where account_id=a and kind='cycle' and status='active' and period_start>=on_ order by cycle_no desc loop
    -- hand-entered charges, at their corrected value, to be carried to the final bill
    carry:=carry||coalesce((select jsonb_agg(jsonb_build_object('kind',y.kind,'amount',y.amount)) from (
        select z.kind,sum(z.amount) amount from (
          select kind,amount from bill_lines where bill_id=c.id and units is null and water_share_id is null
          union all select charge_kind,amount from financial_corrections f where original_bill_id=c.id
             and not exists(select 1 from bill_lines l where l.bill_id=c.id and l.kind=f.charge_kind and (l.units is not null or l.water_share_id is not null))) z
        where z.kind in('water','other') or (z.kind='electricity' and (select u.elec_mode from units u where u.id=r.unit_id)='manual')
        group by z.kind) y where y.amount>0),'[]');
    -- neutralise earlier corrections with opposite entries; nothing already recorded or paid is edited
    for k in select charge_kind,sum(amount) net from financial_corrections where original_bill_id=c.id group by charge_kind having sum(amount)<>0 loop
      q:=gen_random_uuid(); perform app.claim(q,r.workspace_id,jsonb_build_object('op','exit-reversal','bill',c.id,'kind',k.charge_kind));
      perform app.post_adjustment(a,c.id,k.charge_kind,-k.net,'bill cancelled on exit',q);
    end loop;
    update payment_allocations set released_at=now() where bill_id=c.id and released_at is null;
    update bills set status='cancelled',cancel_reason='period starts on or after exit date' where id=c.id;
    update water_shares set bill_id=null where bill_id=c.id;
    dropped:=dropped||c.id;
  end loop;
  if exists(select 1 from bill_readings br join bills x on x.id=br.bill_id join meter_readings q on q.id=br.to_id
       where x.account_id=a and x.status='active' and (q.read_at at time zone 'Asia/Kolkata')::date>on_)
    then raise exception 'bill_includes_reading_after_departure'; end if;
  -- every individually metered utility needs an actual reading dated on the departure day
  select * into un from units where id=r.unit_id;
  foreach ut in array array['electricity','water'] loop
    if (ut='electricity' and un.elec_mode='meter') or (ut='water' and un.water_mode='meter') then
      if not exists(select 1 from meters me join meter_units mu on mu.meter_id=me.id where mu.unit_id=un.id and me.utility=ut and not me.is_common and mu.active @> on_)
        then raise exception 'meter_not_configured'; end if;
      for m in select me.id from meters me join meter_units mu on mu.meter_id=me.id where mu.unit_id=un.id and me.utility=ut and not me.is_common and mu.active @> on_ loop
        if not exists(select 1 from meter_readings q where q.meter_id=m.id and (q.read_at at time zone 'Asia/Kolkata')::date=on_)
          then raise exception 'closing_reading_required'; end if;
      end loop;
    end if;
  end loop;
  select min(p.period_start) filter(where not p.billed and p.period_start<on_), coalesce(sum(p.rent_paid) filter(where p.covers_after_exit),0)
    into first_unbilled,paid from exit_preview(a,on_) p;
  if first_unbilled is null then
    if coalesce(final_rent,0)<>0 then raise exception 'final_rent_must_be_zero'; end if; final_rent:=0;
  elsif final_rent is null then raise exception 'final_rent_required'; end if;
  if paid>0 and prepaid_credit is null then raise exception 'prepaid_decision_required'; end if;
  b:=app.new_bill(a,'final',on_);
  if first_unbilled is not null then update bills set period_start=first_unbilled,period_end=greatest(first_unbilled,on_-1),rent_policy=app.policy(a,first_unbilled) where id=b; end if;
  perform app.line(b,'rent',final_rent);
  perform app.bill_meters(b,a,'electricity'); perform app.bill_meters(b,a,'water'); perform app.take_shares(b,a);
  insert into bill_lines(workspace_id,bill_id,kind,amount,note)
    select r.workspace_id,b,x->>'kind',(x->>'amount')::numeric,'carried from cancelled bill' from jsonb_array_elements(carry) x;
  if elec_manual>0 then perform app.line(b,'electricity',elec_manual); end if;
  if water_manual>0 then perform app.line(b,'water',water_manual); end if;
  if other>0 then perform app.line(b,'other',other); end if;
  perform app.add_prepaid(a,coalesce(prepaid_credit,0),on_,b);
  perform app.allocate(r.tenant_id);
  return b;
end $$;

-- prepaid credit is limited by the CORRECTED rent and what still covers it
create or replace function exit_preview(a uuid,on_ date) returns table(cycle int,period_start date,period_end date,billed boolean,rent_billed numeric,rent_paid numeric,
  covers_after_exit boolean,cancelled_on_exit boolean) language plpgsql stable security definer set search_path=public,pg_temp as $$
#variable_conflict use_column
declare r rent_accounts; begin
  select * into r from rent_accounts where id=a; perform app.need(r.workspace_id);
  return query select n, app.anniversary(r.billing_anchor,n-1), app.anniversary(r.billing_anchor,n)-1, b.id is not null, x.rent,
      case when app.anniversary(r.billing_anchor,n-1)>=on_ then 0
           else least(x.rent, greatest(0, app.bill_paid(b.id)+y.adj_paid-y.credited-(app.bill_total(b.id)+y.net-x.rent))) end,
      b.id is not null and b.period_end>=on_ and b.period_start<on_,
      b.id is not null and b.period_start>=on_
    from generate_series(1,1200) n left join bills b on b.account_id=a and b.cycle_no=n and b.status='active'
    cross join lateral (select coalesce((select sum(amount) from bill_lines l where l.bill_id=b.id and l.kind='rent'),0)
       +coalesce((select sum(amount) from financial_corrections f where f.original_bill_id=b.id and f.charge_kind='rent'),0) rent) x
    cross join lateral (select coalesce(sum(f.amount),0) net,
       coalesce(sum(-f.amount) filter(where f.amount<0),0) credited,
       coalesce(sum(app.bill_paid(f.adjustment_bill_id)) filter(where f.amount>0),0) adj_paid
       from financial_corrections f where f.original_bill_id=b.id) y
    where app.anniversary(r.billing_anchor,n-1)<on_ or b.id is not null order by n; end $$;

-- ===== 2 and 3. reading corrections that work whatever has happened to the money =====
create function app.metered_amount(a uuid,ut text,m uuid,from_ uuid,to_ uuid) returns numeric language plpgsql set search_path=public,pg_temp as $$
declare q record; prev meter_readings; start_ meter_readings; cur numeric; rt numeric; total numeric:=0; k text:=case ut when 'water' then 'water_rate' else 'elec_rate' end; begin
  select * into prev from meter_readings where id=from_; start_:=prev; cur:=app.rate(a,k,prev.read_at);
  for q in select * from meter_readings where meter_id=m and read_at>prev.read_at and read_at<=(select read_at from meter_readings where id=to_) order by read_at loop
    rt:=app.rate(a,k,prev.read_at);
    if rt<>cur then total:=total+round((prev.value-start_.value)*cur,2); start_:=prev; cur:=rt; end if;
    prev:=q;
  end loop;
  return total+round((prev.value-start_.value)*cur,2); end $$;

create function correct_meter_reading(reading uuid,new_value numeric,reason_ text,req uuid) returns int
language plpgsql security definer set search_path=public,pg_temp as $$
declare rd meter_readings; mt meters; prior jsonb; lo numeric; hi numeric; x record; olds jsonb:='[]'; diff numeric; n int:=0; begin
  select * into rd from meter_readings where id=reading; select * into mt from meters where id=rd.meter_id;
  if mt.id is null or not app.is_owner(mt.workspace_id) then raise exception 'owner_only' using errcode='42501'; end if;
  prior:=app.claim(req,mt.workspace_id,jsonb_build_object('op','reading','reading',reading,'value',new_value::numeric(14,3),'reason',reason_));
  if prior is not null then return (prior->>'adjustments')::int; end if;
  select * into rd from meter_readings where id=reading;
  if mt.is_common then raise exception 'common_meter_use_common_correction'; end if;
  if nullif(trim(reason_),'') is null then raise exception 'reason_required'; end if;
  select value into lo from meter_readings where meter_id=mt.id and read_at<rd.read_at order by read_at desc limit 1;
  select value into hi from meter_readings where meter_id=mt.id and read_at>rd.read_at order by read_at limit 1;
  if new_value is null or new_value<coalesce(lo,0) or new_value>coalesce(hi,new_value) then raise exception 'reading_out_of_sequence'; end if;
  if new_value=rd.value then raise exception 'no_change'; end if;
  -- every live bill whose span includes this reading, priced before and after
  for x in select b.id bill_id,b.account_id,br.from_id,br.to_id from bill_readings br join bills b on b.id=br.bill_id and b.status='active'
      join meter_readings f on f.id=br.from_id join meter_readings q on q.id=br.to_id
      where br.meter_id=mt.id and rd.read_at between f.read_at and q.read_at order by b.created_at loop
    olds:=olds||jsonb_build_object('b',x.bill_id,'a',x.account_id,'f',x.from_id,'t',x.to_id,'amt',app.metered_amount(x.account_id,mt.utility,mt.id,x.from_id,x.to_id));
  end loop;
  insert into reading_corrections(workspace_id,reading_id,old_value,new_value,reason) values(mt.workspace_id,reading,rd.value,new_value,reason_);
  update meter_readings set value=new_value where id=reading;
  for x in select (e->>'b')::uuid b,(e->>'a')::uuid a,(e->>'f')::uuid f,(e->>'t')::uuid t,(e->>'amt')::numeric amt from jsonb_array_elements(olds) e loop
    diff:=app.metered_amount(x.a,mt.utility,mt.id,x.f,x.t)-x.amt;
    -- never credit more than is still charged for this utility on this bill (it may have been hand-corrected already)
    diff:=greatest(diff, -(coalesce((select sum(amount) from bill_lines where bill_id=x.b and kind=mt.utility and water_share_id is null),0)
                          +coalesce((select sum(amount) from financial_corrections where original_bill_id=x.b and charge_kind=mt.utility),0)));
    if diff<>0 then perform app.post_adjustment(x.a,x.b,mt.utility,diff,reason_,req); n:=n+1; end if;
  end loop;
  update correction_requests set result=jsonb_build_object('adjustments',n) where request_id=req;
  return n; end $$;

-- the two older functions keep their behaviour where a reversal is possible, and append adjustments where it is not
alter function correct_final_reading(uuid,uuid,numeric,text) rename to restate_reading;
alter function restate_reading(uuid,uuid,numeric,text) set schema app;
alter function correct_final_water_share(uuid,uuid,numeric,text) rename to restate_share;
alter function restate_share(uuid,uuid,numeric,text) set schema app;
create function correct_final_reading(b uuid,reading uuid,new_value numeric,reason_ text) returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
begin
  begin return app.restate_reading(b,reading,new_value,reason_);
  exception when others then if sqlerrm not in('bill_has_corrections','credit_already_refunded','reverse_the_later_settlement_first','other_bills_depend_on_reading') then raise; end if; end;
  if not exists(select 1 from bill_readings where bill_id=b and reading in(from_id,to_id)) then raise exception 'reading_not_on_this_bill'; end if;
  perform correct_meter_reading(reading,new_value,reason_,gen_random_uuid()); return b; end $$;
create function correct_final_water_share(b uuid,share uuid,new_units numeric,reason_ text) returns uuid language plpgsql security definer set search_path=public,pg_temp as $$
begin
  begin return app.restate_share(b,share,new_units,reason_);
  exception when others then if sqlerrm not in('bill_has_corrections','credit_already_refunded','reverse_the_later_settlement_first') then raise; end if; end;
  if not exists(select 1 from water_shares where id=share and bill_id=b) then raise exception 'share_not_on_this_bill'; end if;
  perform correct_water_share(share,new_units,reason_,gen_random_uuid()); return b; end $$;

create view meter_reading_history with(security_invoker=true) as
select m.id reading_id,m.workspace_id,m.meter_id,m.read_at,
  coalesce((select c.old_value from reading_corrections c where c.reading_id=m.id order by c.corrected_at limit 1),m.value) originally_entered,
  m.value effective_value,(select count(*) from reading_corrections c where c.reading_id=m.id) corrections
from meter_readings m;

-- ===== 4. one writer at a time per workspace =====
-- Every write function takes the caller's workspace lock(s), in a fixed order, BEFORE it locks any row.
create function app.serialize() returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare w uuid; begin
  for w in select workspace_id from workspace_members where user_id=auth.uid() order by workspace_id loop
    perform pg_advisory_xact_lock(hashtextextended(w::text,126)); end loop; end $$;
create function app.serialize_stmt() returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin perform app.serialize(); return null; end $$;
create trigger serialize before insert or update or delete on meters for each statement execute function app.serialize_stmt();
create trigger serialize before insert or update or delete on meter_units for each statement execute function app.serialize_stmt();
do $$ declare f record; args text; call text; body text; begin
  for f in select p.oid, p.oid::regprocedure sig, p.proname, p.proretset, pg_get_function_arguments(p.oid) full_args,
       pg_get_function_identity_arguments(p.oid) ident, pg_get_function_result(p.oid) result, p.pronargs, p.proretset, p.prorettype::regtype::text rt
     from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in(
     'add_account','add_reading','adjust_deposit','cancel_bill','cancel_departure','change_phone','close_common_water','correct_bill_charge','correct_common_reading',
     'correct_final_reading','correct_final_water_share','correct_meter_reading','correct_opening_credit','correct_reading','correct_water_share','deactivate_workspace',
     'edit_bill','edit_payment','exit_account','generate_bill','mark_incorrect','override_water','record_deposit','record_payment','refund_advance','register_tenant',
     'replace_meter','reverse_final_bill','reverse_payment','set_account_rates','set_departure','set_occupants','set_property_rates','set_rent','set_rent_policy',
     'settle_account','split_water_amount','swap_units','transfer_unit','transfer_ownership','revoke_portal_link','set_upi','invite_co_owner') loop
    args:=(select coalesce(string_agg('$'||i,',' order by i),'') from generate_series(1,f.pronargs) i);
    execute format('alter function %s rename to %I',f.sig,f.proname||'__impl');
    execute format('alter function %I(%s) set schema app',f.proname||'__impl',f.ident);
    call:=format('app.%I(%s)',f.proname||'__impl',args);
    body:=case when f.rt='void' then format('begin perform app.serialize(); perform %s; end',call) else format('begin perform app.serialize(); return %s; end',call) end;
    execute format('create function public.%I(%s) returns %s language plpgsql security definer set search_path=public,pg_temp as %L',f.proname,f.full_args,f.result,body);
    execute format('revoke all on function public.%I(%s) from public,anon,authenticated,service_role',f.proname,f.ident);
    execute format('grant execute on function public.%I(%s) to authenticated',f.proname,f.ident);
    execute format('revoke all on function app.%I(%s) from public,anon,authenticated,service_role',f.proname||'__impl',f.ident);
  end loop;
end $$;

-- ===== permissions for the other new objects =====
do $$ declare f record; begin
  for f in select p.oid::regprocedure sig from pg_proc p where p.pronamespace='app'::regnamespace
     and p.proname in('metered_amount','restate_reading','restate_share','serialize','serialize_stmt') loop
    execute format('revoke all on function %s from public,anon,authenticated,service_role',f.sig); end loop;
end $$;
revoke all on meter_reading_history from public,anon,authenticated,service_role; grant select on meter_reading_history to authenticated;

-- ===== V1.2.6 patch 1 (identical to patch_v1.2.6_p1.sql) =====
-- TMS Universal V1.2.6 patch 1. Requires V1.2.6. Additive; the only data change is revoking portal links of deactivated workspaces.
-- Run once, in one transaction, as the installing role:  psql --single-transaction -v ON_ERROR_STOP=1 -f patch_v1.2.6_p1.sql

-- same lock key as app.serialize(), for callers that name the workspace
create function app.lock_workspace(w uuid) returns void language sql security definer set search_path=public,pg_temp as
$$ select pg_advisory_xact_lock(hashtextextended(w::text,126)) $$;
revoke all on function app.lock_workspace(uuid) from public,anon,authenticated,service_role;

-- order: workspace lock, then membership/active check, then tenant row
create or replace function portal_issue(actor uuid,t uuid,link uuid,kv int,hash text) returns void
language plpgsql security definer set search_path=public,pg_temp as $$
declare w uuid; begin
  select workspace_id into w from tenant_profiles where id=t;
  if w is null then raise exception 'not_authorised' using errcode='42501'; end if;
  perform app.lock_workspace(w);
  if not exists(select 1 from workspace_members m join workspaces x on x.id=m.workspace_id and x.deleted_at is null where m.workspace_id=w and m.user_id=actor)
    then raise exception 'not_authorised' using errcode='42501'; end if;
  perform 1 from tenant_profiles where id=t and workspace_id=w and archived_at is null for update;
  if not found then raise exception 'not_authorised' using errcode='42501'; end if;
  update portal_links set revoked_at=now() where tenant_id=t and revoked_at is null;
  insert into portal_links(id,workspace_id,tenant_id,token_hash,key_version) values(link,w,t,hash,kv); end $$;

create or replace function restore_workspace(w uuid) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
  if not exists(select 1 from workspaces where id=w and owner_id=auth.uid()) then raise exception 'not_authorised' using errcode='42501'; end if;
  perform app.lock_workspace(w);
  perform 1 from workspaces where id=w and owner_id=auth.uid() and deleted_at is not null for update;
  if not found then raise exception 'not_authorised' using errcode='42501'; end if;
  update portal_links set revoked_at=now() where workspace_id=w and revoked_at is null;   -- nothing issued earlier comes back
  update workspaces set deleted_at=null,deleted_by=null where id=w; end $$;

-- links already stranded by the race
update portal_links l set revoked_at=now() from workspaces w where w.id=l.workspace_id and w.deleted_at is not null and l.revoked_at is null;

-- meter assignments are written by members (narrowed columns) and by replace_meter; no other application role needs write access
revoke insert,update,delete,truncate on meter_units from public,anon,service_role;
revoke insert(closing_reading_id),update(closing_reading_id) on meter_units from public,anon,authenticated,service_role;

-- a new meter assignment starts on the India business date, not the server's UTC date
alter table meter_units alter column active set default daterange((now() at time zone 'Asia/Kolkata')::date,null);

-- ===== V1.2.6 patch 2 (identical to patch_v1.2.6_p2.sql) =====
-- TMS Universal V1.2.6 patch 2. Requires patch 1. Permissions and locking only; no data change.
-- psql --single-transaction -v ON_ERROR_STOP=1 -f patch_v1.2.6_p2.sql   (as the installing role)

-- A. service_role reaches the database only through the portal functions. Reads are left as they are.
do $$ declare r record; begin
  for r in select c.oid::regclass as rel, c.relkind from pg_class c where c.relnamespace='public'::regnamespace and c.relkind in('r','v','S') loop
    if r.relkind='S' then execute format('revoke all on sequence %s from service_role',r.rel);
    else execute format('revoke insert,update,delete,truncate,references,trigger on %s from service_role',r.rel); end if;
  end loop;
  -- column-level grants survive a table-level revoke, so clear them too
  for r in select c.oid::regclass as rel, string_agg(quote_ident(a.attname),',') as cols from pg_class c join pg_attribute a on a.attrelid=c.oid and a.attnum>0 and not a.attisdropped
      where c.relnamespace='public'::regnamespace and c.relkind in('r','v') group by c.oid loop
    execute format('revoke insert(%1$s),update(%1$s),references(%1$s) on %2$s from service_role',r.cols,r.rel); end loop;
end $$;

-- B. every table an app user can write directly takes the same workspace lock, before any row lock
do $$ declare t text; begin
  foreach t in array array['properties','floors','units','tenant_profiles','documents','workspaces'] loop
    execute format('create trigger serialize before insert or update or delete on public.%I for each statement execute function app.serialize_stmt()',t);
  end loop;
end $$;

-- restore now writes a serialized table: take ALL the caller's locks in the usual order first, not just one
create or replace function restore_workspace(w uuid) returns void language plpgsql security definer set search_path=public,pg_temp as $$
begin
  if not exists(select 1 from workspaces where id=w and owner_id=auth.uid()) then raise exception 'not_authorised' using errcode='42501'; end if;
  perform app.serialize();
  perform 1 from workspaces where id=w and owner_id=auth.uid() and deleted_at is not null for update;
  if not found then raise exception 'not_authorised' using errcode='42501'; end if;
  update portal_links set revoked_at=now() where workspace_id=w and revoked_at is null;
  update workspaces set deleted_at=null,deleted_by=null where id=w; end $$;
