-- Secret Santa • run once in a fresh Supabase project, as postgres.
begin;
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create table public.ss_groups (
 id uuid primary key default gen_random_uuid(), code text not null unique default encode(extensions.gen_random_bytes(16),'hex'),
 name text not null check (char_length(name) between 1 and 80), budget numeric(8,2) not null check (budget>=0),
 event_date date not null, place text not null default '', message text not null default '', rules text not null default '',
 drawn_at timestamptz, created_at timestamptz not null default now()
);
create table public.ss_members (
 id uuid primary key default gen_random_uuid(), group_id uuid not null references public.ss_groups on delete cascade,
 user_id uuid not null, name text not null check(char_length(name) between 1 and 40),
 avatar text not null default '🎅', wishes text not null default '', avoid text not null default '',
 is_host boolean not null default false, opened_at timestamptz, recovery_hash bytea,
 unique(group_id,user_id), unique(group_id,id), unique(group_id,recovery_hash)
);
create unique index ss_member_name on public.ss_members(group_id,lower(name));
create unique index ss_one_host on public.ss_members(group_id) where is_host;
create table public.ss_assignments (
 group_id uuid not null references public.ss_groups on delete cascade, giver uuid not null, recipient uuid not null,
 primary key(group_id,giver), unique(group_id,recipient), check(giver<>recipient),
 foreign key(group_id,giver) references public.ss_members(group_id,id) on delete cascade,
 foreign key(group_id,recipient) references public.ss_members(group_id,id) on delete cascade
);
create table public.ss_exclusions (
 group_id uuid not null references public.ss_groups on delete cascade, giver uuid not null, recipient uuid not null,
 primary key(group_id,giver,recipient), check(giver<>recipient),
 foreign key(group_id,giver) references public.ss_members(group_id,id) on delete cascade,
 foreign key(group_id,recipient) references public.ss_members(group_id,id) on delete cascade
);
-- All access is through narrowly scoped RPCs; no direct table access even for authenticated users.
alter table public.ss_groups enable row level security;
alter table public.ss_members enable row level security;
alter table public.ss_assignments enable row level security;
alter table public.ss_exclusions enable row level security;
revoke all on public.ss_groups, public.ss_members, public.ss_assignments, public.ss_exclusions from public, anon, authenticated;

