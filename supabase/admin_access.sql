-- Secret Santa: eseguire nel SQL Editor come postgres.
-- Conserva il codice restituito dall'ultima SELECT, non pubblicarlo su GitHub.
-- Una nuova esecuzione ruota il codice, senza cancellare gruppi o amministratori esistenti.
begin;
create table if not exists public.ss_admin_users (
 user_id uuid primary key references auth.users(id) on delete cascade
);
create table if not exists public.ss_admin_activation (
 id boolean primary key default true check(id),
 code_hash bytea not null
);
alter table public.ss_admin_users enable row level security;
alter table public.ss_admin_activation enable row level security;
revoke all on public.ss_admin_users, public.ss_admin_activation from public, anon, authenticated;

create or replace function public.ss_is_admin() returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.ss_admin_users where user_id=auth.uid());
$$;
create or replace function public.ss_activate_admin(p_key text) returns boolean
language plpgsql security definer set search_path='' as $$
declare u uuid:=public.ss_uid();
begin
 if public.ss_is_admin() then return true; end if;
 if p_key is null or char_length(p_key)<>64 or not exists(
   select 1 from public.ss_admin_activation
   where id=true and code_hash=extensions.digest(trim(p_key),'sha256')
 ) then raise exception 'Codice amministratore non valido.' using errcode='42501'; end if;
 insert into public.ss_admin_users(user_id) values(u) on conflict do nothing;
 return true;
end $$;

create or replace function public.ss_create(p_name text,p_budget numeric,p_date date,p_place text,p_message text,p_rules text,p_person text,p_avatar text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare g public.ss_groups; u uuid:=public.ss_uid(); begin
 if not public.ss_is_admin() then raise exception 'Solo l’amministratore può creare gruppi.' using errcode='42501'; end if;
 if p_date is null or p_budget is null or p_budget<0 or p_budget>100000 then raise exception 'Data o budget non validi.'; end if;
 insert into public.ss_groups(name,budget,event_date,place,message,rules) values(trim(p_name),p_budget,p_date,left(coalesce(p_place,''),150),left(coalesce(p_message,''),500),left(coalesce(p_rules,''),1000)) returning * into g;
 insert into public.ss_members(group_id,user_id,name,avatar,is_host) values(g.id,u,trim(p_person),left(coalesce(p_avatar,'🎅'),16),true);
 return jsonb_build_object('code',g.code); end $$;

revoke all on function public.ss_is_admin(), public.ss_activate_admin(text), public.ss_create(text,numeric,date,text,text,text,text,text) from public, anon, authenticated;
grant execute on function public.ss_is_admin(), public.ss_activate_admin(text), public.ss_create(text,numeric,date,text,text,text,text,text) to authenticated;

-- Genera un codice casuale da 256 bit. Solo il suo hash resta nel database.
create temporary table ss_new_admin_code on commit preserve rows as
select encode(extensions.gen_random_bytes(32),'hex') as admin_code;
insert into public.ss_admin_activation(id,code_hash)
select true,extensions.digest(admin_code,'sha256') from ss_new_admin_code
on conflict(id) do update set code_hash=excluded.code_hash;
commit;
select admin_code from ss_new_admin_code;
drop table ss_new_admin_code;
