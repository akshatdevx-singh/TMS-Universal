-- TMS Universal SQL V1.2.4 (see CHANGELOG.md)
create function app.today() returns date language sql stable as $$ select (now() at time zone 'Asia/Kolkata')::date $$;
-- Anniversary n counted from the ORIGINAL anchor, so the 31st survives February.
create function app.anniversary(anchor date,n int) returns date language sql immutable as $$ select (anchor+make_interval(months=>n))::date $$;
-- Largest-remainder split: parts always add back to the total exactly.
create function app.split(total numeric,weights int[],scale int) returns numeric[] language sql immutable as $$
  with w as (select i,weights[i] w from generate_subscripts(weights,1) i),
  e as (select i, round(total*power(10::numeric,scale))*w/sum(w) over() x from w),
  f as (select i,floor(x) f, row_number() over(order by x-floor(x) desc,i) rn, round(total*power(10::numeric,scale))-sum(floor(x)) over() short from e)
  select array_agg(round((f+case when rn<=short then 1 else 0 end)/power(10::numeric,scale),scale) order by i) from f $$;
create function app.member(w uuid) returns boolean language sql stable security definer set search_path=public as
$$ select exists(select 1 from workspace_members m join workspaces x on x.id=m.workspace_id
   where m.workspace_id=w and m.user_id=auth.uid() and x.deleted_at is null) $$;
create function app.need(w uuid) returns void language plpgsql as $$
begin if w is null or not app.member(w) then raise exception 'not_authorised' using errcode='42501'; end if; end $$;
-- every money operation locks the tenant profile first
create function app.lock_tenant(t uuid) returns uuid language plpgsql set search_path=public as $$
declare w uuid; begin select workspace_id into w from tenant_profiles where id=t; perform app.need(w);
  perform 1 from tenant_profiles where id=t for update; return w; end $$;
create function app.bill_total(b uuid) returns numeric language sql stable set search_path=public as
$$ select coalesce(sum(amount),0) from bill_lines where bill_id=b $$;
create function app.bill_paid(b uuid) returns numeric language sql stable set search_path=public as
$$ select coalesce(sum(amount),0) from payment_allocations where bill_id=b and released_at is null $$;
create function app.free(p uuid) returns numeric language sql stable set search_path=public as $$
  select case when incorrect_reason is not null or exists(select 1 from credit_reversals where payment_id=p) then 0 else amount
   - coalesce((select sum(amount) from payment_allocations where payment_id=p and released_at is null),0)
   - coalesce((select sum(amount) from refunds where payment_id=p),0) end from payments where id=p $$;
create function app.account_due(a uuid) returns numeric language sql stable set search_path=public as
$$ select coalesce(sum(app.bill_total(id)-app.bill_paid(id)),0) from bills where account_id=a and status='active' $$;

-- Credit lives on the tenant profile. A payment fills its chosen account first, then the oldest bill of any account.
-- non-cash credit (deposit / transfer) applied only to one account
create function app.new_bill(a uuid,k text,d date,cycle int default null) returns uuid language sql set search_path=public as $$
  insert into bills(workspace_id,account_id,kind,cycle_no,bill_date,generated_on,due_date)
  select workspace_id,a,k,cycle,d,app.today(),app.today()+10 from rent_accounts where id=a returning id $$;
create function app.line(b uuid,k text,amt numeric,u numeric default null,r numeric default null) returns void language sql set search_path=public as $$
  insert into bill_lines(workspace_id,bill_id,kind,amount,units,rate) select workspace_id,b,k,round(amt,2),u,r from bills where id=b $$;
-- metered usage since the last ACTIVE bill of this account (or since joining)

-- ===== public API =====
create function create_workspace(n text) returns uuid language plpgsql security definer set search_path=public as $$
declare w uuid; begin if auth.uid() is null then raise exception 'not_authorised'; end if;
  insert into workspaces(name,owner_id) values(n,auth.uid()) returning id into w;
  insert into workspace_members values(w,auth.uid(),'owner'); return w; end $$;
create function accept_invitation(hash text) returns uuid language plpgsql security definer set search_path=public as $$
declare i invitations; begin
  select * into i from invitations where token_hash=hash and accepted_at is null and revoked_at is null and expires_at>now() for update;
  if not found or i.email<>(select lower(email) from auth.users where id=auth.uid()) then raise exception 'invalid_invitation'; end if;
  if exists(select 1 from workspaces where id=i.workspace_id and deleted_at is not null) then raise exception 'invalid_invitation'; end if;
  insert into workspace_members values(i.workspace_id,auth.uid(),'co_owner');
  update invitations set accepted_at=now() where id=i.id; return i.workspace_id; end $$;




-- common meter: split units since the previous batch among occupied connected units


