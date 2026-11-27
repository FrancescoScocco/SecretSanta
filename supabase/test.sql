-- Optional integration test: run AFTER setup.sql in SQL Editor. All data rolls back.
begin;
do $$ declare c text; g uuid; u1 uuid:=gen_random_uuid(); u2 uuid:=gen_random_uuid(); u3 uuid:=gen_random_uuid(); u4 uuid:=gen_random_uuid(); r jsonb; k text; bad boolean; begin
 perform set_config('request.jwt.claim.sub',u1::text,true);
 c:=public.ss_create('TEST',20,current_date,'','','','Anna','🎅')->>'code';
 select id into g from public.ss_groups where code=c;
 perform set_config('request.jwt.claim.sub',u2::text,true); perform public.ss_join(c,'Bruno','🎄','','');
 perform set_config('request.jwt.claim.sub',u3::text,true); perform public.ss_join(c,'Carla','⭐','','');
 bad:=false; begin perform public.ss_draw(c); exception when others then bad:=true; end; if not bad then raise exception 'Non-host can draw'; end if;
 perform set_config('request.jwt.claim.sub',u1::text,true); perform public.ss_draw(c);
 if (select count(*) from public.ss_assignments where group_id=g)<>3 then raise exception 'Wrong assignment count'; end if;
 if exists(select 1 from public.ss_assignments where group_id=g and giver=recipient) then raise exception 'Self assignment'; end if;
 bad:=false; begin perform public.ss_draw(c); exception when others then bad:=true; end; if not bad then raise exception 'Second draw succeeded'; end if;
 r:=public.ss_reveal(c); if r->>'name'='Anna' or not (r->>'first')::boolean then raise exception 'Bad reveal'; end if;
 r:=public.ss_reveal(c); if (r->>'first')::boolean then raise exception 'Repeat first flag'; end if;
 k:=public.ss_recovery_key(c);
 perform set_config('request.jwt.claim.sub',u4::text,true);
 if (public.ss_view(c)->>'joined')::boolean then raise exception 'Outsider joined'; end if;
 bad:=false; begin perform public.ss_reveal(c); exception when others then bad:=true; end; if not bad then raise exception 'Outsider reveal succeeded'; end if;
 bad:=false; begin perform public.ss_join(c,'Dan','🎄','',''); exception when others then bad:=true; end; if not bad then raise exception 'Late join succeeded'; end if;
 perform public.ss_recover(c,k); if not (public.ss_view(c)->'me'->>'host')::boolean then raise exception 'Recovery failed'; end if;
 perform set_config('request.jwt.claim.sub',u1::text,true); if (public.ss_view(c)->>'joined')::boolean then raise exception 'Old identity still has access'; end if;
 if has_table_privilege('authenticated','public.ss_assignments','select') then raise exception 'Assignment table exposed'; end if;
 if has_function_privilege('authenticated','public.ss_me(uuid)','execute') then raise exception 'Internal helper exposed'; end if;
 if has_function_privilege('anon','public.ss_reveal(text)','execute') then raise exception 'Unauthenticated reveal exposed'; end if;
 raise notice 'Secret Santa integration tests passed';
end $$;
rollback;
