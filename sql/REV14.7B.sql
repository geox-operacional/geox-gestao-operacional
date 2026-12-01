begin;
create or replace function public.rev147b_acesso(p_usuario uuid,p_almoxarifado uuid,p_modo text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not exists(select 1 from public.profiles where id=auth.uid() and active and role='admin') then raise exception 'Apenas administrador'; end if;
 if p_modo='remove' then delete from public.acessos_almoxarifado where user_id=p_usuario and almoxarifado_id=p_almoxarifado;
 elsif p_modo in ('true','false') then perform public.gx06_definir_acesso(p_usuario,p_almoxarifado,p_modo='true');
 else raise exception 'Modo invalido'; end if;
end $$;
revoke all on function public.rev147b_acesso(uuid,uuid,text) from public,anon;
grant execute on function public.rev147b_acesso(uuid,uuid,text) to authenticated;
-- Restrictive policies supplement existing grants; no inventory changes.
drop policy if exists rev147b_escopo on public.almoxarifados;
create policy rev147b_escopo on public.almoxarifados as restrictive for select to authenticated using (geox_private.gx06_tem_acesso(id,false));
drop policy if exists rev147b_escopo on public.estoque_almoxarifado;
create policy rev147b_escopo on public.estoque_almoxarifado as restrictive for select to authenticated using (geox_private.gx06_tem_acesso(almoxarifado_id,false));
drop policy if exists rev147b_escopo on public.fechamentos_semanais;
create policy rev147b_escopo on public.fechamentos_semanais as restrictive for select to authenticated using (geox_private.gx06_tem_acesso(almoxarifado_id,false));
drop policy if exists rev147b_escopo on public.obras;
create policy rev147b_escopo on public.obras as restrictive for select to authenticated using (not geox_private.rev08_restrito() or exists(select 1 from public.almoxarifados a where a.obra_id=obras.id and geox_private.gx06_tem_acesso(a.id,false)));
commit;