create function edit_payment(pid uuid,amt numeric,mode_ text,on_ date,ref text,note_ text) returns void language plpgsql security definer set search_path=public as $$
declare p payments; begin
  select * into p from payments where id=pid; perform app.lock_tenant(p.tenant_id);
  if p.source<>'received' or p.incorrect_reason is not null then raise exception 'not_editable'; end if;
  if amt<(select coalesce(sum(amount),0) from refunds where payment_id=pid) or on_>app.today() then raise exception 'invalid_edit'; end if;
  update payment_allocations set released_at=now() where payment_id=pid and released_at is null;
  update payments set amount=amt,mode=mode_,paid_on=on_,reference=ref,notes=note_ where id=pid;
  perform app.allocate(p.tenant_id); end $$;
create function mark_incorrect(pid uuid,reason text) returns void language plpgsql security definer set search_path=public as $$
declare p payments; begin
  select * into p from payments where id=pid; perform app.lock_tenant(p.tenant_id);
  if p.source<>'received' or nullif(trim(reason),'') is null or exists(select 1 from refunds where payment_id=pid) then raise exception 'not_allowed'; end if;
  update payment_allocations set released_at=now() where payment_id=pid and released_at is null;
  update payments set incorrect_reason=reason where id=pid;
  perform app.allocate(p.tenant_id); end $$;

-- lines = [{"kind":"rent","amount":5000}, ...]  Old lines survive in audit_log.
-- refunds_ = [{"payment_id":"...","amount":3000}] ; whatever is not refunded stays as advance


-- Only the portal Edge Function (service_role) may call this, after rate limiting.
create view bill_status with(security_invoker=true) as
select b.*,x.total,x.paid,x.total-x.paid as balance,
  case when b.status='cancelled' then 'cancelled' when x.paid>=x.total then 'paid' when x.paid>0 then 'partial' else 'pending' end as pay_status,
  b.status='active' and x.paid<x.total and (now() at time zone 'Asia/Kolkata')::date>b.due_date as overdue
from bills b cross join lateral(select
  coalesce((select sum(amount) from bill_lines where bill_id=b.id),0) total,
  coalesce((select sum(amount) from payment_allocations where bill_id=b.id and released_at is null),0) paid) x;

-- ===== V1.2.1 =====
create function app.is_credit(src text) returns boolean language sql immutable as $$ select src in('received','opening_credit','prepaid_adjustment') $$;
create function app.policy(a uuid,d date) returns text language sql stable set search_path=public as $$
  select coalesce(
   (select policy from rent_policies where account_id=a and effective_from<=d order by effective_from desc,created_at desc limit 1),
   (select rp.policy from rent_policies rp join rent_accounts r on r.workspace_id=rp.workspace_id
      where r.id=a and rp.account_id is null and rp.effective_from<=d order by rp.effective_from desc,rp.created_at desc limit 1),
   'arrears') $$;

create function app.allocate(t uuid) returns void language plpgsql set search_path=public as $$
declare p record; b record; left_ numeric; take numeric;
begin
  for p in select * from payments where tenant_id=t and incorrect_reason is null and app.is_credit(source) and app.free(id)>0 order by paid_on,created_at loop
    left_:=app.free(p.id);
    for b in select bi.id,bi.workspace_id from bills bi join rent_accounts a on a.id=bi.account_id
       where a.tenant_id=t and bi.status='active' order by (a.id is not distinct from p.account_id) desc, bi.bill_date, bi.period_start, bi.created_at loop
      exit when left_<=0;
      take:=least(left_, app.bill_total(b.id)-app.bill_paid(b.id));
      if take>0 then insert into payment_allocations(workspace_id,payment_id,bill_id,amount) values(b.workspace_id,p.id,b.id,take); left_:=left_-take; end if;
    end loop;
  end loop;
end $$;

-- opening > 0: tenant owes. opening < 0: non-cash advance credit.

create function add_reading(m uuid,v numeric,on_ date default null) returns uuid language plpgsql security definer set search_path=public as $$
declare w uuid; last_ meter_readings; r uuid; at_ timestamptz; begin
  select workspace_id into w from meters where id=m and retired_at is null for update; perform app.need(w);
  at_:=case when on_ is null then clock_timestamp() else (on_+time '12:00') at time zone 'Asia/Kolkata' end;
  if on_>app.today() then raise exception 'future_date'; end if;
  select * into last_ from meter_readings where meter_id=m order by read_at desc limit 1;
  if at_<=last_.read_at then raise exception 'reading_date_not_after_previous'; end if;
  if v<last_.value then raise exception 'reading_lower_than_previous'; end if;
  insert into meter_readings(workspace_id,meter_id,value,read_at,is_initial) values(w,m,v,at_,last_.id is null) returning id into r; return r; end $$;


-- A released share keeps its cycle: only that cycle's replacement (or a final bill) may take it.


create function app.maybe_archive(t uuid) returns void language plpgsql set search_path=public as $$
begin
  if not exists(select 1 from rent_accounts where tenant_id=t and status<>'closed')
     and not exists(select 1 from payments where tenant_id=t and app.is_credit(source) and app.free(id)>0) then
    update tenant_profiles set archived_at=now() where id=t and archived_at is null;
    update tenant_phones set released_at=now() where tenant_id=t and released_at is null;
  end if;
