begin;
alter table public.materiais add column if not exists tipo_controle text;
alter table public.materiais drop constraint if exists rev144_tipo_controle;
alter table public.materiais add constraint rev144_tipo_controle check(tipo_controle in ('consumivel','reutilizavel'));
-- Preserve existing records; replace only checks involving the movement type.
do $$ declare c record; begin
 for c in select conname from pg_constraint where conrelid='public.movimentacoes_almoxarifado'::regclass and contype='c' and pg_get_constraintdef(oid) ~ '\mtipo\M' loop
 execute format('alter table public.movimentacoes_almoxarifado drop constraint %I',c.conname);
 end loop;
end $$;
alter table public.movimentacoes_almoxarifado add constraint rev144_mov_tipo check(tipo in ('entrada','saida','transferencia','utilizacao'));
alter table public.movimentacoes_almoxarifado add constraint rev144_mov_rota check((tipo='entrada' and destino_id is not null and origem_id is null) or (tipo in ('saida','utilizacao') and origem_id is not null and destino_id is null) or (tipo='transferencia' and origem_id is not null and destino_id is not null and origem_id<>destino_id));
create or replace function public.rev144_classificar(p_material uuid,p_tipo text) returns void language plpgsql security definer set search_path='' as $$ begin
 if not exists(select 1 from public.profiles where id=auth.uid() and active and role='admin') then raise exception 'Somente administrador'; end if;
 if p_tipo is null or p_tipo not in ('consumivel','reutilizavel') then raise exception 'Tipo invalido'; end if;
 update public.materiais set tipo_controle=p_tipo where id=p_material;
 if not found then raise exception 'Material inexistente'; end if;
end $$;
revoke all on function public.rev144_classificar(uuid,text) from public,anon;
grant execute on function public.rev144_classificar(uuid,text) to authenticated;
CREATE OR REPLACE FUNCTION public.gx06_movimentar(p_tipo text, p_material uuid, p_quantidade numeric, p_origem uuid DEFAULT NULL::uuid, p_destino uuid DEFAULT NULL::uuid, p_custo_unitario numeric DEFAULT NULL::numeric, p_observacoes text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_id uuid; v_custo numeric; v_saldo numeric; v_med numeric; v_user uuid := auth.uid();
begin
 if geox_private.rev142_manutencao() then raise exception 'Perfil de manutenção sem acesso a esta operação'; end if;
 if v_user is null or not exists(select 1 from public.profiles where id=v_user and active=true) then raise exception 'Usuario nao autorizado'; end if;
 if p_tipo not in ('entrada','saida','transferencia','utilizacao') or p_tipo is null or p_quantidade is null or p_quantidade<=0 or p_quantidade>100000000 then raise exception 'Tipo ou quantidade invalida'; end if;
 if not exists(select 1 from public.materiais where id=p_material) then raise exception 'Material inexistente'; end if;
 if (p_tipo='entrada' and (p_destino is null or p_origem is not null)) or (p_tipo in ('saida','utilizacao') and (p_origem is null or p_destino is not null)) or
 (p_tipo='transferencia' and (p_origem is null or p_destino is null or p_origem=p_destino)) then raise exception 'Origem/destino invalido'; end if;
 if p_tipo in ('saida','utilizacao') and exists(select 1 from public.fechamentos_semanais
  where almoxarifado_id=p_origem and status='aprovado' and semana_inicio=(date_trunc('week',now() at time zone 'America/Bahia'))::date)
 then raise exception 'Esta semana ja foi aprovada; consumo bloqueado'; end if;
 if p_origem is not null and (not geox_private.gx06_tem_acesso(p_origem,true) or not exists(select 1 from public.almoxarifados where id=p_origem and ativo)) then raise exception 'Sem acesso a origem'; end if;
 if p_destino is not null and (not geox_private.gx06_tem_acesso(p_destino,true) or not exists(select 1 from public.almoxarifados where id=p_destino and ativo)) then raise exception 'Sem acesso ao destino'; end if;
 if p_custo_unitario is not null and (p_custo_unitario<0 or p_custo_unitario>100000000) then raise exception 'Custo invalido'; end if;
 if p_custo_unitario is not null and not exists(select 1 from public.profiles where id=v_user and role='admin' and active) then raise exception 'Apenas administrador informa custo de entrada'; end if;
 if p_tipo in ('saida','utilizacao') then
   perform 1 from public.materiais where id=p_material for share;
   if not exists(select 1 from public.materiais where id=p_material and tipo_controle=case when p_tipo='saida' then 'consumivel' else 'reutilizavel' end) then raise exception 'Classifique o material corretamente antes de registrar consumo ou utilizacao'; end if;
 end if;
 if p_tipo='utilizacao' then
   perform 1 from public.estoque_almoxarifado where almoxarifado_id=p_origem and material_id=p_material and saldo>=p_quantidade for update;
   if not found then raise exception 'Quantidade superior ao saldo da obra'; end if;
   insert into public.movimentacoes_almoxarifado(material_id,origem_id,tipo,quantidade,custo_unitario,observacoes,created_by) values(p_material,p_origem,'utilizacao',p_quantidade,0,left(coalesce(p_observacoes,''),500),v_user) returning id into v_id;
   return v_id;
 end if;
 -- Criar linhas vazias; bloquear sempre por UUID, prevenindo saldo negativo e conflitos simultaneos.
 if p_origem is not null then insert into public.estoque_almoxarifado(almoxarifado_id,material_id) values(p_origem,p_material) on conflict do nothing; end if;
 if p_destino is not null then insert into public.estoque_almoxarifado(almoxarifado_id,material_id) values(p_destino,p_material) on conflict do nothing; end if;
 perform 1 from public.estoque_almoxarifado where material_id=p_material and almoxarifado_id in (p_origem,p_destino) order by almoxarifado_id for update;
 if p_origem is not null then
   select saldo,custo_medio into v_saldo,v_med from public.estoque_almoxarifado where material_id=p_material and almoxarifado_id=p_origem;
   if v_saldo<p_quantidade then raise exception 'Estoque insuficiente na origem'; end if;
   v_custo:=v_med;
   update public.estoque_almoxarifado set saldo=saldo-p_quantidade where almoxarifado_id=p_origem and material_id=p_material;
 else
   select coalesce(p_custo_unitario,m.custo_unitario,0) into v_custo from public.materiais m where m.id=p_material;
 end if;
 if p_destino is not null then
   update public.estoque_almoxarifado set
    custo_medio=case when saldo+p_quantidade=0 then 0 else (saldo*custo_medio+p_quantidade*v_custo)/(saldo+p_quantidade) end,
    saldo=saldo+p_quantidade
   where almoxarifado_id=p_destino and material_id=p_material;
 end if;
 insert into public.movimentacoes_almoxarifado(material_id,origem_id,destino_id,tipo,quantidade,custo_unitario,observacoes,created_by)
 values(p_material,p_origem,p_destino,p_tipo,p_quantidade,v_custo,left(coalesce(p_observacoes,''),500),v_user) returning id into v_id;
 return v_id;
end $function$;
commit;