create function public.ss_uid() returns uuid language plpgsql stable set search_path='' as $$
declare u uuid:=auth.uid(); begin if u is null then raise exception 'Sessione non valida.'; end if; return u; end $$;
create function public.ss_lock(p_code text) returns public.ss_groups language plpgsql security definer set search_path='' as $$
declare g public.ss_groups; begin select * into g from public.ss_groups where code=p_code for update; if not found then raise exception 'Gruppo non trovato.'; end if; return g; end $$;
create function public.ss_me(p_group uuid) returns public.ss_members language plpgsql stable security definer set search_path='' as $$
declare m public.ss_members; begin select * into m from public.ss_members where group_id=p_group and user_id=public.ss_uid(); if not found then raise exception 'Non fai parte del gruppo.'; end if; return m; end $$;
create function public.ss_create(p_name text,p_budget numeric,p_date date,p_place text,p_message text,p_rules text,p_person text,p_avatar text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare g public.ss_groups; u uuid:=public.ss_uid(); begin
 if p_date is null or p_budget is null or p_budget<0 or p_budget>100000 then raise exception 'Data o budget non validi.'; end if;
 insert into public.ss_groups(name,budget,event_date,place,message,rules) values(trim(p_name),p_budget,p_date,left(coalesce(p_place,''),150),left(coalesce(p_message,''),500),left(coalesce(p_rules,''),1000)) returning * into g;
 insert into public.ss_members(group_id,user_id,name,avatar,is_host) values(g.id,u,trim(p_person),left(coalesce(p_avatar,'🎅'),16),true);
 return jsonb_build_object('code',g.code); end $$;
create function public.ss_join(p_code text,p_name text,p_avatar text,p_wishes text,p_avoid text) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=public.ss_uid(); g public.ss_groups:=public.ss_lock(p_code); begin
 if exists(select 1 from public.ss_members where group_id=g.id and user_id=u) then return jsonb_build_object('code',g.code); end if;
 if g.drawn_at is not null then raise exception 'Le iscrizioni sono chiuse.'; end if;
 if (select count(*) from public.ss_members where group_id=g.id)>=50 then raise exception 'Gruppo al completo (50 persone).'; end if;
 if exists(select 1 from public.ss_members where group_id=g.id and lower(name)=lower(trim(p_name))) then raise exception 'Nome già utilizzato: scegli un nome diverso.'; end if;
 insert into public.ss_members(group_id,user_id,name,avatar,wishes,avoid) values(g.id,u,trim(p_name),left(coalesce(p_avatar,'🎅'),16),left(coalesce(p_wishes,''),1000),left(coalesce(p_avoid,''),500));
 return jsonb_build_object('code',g.code); end $$;
create function public.ss_list() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('code',g.code,'name',g.name,'date',g.event_date,'drawn',g.drawn_at is not null) order by g.created_at desc),'[]'::jsonb) from public.ss_groups g join public.ss_members m on m.group_id=g.id where m.user_id=public.ss_uid(); $$;
create function public.ss_view(p_code text) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare g public.ss_groups; m public.ss_members; members jsonb; exclusions jsonb; begin
 perform public.ss_uid(); select * into g from public.ss_groups where code=p_code; if not found then raise exception 'Gruppo non trovato.'; end if;
 select * into m from public.ss_members where group_id=g.id and user_id=auth.uid();
 if not found then return jsonb_build_object('joined',false,'name',g.name,'budget',g.budget,'date',g.event_date,'closed',g.drawn_at is not null); end if;
 select jsonb_agg(jsonb_build_object('id',id,'name',name,'avatar',avatar,'host',is_host,'opened',opened_at is not null) order by name) into members from public.ss_members where group_id=g.id;
 if m.is_host then select coalesce(jsonb_agg(jsonb_build_object('giver',giver,'recipient',recipient)),'[]'::jsonb) into exclusions from public.ss_exclusions where group_id=g.id; end if;
 return jsonb_build_object('joined',true,'code',g.code,'name',g.name,'budget',g.budget,'date',g.event_date,'place',g.place,'message',g.message,'rules',g.rules,'drawn',g.drawn_at is not null,'members',members,'exclusions',coalesce(exclusions,'[]'::jsonb),'me',jsonb_build_object('id',m.id,'name',m.name,'avatar',m.avatar,'host',m.is_host,'opened',m.opened_at is not null,'wishes',m.wishes,'avoid',m.avoid)); end $$;
create function public.ss_profile(p_code text,p_avatar text,p_wishes text,p_avoid text) returns void language plpgsql security definer set search_path='' as $$
declare g public.ss_groups:=public.ss_lock(p_code); m public.ss_members:=public.ss_me(g.id); begin
 update public.ss_members set avatar=left(coalesce(p_avatar,'🎅'),16),wishes=left(coalesce(p_wishes,''),1000),avoid=left(coalesce(p_avoid,''),500) where id=m.id; end $$;
create function public.ss_settings(p_code text,p_name text,p_budget numeric,p_date date,p_place text,p_message text,p_rules text) returns void language plpgsql security definer set search_path='' as $$
declare g public.ss_groups:=public.ss_lock(p_code); m public.ss_members:=public.ss_me(g.id); begin
 if not m.is_host or g.drawn_at is not null then raise exception 'Modifica non autorizzata.'; end if;
 if p_date is null or p_budget is null or p_budget<0 or p_budget>100000 then raise exception 'Data o budget non validi.'; end if;
 update public.ss_groups set name=trim(p_name),budget=p_budget,event_date=p_date,place=left(coalesce(p_place,''),150),message=left(coalesce(p_message,''),500),rules=left(coalesce(p_rules,''),1000) where id=g.id; end $$;