end $$;


-- every rental period up to the exit date, plus anything billed beyond it


-- final bill for the account being left. No proration: the landlord types rent and any prepaid credit.

-- ===== V1.2.2 =====
-- non-cash credit (deposit / transfer) applied only to one account; remembers the final bill that caused it
create function app.credit_account(a uuid,amt numeric,src text,on_ date,origin uuid default null) returns void language plpgsql set search_path=public as $$
declare r rent_accounts; p uuid; b record; take numeric; left_ numeric:=amt;
begin
  if amt<=0 then return; end if;
  select * into r from rent_accounts where id=a;
  insert into payments(workspace_id,tenant_id,account_id,source,amount,paid_on,request_id,origin_bill_id)
  values(r.workspace_id,r.tenant_id,a,src,amt,on_,gen_random_uuid(),origin) returning id into p;
  for b in select id from bills where account_id=a and status='active' order by bill_date,created_at loop
    take:=least(left_,app.bill_total(b.id)-app.bill_paid(b.id));
    if take>0 then insert into payment_allocations(workspace_id,payment_id,bill_id,amount) values(r.workspace_id,p,b.id,take); left_:=left_-take; end if;
  end loop;
end $$;


-- A meter only supplies a unit inside the dates of its assignment.

create function record_payment(t uuid,amt numeric,mode_ text,on_ date,req uuid,a uuid default null,ref text default null,note_ text default null)
returns uuid language plpgsql security definer set search_path=public as $$
declare w uuid; p payments; fp jsonb:=jsonb_build_object('tenant',t,'amount',amt::numeric(12,2),'mode',mode_,'paid_on',on_,'account',a,'reference',ref,'notes',note_); begin
  w:=app.lock_tenant(t);
  if amt<>round(amt,2) then raise exception 'too_many_decimals'; end if;
  select * into p from payments where request_id=req;
  if found then if p.workspace_id=w and p.request_fingerprint=fp then return p.id; end if; raise exception 'request_id_reused'; end if;
  if on_>app.today() then raise exception 'future_date'; end if;
  insert into payments(workspace_id,tenant_id,account_id,amount,mode,paid_on,reference,notes,request_id,request_fingerprint)
  values(w,t,a,amt,mode_,on_,ref,note_,req,fp) returning * into p;
  perform app.allocate(t); return p.id; end $$;


-- ----- common water must be fully allocated before any final money moves -----
create function app.need_water_closed(u uuid,on_ date) returns void language plpgsql set search_path=public as $$
begin if exists(select 1 from meter_units mu join meters m on m.id=mu.meter_id and m.is_common
   where mu.unit_id=u and mu.active @> on_
     and exists(select 1 from meter_readings x where x.meter_id=m.id and (x.read_at at time zone 'Asia/Kolkata')::date<on_)
     and not exists(select 1 from water_batches b where b.meter_id=m.id and b.period_end>=on_))
  then raise exception 'close_water_period_first'; end if; end $$;
-- every common meter the account was ever on, up to the day it left


create function app.add_prepaid(a uuid,amt numeric,on_ date,origin uuid) returns void language plpgsql set search_path=public as $$
declare r rent_accounts; cap numeric; begin
  select * into r from rent_accounts where id=a;
  select coalesce(sum(p.rent_paid) filter(where p.covers_after_exit),0) into cap from exit_preview(a,on_) p;
  if amt<0 or amt>cap then raise exception 'invalid_prepaid_credit'; end if;
  if amt>0 then insert into payments(workspace_id,tenant_id,account_id,source,amount,paid_on,reference,request_id,origin_bill_id)
    values(r.workspace_id,r.tenant_id,a,'prepaid_adjustment',amt,on_,'prepaid-rent:'||a,gen_random_uuid(),origin); end if; end $$;


create function app.unresolved_water(t uuid) returns boolean language sql stable set search_path=public as
$$ select exists(select 1 from water_shares s join rent_accounts r on r.id=s.account_id where r.tenant_id=t and s.bill_id is null) $$;


-- insert first, then compare every billed period with the full dated history; any change rolls the insert back
create function set_rent_policy(w uuid,policy_ text,effective date,a uuid default null) returns void language plpgsql security definer set search_path=public as $$
begin perform app.need(w); perform 1 from workspaces where id=w for update;
  if a is not null and not exists(select 1 from rent_accounts where id=a and workspace_id=w) then raise exception 'account_not_found'; end if;
  insert into rent_policies(workspace_id,account_id,policy,effective_from) values(w,a,policy_,effective);
  if exists(select 1 from bills b where b.workspace_id=w and b.status='active' and b.kind='cycle' and b.period_start>=effective
      and app.policy(b.account_id,b.period_start)<>b.rent_policy) then raise exception 'period_already_billed'; end if; end $$;

