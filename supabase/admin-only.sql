-- Eseguire una sola volta in Supabase SQL Editor (progetto già configurato).
-- L'ultima query genera il codice privato monouso. Non condividerlo.
begin;
create table public.ss_creator_access (
 singleton boolean primary key default true check (singleton),
 admin_id uuid,
 claim_hash bytea
);
insert into public.ss_creator_access(singleton) values(true);
alter table public.ss_creator_access enable row level security;
revoke all on public.ss_creator_access from public, anon, authenticated;

create function public.ss_can_create() returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.ss_creator_access where admin_id=auth.uid());
$$;

create function public.ss_claim_admin(p_key text) returns boolean
language plpgsql security definer set search_path='' as $$
declare u uuid:=public.ss_uid();
begin
 if p_key is null or length(p_key)<>64 then raise exception 'Codice amministratore non valido.'; end if;
 update public.ss_creator_access
 set admin_id=u, claim_hash=null
 where singleton and admin_id is null and claim_hash=extensions.digest(p_key,'sha256');
 if not found then raise exception 'Codice amministratore non valido o già utilizzato.'; end if;
 return true;
end $$;

revoke all on function public.ss_can_create() from public, anon, authenticated;
revoke all on function public.ss_claim_admin(text) from public, anon, authenticated;
grant execute on function public.ss_can_create() to authenticated;
grant execute on function public.ss_claim_admin(text) to authenticated;

create or replace function public.ss_create(p_name text,p_budget numeric,p_date date,p_place text,p_message text,p_rules text,p_person text,p_avatar text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare g public.ss_groups; u uuid:=public.ss_uid(); begin
 if not public.ss_can_create() then raise exception 'Solo l’amministratore può creare gruppi.'; end if;
 if p_date is null or p_budget is null or p_budget<0 or p_budget>100000 then raise exception 'Data o budget non validi.'; end if;
 insert into public.ss_groups(name,budget,event_date,place,message,rules) values(trim(p_name),p_budget,p_date,left(coalesce(p_place,''),150),left(coalesce(p_message,''),500),left(coalesce(p_rules,''),1000)) returning * into g;
 insert into public.ss_members(group_id,user_id,name,avatar,is_host) values(g.id,u,trim(p_person),left(coalesce(p_avatar,'🎅'),16),true);
 return jsonb_build_object('code',g.code); end $$;

revoke all on function public.ss_create(text,numeric,date,text,text,text,text,text) from public, anon, authenticated;
grant execute on function public.ss_create(text,numeric,date,text,text,text,text,text) to authenticated;
commit;

-- Copiare il valore admin_code dal risultato. Questo blocco può essere rieseguito
-- prima dell'attivazione per generare un nuovo codice (annulla quello precedente).
with token as materialized (select encode(extensions.gen_random_bytes(32),'hex') as code)
update public.ss_creator_access a set claim_hash=extensions.digest(t.code,'sha256')
from token t where a.singleton and a.admin_id is null
returning t.code as admin_code;