create function public.ss_remove(p_code text,p_member uuid) returns void language plpgsql security definer set search_path='' as $$
declare g public.ss_groups:=public.ss_lock(p_code); m public.ss_members:=public.ss_me(g.id); begin
 if not m.is_host or g.drawn_at is not null or p_member=m.id then raise exception 'Rimozione non autorizzata.'; end if;
 delete from public.ss_members where group_id=g.id and id=p_member and not is_host; end $$;
create function public.ss_exclude(p_code text,p_giver uuid,p_recipient uuid,p_remove boolean) returns void language plpgsql security definer set search_path='' as $$
declare g public.ss_groups:=public.ss_lock(p_code); m public.ss_members:=public.ss_me(g.id); begin
 if not m.is_host or g.drawn_at is not null then raise exception 'Modifica non autorizzata.'; end if;
 if p_remove then delete from public.ss_exclusions where group_id=g.id and giver=p_giver and recipient=p_recipient;
 else insert into public.ss_exclusions values(g.id,p_giver,p_recipient) on conflict do nothing; end if; end $$;
-- Uniform integer 1..n via rejection sampling, avoiding modulo bias.
create function public.ss_rand(p_n integer) returns integer language plpgsql volatile set search_path='' as $$
declare b bytea; v integer; lim integer:=65536-(65536%p_n); begin loop b:=extensions.gen_random_bytes(2); v:=get_byte(b,0)*256+get_byte(b,1); if v<lim then return 1+v%p_n; end if; end loop; end $$;
-- Bipartite matching feasibility test: augment a matching with BFS paths.
create function public.ss_feasible(p_allowed boolean[],p_n integer) returns boolean language plpgsql immutable set search_path='' as $$
declare matched int[]:=array_fill(0,array[p_n]); parent int[]; seen boolean[]; q int[]; head int; left_id int; right_id int; free_id int; old_right int; start_id int;
begin
 for start_id in 1..p_n loop
  parent:=array_fill(0,array[p_n]); seen:=array_fill(false,array[p_n]); q:=array[start_id]; seen[start_id]:=true; head:=1; free_id:=0;
  while head<=cardinality(q) and free_id=0 loop
   left_id:=q[head]; head:=head+1;
   for right_id in 1..p_n loop
    if p_allowed[(left_id-1)*p_n+right_id] and parent[right_id]=0 then
     parent[right_id]:=left_id;
     if matched[right_id]=0 then free_id:=right_id; exit; end if;
     if not seen[matched[right_id]] then seen[matched[right_id]]:=true; q:=array_append(q,matched[right_id]); end if;
    end if;
   end loop;
  end loop;
  if free_id=0 then return false; end if;
  while free_id<>0 loop
   left_id:=parent[free_id]; old_right:=coalesce(array_position(matched,left_id),0); matched[free_id]:=left_id; free_id:=old_right;
  end loop;
 end loop; return true;
end $$;
create function public.ss_draw(p_code text) returns void language plpgsql security definer set search_path='' as $$
declare g public.ss_groups:=public.ss_lock(p_code); m public.ss_members:=public.ss_me(g.id); ids uuid[]; perm integer[]; allowed boolean[]; n integer; i integer; j integer; tmp integer; tries integer; valid boolean:=false;
begin
 if not m.is_host then raise exception 'Solo l’organizzatore può estrarre.'; end if;
 if g.drawn_at is not null then raise exception 'Estrazione già completata.'; end if;
 select array_agg(id order by id) into ids from public.ss_members where group_id=g.id; n:=coalesce(cardinality(ids),0);
 if n<3 then raise exception 'Servono almeno tre partecipanti.'; end if;
 select array_agg(a.i<>b.j and not exists(select 1 from public.ss_exclusions e where e.group_id=g.id and e.giver=ids[a.i] and e.recipient=ids[b.j]) order by a.i,b.j) into allowed from generate_series(1,n) a(i) cross join generate_series(1,n) b(j);
 if not public.ss_feasible(allowed,n) then raise exception 'Le esclusioni rendono impossibile l’estrazione.'; end if;
 for tries in 1..5000 loop
  perm:=array(select generate_series(1,n));
  for i in reverse n..2 loop j:=public.ss_rand(i); tmp:=perm[i]; perm[i]:=perm[j]; perm[j]:=tmp; end loop;
  valid:=true; for i in 1..n loop if not allowed[(i-1)*n+perm[i]] then valid:=false; exit; end if; end loop;
  if valid then exit; end if;
 end loop;
 if not valid then raise exception 'Troppi vincoli per una estrazione casuale rapida. Riduci le esclusioni e riprova.'; end if;
 for i in 1..n loop insert into public.ss_assignments values(g.id,ids[i],ids[perm[i]]); end loop;
 update public.ss_groups set drawn_at=now() where id=g.id;