-- ===== V1.2.3 =====
create function app.take_shares(b uuid,a uuid) returns void language plpgsql set search_path=public as $$
declare s record; cyc int; begin
  select cycle_no into cyc from bills where id=b;
  for s in select * from water_shares where account_id=a and bill_id is null and (reserved_cycle is null or cyc is null or reserved_cycle=cyc) for update loop
    insert into bill_lines(workspace_id,bill_id,kind,amount,units,rate,note,water_share_id,reading_from,reading_to)
      select s.workspace_id,b,'water',round(coalesce(s.override_amount,s.amount),2),s.units,s.rate,case when s.estimated then 'estimated allocation' end,s.id,w.period_start,w.period_end
      from water_batches w where w.id=s.batch_id;
    update water_shares set bill_id=b where id=s.id;
  end loop;
end $$;


-- lines linked to a water share are never deleted or replaced here
create function edit_bill(b uuid,lines jsonb) returns void language plpgsql security definer set search_path=public as $$
declare t uuid; begin
  select a.tenant_id into t from bills x join rent_accounts a on a.id=x.account_id where x.id=b; perform app.lock_tenant(t);
  if not exists(select 1 from bills where id=b and status='active' and kind in('cycle','opening')) then raise exception 'not_editable'; end if;
  if exists(select 1 from bill_lines where bill_id=b and water_share_id is not null)
     and exists(select 1 from jsonb_array_elements(lines) x where x->>'kind'='water') then raise exception 'water_share_lines_are_protected'; end if;
  update payment_allocations set released_at=now() where bill_id=b and released_at is null;
  delete from bill_lines where bill_id=b and water_share_id is null;
  perform app.line(b,x->>'kind',(x->>'amount')::numeric,(x->>'units')::numeric,(x->>'rate')::numeric) from jsonb_array_elements(lines) x;
  perform app.allocate(t); end $$;

create function override_water(share uuid,amt numeric) returns void language plpgsql security definer set search_path=public as $$
declare w uuid; begin select workspace_id into w from water_shares where id=share; perform app.need(w);
  if amt<0 or amt<>round(amt,2) then raise exception 'invalid_water_amount'; end if;
  update water_shares set override_amount=amt where id=share and bill_id is null; if not found then raise exception 'already_billed'; end if; end $$;


create function exit_preview(a uuid,on_ date) returns table(cycle int,period_start date,period_end date,billed boolean,rent_billed numeric,rent_paid numeric,
  covers_after_exit boolean,cancelled_on_exit boolean) language plpgsql stable security definer set search_path=public as $$
#variable_conflict use_column
declare r rent_accounts; begin
  select * into r from rent_accounts where id=a; perform app.need(r.workspace_id);
  return query select n, app.anniversary(r.billing_anchor,n-1), app.anniversary(r.billing_anchor,n)-1, b.id is not null, x.rent,
      case when app.anniversary(r.billing_anchor,n-1)>=on_ then 0 else least(x.rent, greatest(0, app.bill_paid(b.id)-(app.bill_total(b.id)-x.rent))) end,
      b.id is not null and b.period_end>=on_ and b.period_start<on_,
      b.id is not null and b.period_start>=on_
    from generate_series(1,1200) n left join bills b on b.account_id=a and b.cycle_no=n and b.status='active'
    cross join lateral (select coalesce(sum(amount),0) rent from bill_lines l where l.bill_id=b.id and l.kind='rent') x
    where app.anniversary(r.billing_anchor,n-1)<on_ or b.id is not null order by n; end $$;

create function app.need_account_water(a uuid,left_on date) returns void language plpgsql set search_path=public as $$
declare r rent_accounts; begin
  select * into r from rent_accounts where id=a;
  if exists(select 1 from meter_units mu join meters m on m.id=mu.meter_id and m.is_common
     cross join lateral (select mu.active*daterange(r.billing_anchor,left_on) as used) x
     where mu.unit_id=r.unit_id and not isempty(x.used)
       and exists(select 1 from meter_readings q where q.meter_id=m.id and (q.read_at at time zone 'Asia/Kolkata')::date<upper(x.used))
       and not exists(select 1 from water_batches b where b.meter_id=m.id and b.period_end>=upper(x.used)))
  then raise exception 'close_water_period_first'; end if;
  if r.departure_on is distinct from left_on
     and exists(select 1 from water_shares s join water_batches b on b.id=s.batch_id where s.account_id=a and b.period_end>left_on)
  then raise exception 'water_period_includes_days_after_exit'; end if; end $$;


-- ===== V1.2.4 =====
create function app.rent(a uuid,d date) returns numeric language sql stable set search_path=public as
$$ select amount::numeric(12,2) from rate_history where account_id=a and kind='rent' and effective_from<=d order by effective_from desc,created_at desc limit 1 $$;
create function app.fixed_charge(u uuid,d date) returns numeric language sql stable set search_path=public as
$$ select amount::numeric(12,2) from rate_history where unit_id=u and kind='elec_fixed' and effective_from<=d order by effective_from desc,created_at desc limit 1 $$;
create function app.rate(a uuid,k text,at_ timestamptz) returns numeric language sql stable set search_path=public as $$
  select coalesce(
    (select amount from rate_history where account_id=a and kind=k and effective_at<=at_ order by effective_at desc,created_at desc limit 1),
    (select h.amount from rate_history h join rent_accounts r on r.property_id=h.property_id where r.id=a and h.account_id is null and h.kind=k and h.effective_at<=at_
       order by h.effective_at desc,h.created_at desc limit 1))::numeric(10,4) $$;

