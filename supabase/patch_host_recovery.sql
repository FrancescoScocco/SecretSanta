-- Patch for existing Secret Santa projects (already ran setup.sql).
-- Run once in Supabase SQL Editor as postgres.
begin;
create or replace function public.ss_host_recovery_key(p_code text,p_member uuid) returns text language plpgsql security definer set search_path='' as $$
declare g public.ss_groups:=public.ss_lock(p_code); m public.ss_members:=public.ss_me(g.id); target public.ss_members; k text:=encode(extensions.gen_random_bytes(24),'hex'); begin
 if not m.is_host then raise exception 'Solo l’organizzatore può generare i codici degli amici.'; end if;
 select * into target from public.ss_members where group_id=g.id and id=p_member;
 if not found then raise exception 'Partecipante non trovato.'; end if;
 update public.ss_members set recovery_hash=extensions.digest(k,'sha256') where id=target.id; return k; end $$;
revoke all on function public.ss_host_recovery_key(text,uuid) from public, anon, authenticated;
grant execute on function public.ss_host_recovery_key(text,uuid) to authenticated;
commit;