end $$;
create function public.ss_reveal(p_code text) returns jsonb language plpgsql security definer set search_path='' as $$
declare g public.ss_groups:=public.ss_lock(p_code); m public.ss_members:=public.ss_me(g.id); r public.ss_members; begin
 if g.drawn_at is null then raise exception 'Estrazione non ancora effettuata.'; end if;
 select r0.* into r from public.ss_assignments a join public.ss_members r0 on r0.id=a.recipient where a.group_id=g.id and a.giver=m.id;
 if not found then raise exception 'Assegnazione non disponibile.'; end if;
 update public.ss_members set opened_at=coalesce(opened_at,now()) where id=m.id;
 return jsonb_build_object('name',r.name,'avatar',r.avatar,'wishes',r.wishes,'avoid',r.avoid,'first',m.opened_at is null); end $$;
create function public.ss_recovery_key(p_code text) returns text language plpgsql security definer set search_path='' as $$
declare g public.ss_groups:=public.ss_lock(p_code); m public.ss_members:=public.ss_me(g.id); k text:=encode(extensions.gen_random_bytes(24),'hex'); begin
 update public.ss_members set recovery_hash=extensions.digest(k,'sha256') where id=m.id; return k; end $$;
create function public.ss_host_recovery_key(p_code text,p_member uuid) returns text language plpgsql security definer set search_path='' as $$
declare g public.ss_groups:=public.ss_lock(p_code); m public.ss_members:=public.ss_me(g.id); target public.ss_members; k text:=encode(extensions.gen_random_bytes(24),'hex'); begin
 if not m.is_host then raise exception 'Solo l’organizzatore può generare i codici degli amici.'; end if;
 select * into target from public.ss_members where group_id=g.id and id=p_member;
 if not found then raise exception 'Partecipante non trovato.'; end if;
 update public.ss_members set recovery_hash=extensions.digest(k,'sha256') where id=target.id; return k; end $$;
create function public.ss_recover(p_code text,p_key text) returns void language plpgsql security definer set search_path='' as $$
declare u uuid:=public.ss_uid(); g public.ss_groups:=public.ss_lock(p_code); target uuid; begin
 if p_key is null or p_key !~ '^[a-f0-9]{48}$' then raise exception 'Codice personale non valido.'; end if;
 select id into target from public.ss_members where group_id=g.id and recovery_hash=extensions.digest(p_key,'sha256');
 if not found then raise exception 'Codice personale non valido.'; end if;
 if exists(select 1 from public.ss_members where group_id=g.id and user_id=u and id<>target) then raise exception 'Questo browser è già associato a un altro partecipante del gruppo.'; end if;
 update public.ss_members set user_id=u,recovery_hash=null where id=target; end $$;
-- Explicit deny for internal helpers and explicit grants for only public RPCs.
do $$ declare f record; begin
 for f in select p.oid::regprocedure as signature,p.proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname like 'ss\_%' escape '\' loop
  execute format('revoke all on function %s from public, anon, authenticated',f.signature);
  if f.proname=any(array['ss_create','ss_join','ss_list','ss_view','ss_profile','ss_settings','ss_remove','ss_exclude','ss_draw','ss_reveal','ss_recovery_key','ss_host_recovery_key','ss_recover']) then execute format('grant execute on function %s to authenticated',f.signature); end if;
 end loop;
end $$;
commit;