-- one line per run of consecutive readings that share a rate
create function app.meter_lines(b uuid,a uuid,ut text,m uuid,from_ uuid,to_ uuid) returns void language plpgsql set search_path=public as $$
declare q record; prev meter_readings; start_ meter_readings; cur numeric; rt numeric; w uuid; u numeric; begin
  select workspace_id into w from bills where id=b;
  select * into prev from meter_readings where id=from_; start_:=prev;
  cur:=app.rate(a,case ut when 'water' then 'water_rate' else 'elec_rate' end,prev.read_at);
  for q in select * from meter_readings where meter_id=m and read_at>prev.read_at
      and read_at<=(select read_at from meter_readings where id=to_) order by read_at loop
    rt:=app.rate(a,case ut when 'water' then 'water_rate' else 'elec_rate' end,prev.read_at);
    if rt<>cur then
      u:=prev.value-start_.value;
      insert into bill_lines(workspace_id,bill_id,kind,amount,units,rate,reading_from,reading_to)
        values(w,b,ut,round(u*cur,2),u,cur,(start_.read_at at time zone 'Asia/Kolkata')::date,(prev.read_at at time zone 'Asia/Kolkata')::date);
      start_:=prev; cur:=rt;
    end if;
    prev:=q;
  end loop;
  u:=prev.value-start_.value;
  insert into bill_lines(workspace_id,bill_id,kind,amount,units,rate,reading_from,reading_to)
    values(w,b,ut,round(u*cur,2),u,cur,(start_.read_at at time zone 'Asia/Kolkata')::date,(prev.read_at at time zone 'Asia/Kolkata')::date);
end $$;

create function app.bill_meters(b uuid,a uuid,ut text) returns void language plpgsql set search_path=public as $$
declare r rent_accounts; m record; f meter_readings; t meter_readings; cyc int; upto uuid; begin
  select * into r from rent_accounts where id=a; select cycle_no into cyc from bills where id=b;
  for m in select me.id,mu.active from meters me join meter_units mu on mu.meter_id=me.id
      where mu.unit_id=r.unit_id and me.utility=ut and not me.is_common and mu.active && daterange(r.billing_anchor,null) loop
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
      and (upper_inf(m.active) or (read_at at time zone 'Asia/Kolkata')::date<upper(m.active))
      and (r.departure_on is null or (read_at at time zone 'Asia/Kolkata')::date<=r.departure_on)   -- never past departure
      and (upto is null or read_at<=(select read_at from meter_readings where id=upto)) order by read_at desc limit 1;
    if t.id is null then continue; end if;
    perform app.meter_lines(b,a,ut,m.id,f.id,t.id);
    insert into bill_readings values(b,m.id,f.id,t.id);
  end loop;
end $$;

create function add_account(t uuid,u uuid,joined date,anchor date,rent_ numeric,occ int,opening numeric default 0,dep numeric default 0,
  elec_start numeric default null,water_start numeric default null) returns uuid language plpgsql security definer set search_path=public as $$
