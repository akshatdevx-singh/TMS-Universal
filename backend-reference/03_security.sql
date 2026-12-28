-- TMS Universal SQL V1.2.4 (see CHANGELOG.md)
create function app.audit() returns trigger language plpgsql security definer set search_path=public as $$
declare j jsonb:=to_jsonb(case when tg_op='DELETE' then old else new end); w uuid; begin
  w:=coalesce(j->>'workspace_id',case when tg_table_name='workspaces' then j->>'id' end)::uuid;
  if w is null and tg_table_name='meter_units' then select workspace_id into w from meters where id=(j->>'meter_id')::uuid; end if;
  if w is null and tg_table_name='bill_readings' then select workspace_id into w from bills where id=(j->>'bill_id')::uuid; end if;
  insert into audit_log(workspace_id,actor,table_name,action,old_row,new_row)
  values(w,auth.uid(),tg_table_name,tg_op,
   case when tg_op<>'INSERT' then to_jsonb(old) end, case when tg_op<>'DELETE' then to_jsonb(new) end); return null; end $$;
do $$ declare t record; begin
  revoke all on all tables in schema public from anon,authenticated;
  revoke execute on all functions in schema public from public,anon,authenticated;
  revoke execute on all functions in schema app from public;
  for t in select tablename n from pg_tables where schemaname='public' loop
    execute format('alter table %I enable row level security',t.n);
    if t.n not in('audit_log','portal_rate') then execute format('create trigger audit after insert or update or delete on %I for each row execute function app.audit()',t.n); end if;
  end loop;
  -- read: members of the row's workspace
  for t in select table_name n from information_schema.columns c join pg_tables p on p.tablename=c.table_name and p.schemaname='public'
      where table_schema='public' and column_name='workspace_id' and table_name not in('invitations','portal_links','bill_reversals','credit_reversals','share_corrections','rate_history','deposit_entries','water_variances') loop
    execute format('grant select on %I to authenticated',t.n);
    execute format('create policy member_read on %I for select to authenticated using(app.member(workspace_id))',t.n);
  end loop;
  -- direct writes only for non-money records
  for t in select unnest(array['properties','floors','units','tenant_profiles','tenant_phones','meters','documents']) n loop
    execute format('grant insert,update on %I to authenticated',t.n);
    execute format('create policy member_add on %I for insert to authenticated with check(app.member(workspace_id))',t.n);
    execute format('create policy member_edit on %I for update to authenticated using(app.member(workspace_id)) with check(app.member(workspace_id))',t.n);
  end loop;
end $$;
-- rates change only through set_property_rates
revoke update on properties from authenticated;
grant update(name,address,city,state,pin,description,structure,archived_at) on properties to authenticated;
grant select on workspaces,meter_units,bill_readings,bill_status to authenticated;
create policy r on workspaces for select to authenticated using(app.member(id));
grant update(name,upi_id,upi_name) on workspaces to authenticated;
create policy u on workspaces for update to authenticated using(app.member(id)) with check(app.member(id));
grant insert,update on meter_units to authenticated;
create policy m on meter_units for all to authenticated using(exists(select 1 from meters x where x.id=meter_id and app.member(x.workspace_id)))
  with check(exists(select 1 from meters x where x.id=meter_id and app.member(x.workspace_id)));
create policy r on bill_readings for select to authenticated using(exists(select 1 from bills x where x.id=bill_id and app.member(x.workspace_id)));
grant update(rent,occupants,deposit,elec_rate,water_rate) on rent_accounts to authenticated;
create policy u on rent_accounts for update to authenticated using(app.member(workspace_id)) with check(app.member(workspace_id));
grant usage on schema app to authenticated;
grant execute on function app.member(uuid) to authenticated;
-- function permissions: one allow-list at the end of 04_decisions.sql
-- portal_rate has RLS and no policy: service_role functions only
-- storage: <workspace>/<tenant>/<file>
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
  values('documents','documents',false,5242880,array['image/jpeg','image/png']);
create policy doc_read on storage.objects for select to authenticated using(bucket_id='documents' and
  exists(select 1 from workspace_members m where m.user_id=auth.uid() and m.workspace_id::text=split_part(name,'/',1) and app.member(m.workspace_id)));
create policy doc_add on storage.objects for insert to authenticated with check(bucket_id='documents' and
  exists(select 1 from tenant_profiles t where t.id::text=split_part(name,'/',2) and t.workspace_id::text=split_part(name,'/',1) and app.member(t.workspace_id)));
do $$ begin if exists(select 1 from pg_publication where pubname='supabase_realtime') then
  alter publication supabase_realtime add table bills,bill_lines,payments,payment_allocations,rent_accounts,meter_readings; end if; end $$;
grant select,insert,update on portal_links to service_role;
