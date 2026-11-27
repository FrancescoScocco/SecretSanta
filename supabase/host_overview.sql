-- Secret Santa: riepilogo riservato all'organizzatore del singolo gruppo.
-- Eseguire nel SQL Editor dopo setup.sql e admin_access.sql.
-- Non modifica gruppi, partecipanti, estrazioni o codice amministratore.
begin;
create or replace function public.ss_host_overview(p_code text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare
 g public.ss_groups;
 m public.ss_members;
 profiles jsonb;
 pairs jsonb;
begin
 perform public.ss_uid();
 select * into g from public.ss_groups where code=p_code;
 if not found then raise exception 'Gruppo non trovato.'; end if;
 m:=public.ss_me(g.id);
 if not m.is_host then
  raise exception 'Solo l’organizzatore del gruppo può visualizzare il riepilogo.' using errcode='42501';
 end if;
 select coalesce(jsonb_agg(jsonb_build_object(
   'name',p.name,'avatar',p.avatar,'wishes',p.wishes,'avoid',p.avoid
 ) order by lower(p.name),p.id),'[]'::jsonb)
 into profiles from public.ss_members p where p.group_id=g.id;
 pairs:='[]'::jsonb;
 if g.drawn_at is not null then
  select coalesce(jsonb_agg(jsonb_build_object(
    'giver',a0.name,'recipient',b0.name
  ) order by lower(a0.name),a0.id),'[]'::jsonb)
  into pairs from public.ss_assignments a
  join public.ss_members a0 on a0.id=a.giver and a0.group_id=a.group_id
  join public.ss_members b0 on b0.id=a.recipient and b0.group_id=a.group_id
  where a.group_id=g.id;
 end if;
 return jsonb_build_object('drawn',g.drawn_at is not null,'profiles',profiles,'pairs',pairs);
end $$;
revoke all on function public.ss_host_overview(text) from public, anon, authenticated;
grant execute on function public.ss_host_overview(text) to authenticated;
commit;
notify pgrst, 'reload schema';