declare w uuid; un units; a uuid; b uuid; rd uuid; ut text; start_ numeric; m uuid; last_ meter_readings; at_ timestamptz;
begin
  w:=app.lock_tenant(t);
  select * into un from units where id=u and workspace_id=w and archived_at is null for update;
  if not found then raise exception 'unit_not_found'; end if;
  perform 1 from properties where id=un.property_id for update;
  if exists(select 1 from rent_accounts ra join units o on o.id=ra.unit_id where ra.status='active' and o.property_id=un.property_id and o.id<>u
     and (o.scope='building' or un.scope='building' or (o.floor_id=un.floor_id and (o.scope='floor' or un.scope='floor')))) then raise exception 'overlapping_occupancy'; end if;
  if dep<0 then raise exception 'invalid_deposit'; end if;
  insert into rent_accounts(workspace_id,property_id,tenant_id,unit_id,joined_on,billing_anchor,rent,occupants,deposit)
  values(w,un.property_id,t,u,joined,anchor,rent_,occ,dep) returning id into a;
  insert into rate_history(workspace_id,account_id,kind,amount) values(w,a,'rent',rent_);
  if dep>0 then insert into deposit_entries(workspace_id,account_id,kind,amount,entry_date,request_id) values(w,a,'opening',dep,least(anchor,app.today()),gen_random_uuid()); end if;
  foreach ut in array array['electricity','water'] loop
    if (ut='electricity' and un.elec_mode='meter') or (ut='water' and un.water_mode='meter') then
      start_:=case ut when 'electricity' then elec_start else water_start end;
      if start_ is null then raise exception 'initial_reading_required'; end if;
      select me.id into m from meters me join meter_units mu on mu.meter_id=me.id
        where mu.unit_id=u and me.utility=ut and me.retired_at is null and not me.is_common and mu.active @> app.today();
      if m is null then raise exception 'meter_not_configured'; end if;
      last_:=null; select * into last_ from meter_readings where meter_id=m order by read_at desc limit 1;
      if start_<last_.value then raise exception 'reading_lower_than_previous'; end if;
      -- the baseline is dated at the billing anchor, not at the moment of data entry
      at_:=case when anchor<app.today() then (anchor+time '12:00') at time zone 'Asia/Kolkata' else clock_timestamp() end;
      if last_.id is not null and at_<=last_.read_at then
        if (last_.read_at at time zone 'Asia/Kolkata')::date>anchor then raise exception 'anchor_predates_latest_reading'; end if;
        at_:=last_.read_at+interval '1 microsecond'; end if;
      insert into meter_readings(workspace_id,meter_id,value,read_at,is_initial) values(w,m,start_,at_,true) returning id into rd;
      insert into account_meter_starts values(w,a,m,rd);
    end if;
  end loop;
  if opening>0 then
    b:=app.new_bill(a,'opening',anchor); perform app.line(b,'opening',opening); perform app.allocate(t);
  elsif opening<0 then
    insert into payments(workspace_id,tenant_id,account_id,source,amount,paid_on,reference,request_id)
    values(w,t,a,'opening_credit',-opening,least(anchor,app.today()),'opening-balance:'||a,gen_random_uuid());
    perform app.allocate(t);
  end if;
  return a;
end $$;

create function generate_bill(a uuid,cycle int,elec_manual numeric default 0,water_manual numeric default 0,maint numeric default 0,other numeric default 0)
returns uuid language plpgsql security definer set search_path=public as $$
declare r rent_accounts; un units; b uuid; ps date; pe date; pol text; ready date; begin
  select * into r from rent_accounts where id=a; perform app.lock_tenant(r.tenant_id);
  select * into r from rent_accounts where id=a;
  select id into b from bills where account_id=a and cycle_no=cycle and status='active';
  if found then return b; end if;
  if r.status<>'active' or cycle<1 then raise exception 'not_ready'; end if;
  ps:=app.anniversary(r.billing_anchor,cycle-1); pe:=app.anniversary(r.billing_anchor,cycle)-1;
  if ps>=r.departure_on then raise exception 'period_starts_after_departure'; end if;
  pol:=app.policy(a,ps); ready:=case pol when 'advance' then ps else pe+1 end;
  if ready>app.today() then raise exception 'not_ready'; end if;
  if cycle>1 and not exists(select 1 from bills where account_id=a and cycle_no=cycle-1 and status='active') then raise exception 'previous_period_unbilled'; end if;
  select * into un from units where id=r.unit_id;
  b:=app.new_bill(a,'cycle',ready,cycle);
  update bills set period_start=ps,period_end=pe,rent_policy=pol where id=b;
  perform app.line(b,'rent',app.rent(a,ps));
  if un.elec_mode='meter' then perform app.bill_meters(b,a,'electricity');
  elsif un.elec_mode='fixed' then perform app.line(b,'electricity',app.fixed_charge(un.id,ps));
  elsif un.elec_mode='manual' then perform app.line(b,'electricity',elec_manual); end if;
  if un.water_mode='meter' then perform app.bill_meters(b,a,'water');
  elsif un.water_mode='manual' and water_manual>0 then perform app.line(b,'water',water_manual); end if;
  perform app.take_shares(b,a);
  if maint>0 then perform app.line(b,'maintenance',maint); end if;
  if other>0 then perform app.line(b,'other',other); end if;
  perform app.allocate(r.tenant_id);
  return b; end $$;

create function app.move_out(a uuid,on_ date,final_rent numeric,elec_manual numeric,water_manual numeric,other numeric,prepaid_credit numeric)
returns uuid language plpgsql set search_path=public as $$
declare r rent_accounts; un units; b uuid; paid numeric; first_unbilled date; c record; dropped uuid[]:='{}'; ut text; m record; begin
  select * into r from rent_accounts where id=a;
  if r.status<>'active' then raise exception 'not_active'; end if;
  if on_>app.today() or on_<r.billing_anchor then raise exception 'invalid_exit_date'; end if;
  if r.departure_on is null then raise exception 'departure_not_recorded'; end if;
  if r.departure_on<>on_ then raise exception 'exit_date_differs_from_departure'; end if;
  perform app.need_account_water(a,on_);
  for c in select id from bills where account_id=a and kind='cycle' and status='active' and period_start>=on_ order by cycle_no desc loop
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
    select workspace_id,b,kind,amount,'carried from cancelled bill' from bill_lines
    where bill_id=any(dropped) and units is null and water_share_id is null and amount>0
      and (kind in('water','other') or (kind='electricity' and un.elec_mode='manual'));
  if elec_manual>0 then perform app.line(b,'electricity',elec_manual); end if;
  if water_manual>0 then perform app.line(b,'water',water_manual); end if;
  if other>0 then perform app.line(b,'other',other); end if;
  perform app.add_prepaid(a,coalesce(prepaid_credit,0),on_,b);
  perform app.allocate(r.tenant_id);
  return b;
end $$;

create function cancel_bill(b uuid,reason text,refunds_ jsonb default '[]') returns void language plpgsql security definer set search_path=public as $$
declare t uuid; w uuid; x record; had numeric; left_ numeric; exited date; begin
  select a.tenant_id,a.exited_on into t,exited from bills bi join rent_accounts a on a.id=bi.account_id where bi.id=b; w:=app.lock_tenant(t);
  if not exists(select 1 from bills where id=b and status='active' and kind in('cycle','opening')) then raise exception 'not_cancellable'; end if;
  if nullif(trim(reason),'') is null then raise exception 'reason_required'; end if;
  if exists(select 1 from water_shares where bill_id=b) and exists(select 1 from bills bx join rent_accounts ba on ba.id=bx.account_id where bx.id=b and ba.status<>'active')
    then raise exception 'water_bill_of_exited_account'; end if;
  refunds_:=coalesce(refunds_,'[]');
  if exists(select 1 from jsonb_array_elements(refunds_) y where coalesce((y->>'amount')::numeric,0)<=0 or (y->>'amount')::numeric<>round((y->>'amount')::numeric,2))
    then raise exception 'invalid_refund_amount'; end if;
  if exists(select 1 from jsonb_array_elements(refunds_) y where coalesce(y->>'mode','') not in('cash','upi','bank')) then raise exception 'refund_mode_required'; end if;
  if exists(select 1 from jsonb_array_elements(refunds_) y join payments p on p.id=(y->>'payment_id')::uuid
       where coalesce((y->>'date')::date,app.today())>app.today() or coalesce((y->>'date')::date,app.today())<greatest(p.paid_on,coalesce(exited,p.paid_on)))
    then raise exception 'invalid_refund_date'; end if;
  for x in select (y->>'payment_id')::uuid pid, sum((y->>'amount')::numeric) amt from jsonb_array_elements(refunds_) y group by 1 loop
    select coalesce(sum(al.amount),0) into had from payment_allocations al join payments p on p.id=al.payment_id
      where al.bill_id=b and al.payment_id=x.pid and al.released_at is null and p.source='received';
    left_:=null; select p.amount-coalesce((select sum(amount) from refunds where payment_id=p.id),0) into left_ from payments p
      where p.id=x.pid and p.tenant_id=t and p.incorrect_reason is null;
    if x.amt>had or left_ is null or x.amt>left_ then raise exception 'refund_exceeds_paid_on_bill'; end if;
  end loop;
  update payment_allocations set released_at=now() where bill_id=b and released_at is null;
  update bills set status='cancelled',cancel_reason=reason where id=b;
  update water_shares set bill_id=null where bill_id=b;
  insert into refunds(workspace_id,payment_id,amount,request_id,mode,refunded_on,reference)
    select w,(y->>'payment_id')::uuid,sum((y->>'amount')::numeric),gen_random_uuid(),y->>'mode',coalesce((y->>'date')::date,app.today()),y->>'reference'
    from jsonb_array_elements(refunds_) y group by 2,5,6,7;
  perform app.allocate(t); end $$;

create function refund_advance(pid uuid,amt numeric,req uuid,mode_ text default null,on_ date default null,ref text default null)
returns void language plpgsql security definer set search_path=public as $$
declare p payments; w uuid; x refunds; d date; fp jsonb; begin
  select * into p from payments where id=pid; w:=app.lock_tenant(p.tenant_id);
  if mode_ is null or mode_ not in('cash','upi','bank') then raise exception 'refund_mode_required'; end if;
  select * into x from refunds where request_id=req;
  d:=coalesce(on_,x.refunded_on,app.today());
  fp:=jsonb_build_object('payment',pid,'amount',amt::numeric(12,2),'mode',mode_,'date',d,'reference',ref);
  if x.id is not null then if x.workspace_id=w and x.request_fingerprint=fp then return; end if; raise exception 'request_id_reused'; end if;
  if d>app.today() or d<p.paid_on or d<(select exited_on from rent_accounts where id=p.account_id) then raise exception 'invalid_refund_date'; end if;
  if app.unresolved_water(p.tenant_id) then raise exception 'unbilled_water'; end if;
  if not app.is_credit(p.source) or amt<=0 or amt<>round(amt,2) or amt>app.free(pid) then raise exception 'exceeds_advance'; end if;
  insert into refunds(workspace_id,payment_id,amount,request_id,mode,refunded_on,reference,request_fingerprint) values(w,pid,amt,req,mode_,d,ref,fp);
  perform app.maybe_archive(p.tenant_id); end $$;

create function split_water_amount(p uuid,total numeric,accounts uuid[],req uuid) returns uuid language plpgsql security definer set search_path=public as $$
declare w uuid; ids uuid[]; occ int[]; parts numeric[]; fp jsonb; x water_batches; begin
  select workspace_id into w from properties where id=p for update; perform app.need(w);
  if total is null or total<0 or total<>round(total,2) then raise exception 'invalid_water_total'; end if;
  fp:=jsonb_build_object('property',p,'total',total::numeric(12,2),'accounts',(select jsonb_agg(distinct v order by v) from unnest(accounts) v));
  select * into x from water_batches where id=req;
  if found then if x.workspace_id=w and x.request_fingerprint=fp then return req; end if; raise exception 'request_id_reused'; end if;
  select array_agg(id order by id),array_agg(occupants order by id) into ids,occ from rent_accounts where property_id=p and status='active' and id=any(accounts);
  if ids is null then raise exception 'no_occupied_units'; end if;
  insert into water_batches(id,workspace_id,property_id,total_amount,request_fingerprint) values(req,w,p,total,fp);
  parts:=app.split(total,occ,2);
  for i in 1..array_length(ids,1) loop insert into water_shares(workspace_id,batch_id,account_id,occupants,amount) values(w,req,ids[i],occ[i],parts[i]); end loop;
  return req; end $$;

-- price changes. Rent and fixed charges: periods starting after today. Rates: intervals that start from now on.
create function set_rent(a uuid,amount_ numeric) returns date language plpgsql security definer set search_path=public as $$
declare r rent_accounts; begin
  select * into r from rent_accounts where id=a; perform app.lock_tenant(r.tenant_id);
  if r.status<>'active' or amount_ is null or amount_<0 or amount_<>round(amount_,2) then raise exception 'invalid_change'; end if;
  insert into rate_history(workspace_id,account_id,kind,amount,effective_from) values(r.workspace_id,a,'rent',amount_,app.today()+1);
  update rent_accounts set rent=amount_ where id=a; return app.today()+1; end $$;
create function set_property_rates(p uuid,e numeric,wr numeric) returns void language plpgsql security definer set search_path=public as $$
declare o properties; at_ timestamptz:=clock_timestamp(); begin
  select * into o from properties where id=p for update; perform app.need(o.workspace_id);
  if e<0 or wr<0 then raise exception 'invalid_change'; end if;
  update properties set elec_rate=e,water_rate=wr where id=p;
  if e<>o.elec_rate then
    insert into rate_history(workspace_id,property_id,kind,amount,effective_at) values(o.workspace_id,p,'elec_rate',e,at_);
    insert into rate_history(workspace_id,account_id,kind,amount,effective_at) select workspace_id,id,'elec_rate',null,at_ from rent_accounts where property_id=p;
    update rent_accounts set elec_rate=null where property_id=p; end if;
  if wr<>o.water_rate then
    insert into rate_history(workspace_id,property_id,kind,amount,effective_at) values(o.workspace_id,p,'water_rate',wr,at_);
    insert into rate_history(workspace_id,account_id,kind,amount,effective_at) select workspace_id,id,'water_rate',null,at_ from rent_accounts where property_id=p;
    update rent_accounts set water_rate=null where property_id=p; end if;
end $$;
create function set_account_rates(a uuid,e numeric,wr numeric) returns void language plpgsql security definer set search_path=public as $$
declare r rent_accounts; at_ timestamptz:=clock_timestamp(); begin
  select * into r from rent_accounts where id=a; perform app.lock_tenant(r.tenant_id);
  if r.status<>'active' or e<0 or wr<0 then raise exception 'invalid_change'; end if;
  if e is distinct from r.elec_rate then insert into rate_history(workspace_id,account_id,kind,amount,effective_at) values(r.workspace_id,a,'elec_rate',e,at_); end if;
  if wr is distinct from r.water_rate then insert into rate_history(workspace_id,account_id,kind,amount,effective_at) values(r.workspace_id,a,'water_rate',wr,at_); end if;
  update rent_accounts set elec_rate=e,water_rate=wr where id=a; end $$;

create function invite_co_owner(w uuid,mail text,hash text) returns uuid language plpgsql security definer set search_path=public as $$
declare i uuid; begin
  perform 1 from workspaces where id=w for update;
  if not exists(select 1 from workspace_members m join workspaces x on x.id=m.workspace_id and x.deleted_at is null where m.workspace_id=w and m.user_id=auth.uid() and m.role='owner')
    then raise exception 'not_authorised' using errcode='42501'; end if;
  if exists(select 1 from workspace_members where workspace_id=w and role='co_owner') then raise exception 'co_owner_exists'; end if;
  update invitations set revoked_at=now() where workspace_id=w and accepted_at is null and revoked_at is null;   -- only the newest is live
  insert into invitations(workspace_id,email,token_hash,expires_at) values(w,lower(mail),hash,now()+interval '48 hours') returning id into i; return i; end $$;

