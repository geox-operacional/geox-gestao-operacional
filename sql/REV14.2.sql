begin;

alter table public.profiles add column if not exists setor_rev14 text not null default 'legado';

alter table public.profiles drop constraint if exists rev142_setor_check;

alter table public.profiles add constraint rev142_setor_check check (setor_rev14 in ('legado','manutencao') and (setor_rev14 <> 'manutencao' or (role='operador' and not somente_almox)));

create or replace function geox_private.rev142_manutencao() returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.profiles where id=auth.uid() and active and setor_rev14='manutencao' and role<>'admin') $$;

revoke all on function geox_private.rev142_manutencao() from public; grant execute on function geox_private.rev142_manutencao() to authenticated;

drop policy if exists rev142_setor on public.acessos_almoxarifado;

create policy rev142_setor on public.acessos_almoxarifado as restrictive for all to authenticated using (not geox_private.rev142_manutencao()) with check (not geox_private.rev142_manutencao());

drop policy if exists rev142_setor on public.almoxarifados;

create policy rev142_setor on public.almoxarifados as restrictive for all to authenticated using (not geox_private.rev142_manutencao()) with check (not geox_private.rev142_manutencao());

drop policy if exists rev142_setor on public.anexos;

create policy rev142_setor on public.anexos as restrictive for all to authenticated using (not geox_private.rev142_manutencao()) with check (not geox_private.rev142_manutencao());

drop policy if exists rev142_setor on public.estoque_almoxarifado;

create policy rev142_setor on public.estoque_almoxarifado as restrictive for all to authenticated using (not geox_private.rev142_manutencao()) with check (not geox_private.rev142_manutencao());

drop policy if exists rev142_setor on public.fechamentos_semanais;

create policy rev142_setor on public.fechamentos_semanais as restrictive for all to authenticated using (not geox_private.rev142_manutencao()) with check (not geox_private.rev142_manutencao());

drop policy if exists rev142_setor on public.itens_remessa;

create policy rev142_setor on public.itens_remessa as restrictive for all to authenticated using (not geox_private.rev142_manutencao()) with check (not geox_private.rev142_manutencao());

drop policy if exists rev142_setor on public.materiais;

create policy rev142_setor on public.materiais as restrictive for all to authenticated using (not geox_private.rev142_manutencao()) with check (not geox_private.rev142_manutencao());

drop policy if exists rev142_setor on public.movimentacoes_almoxarifado;

create policy rev142_setor on public.movimentacoes_almoxarifado as restrictive for all to authenticated using (not geox_private.rev142_manutencao()) with check (not geox_private.rev142_manutencao());

drop policy if exists rev142_setor on public.movimentacoes_estoque;

create policy rev142_setor on public.movimentacoes_estoque as restrictive for all to authenticated using (not geox_private.rev142_manutencao()) with check (not geox_private.rev142_manutencao());

drop policy if exists rev142_setor on public.operacoes_caminhao;

create policy rev142_setor on public.operacoes_caminhao as restrictive for all to authenticated using (not geox_private.rev142_manutencao()) with check (not geox_private.rev142_manutencao());

drop policy if exists rev142_setor on public.remessas;

create policy rev142_setor on public.remessas as restrictive for all to authenticated using (not geox_private.rev142_manutencao()) with check (not geox_private.rev142_manutencao());

drop policy if exists rev142_insert on public.obras;

create policy rev142_insert on public.obras as restrictive for insert to authenticated with check (not geox_private.rev142_manutencao());

drop policy if exists rev142_update on public.obras;

create policy rev142_update on public.obras as restrictive for update to authenticated using (not geox_private.rev142_manutencao()) with check (not geox_private.rev142_manutencao());

drop policy if exists rev142_delete on public.obras;

create policy rev142_delete on public.obras as restrictive for delete to authenticated using (not geox_private.rev142_manutencao());

CREATE OR REPLACE FUNCTION public.gx06_aprovar_relatorio(p_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if geox_private.rev142_manutencao() then raise exception 'Perfil de manutenção sem acesso a esta operação'; end if;
 if auth.uid() is null or not exists(select 1 from public.profiles where id=auth.uid() and active and role='admin') then raise exception 'Apenas administrador'; end if;
 update public.fechamentos_semanais set status='aprovado',aprovado_por=auth.uid(),aprovado_em=now() where id=p_id;
 if not found then raise exception 'Relatorio nao encontrado'; end if;
end $function$;

CREATE OR REPLACE FUNCTION public.gx06_criar_almoxarifado(p_obra uuid, p_nome text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_id uuid;
begin
 if geox_private.rev142_manutencao() then raise exception 'Perfil de manutenção sem acesso a esta operação'; end if;
 if auth.uid() is null or not exists(select 1 from public.profiles where id=auth.uid() and active and role='admin') then raise exception 'Apenas administrador'; end if;
 if p_obra is null or not exists(select 1 from public.obras where id=p_obra) then raise exception 'Obra nao cadastrada'; end if;
 insert into public.almoxarifados(nome,obra_id) values(coalesce(nullif(btrim(p_nome),''),'Almoxarifado da obra'),p_obra)
 on conflict (obra_id) where obra_id is not null do update set ativo=true returning id into v_id;
 return v_id;
end $function$;

CREATE OR REPLACE FUNCTION public.gx06_definir_acesso(p_usuario uuid, p_almoxarifado uuid, p_pode_movimentar boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if geox_private.rev142_manutencao() then raise exception 'Perfil de manutenção sem acesso a esta operação'; end if;
 if auth.uid() is null or not exists(select 1 from public.profiles where id=auth.uid() and active=true and role='admin') then raise exception 'Apenas administrador'; end if;
 if not exists(select 1 from public.profiles where id=p_usuario and active=true) then raise exception 'Usuario nao encontrado ou inativo'; end if;
 if not exists(select 1 from public.almoxarifados where id=p_almoxarifado) then raise exception 'Almoxarifado nao encontrado'; end if;
 insert into public.acessos_almoxarifado(user_id,almoxarifado_id,pode_movimentar)
 values(p_usuario,p_almoxarifado,coalesce(p_pode_movimentar,false))
 on conflict(user_id,almoxarifado_id) do update set pode_movimentar=excluded.pode_movimentar;
end $function$;

CREATE OR REPLACE FUNCTION public.gx06_enviar_relatorio(p_almoxarifado uuid, p_semana_inicio date)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_id uuid; v_itens jsonb; v_total numeric;
begin
 if geox_private.rev142_manutencao() then raise exception 'Perfil de manutenção sem acesso a esta operação'; end if;
 if auth.uid() is null or not geox_private.gx06_tem_acesso(p_almoxarifado,true) then raise exception 'Sem permissao'; end if;
 if p_semana_inicio is null or extract(isodow from p_semana_inicio)<>1 or p_semana_inicio> (now() at time zone 'America/Bahia')::date then raise exception 'Informe a segunda-feira de uma semana valida'; end if;
 if exists(select 1 from public.fechamentos_semanais where almoxarifado_id=p_almoxarifado and semana_inicio=p_semana_inicio and status='aprovado') then raise exception 'Relatorio aprovado: nao pode substituir'; end if;
 with agregados as (
 select m.material_id,mt.descricao,mt.unidade,sum(m.quantidade) qtd,sum(m.quantidade*m.custo_unitario) valor
 from public.movimentacoes_almoxarifado m join public.materiais mt on mt.id=m.material_id
 where m.tipo='saida' and m.origem_id=p_almoxarifado
 and (m.created_at at time zone 'America/Bahia')::date>=p_semana_inicio
 and (m.created_at at time zone 'America/Bahia')::date<p_semana_inicio+7
 group by m.material_id,mt.descricao,mt.unidade
 ) select coalesce(jsonb_agg(jsonb_build_object('material',descricao,'unidade',unidade,'quantidade',qtd,'custo',valor) order by descricao),'[]'::jsonb),coalesce(sum(valor),0) into v_itens,v_total from agregados;
 insert into public.fechamentos_semanais(almoxarifado_id,semana_inicio,status,itens,custo_total,enviado_por)
 values(p_almoxarifado,p_semana_inicio,'enviado',v_itens,v_total,auth.uid())
 on conflict(almoxarifado_id,semana_inicio) do update set status='enviado',itens=excluded.itens,
 custo_total=excluded.custo_total,enviado_por=excluded.enviado_por,enviado_em=now()
 returning id into v_id;
 return v_id;
end $function$;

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
 if p_tipo not in ('entrada','saida','transferencia') or p_tipo is null or p_quantidade is null or p_quantidade<=0 or p_quantidade>100000000 then raise exception 'Tipo ou quantidade invalida'; end if;
 if not exists(select 1 from public.materiais where id=p_material) then raise exception 'Material inexistente'; end if;
 if (p_tipo='entrada' and (p_destino is null or p_origem is not null)) or (p_tipo='saida' and (p_origem is null or p_destino is not null)) or
 (p_tipo='transferencia' and (p_origem is null or p_destino is null or p_origem=p_destino)) then raise exception 'Origem/destino invalido'; end if;
 if p_tipo='saida' and exists(select 1 from public.fechamentos_semanais
  where almoxarifado_id=p_origem and status='aprovado' and semana_inicio=(date_trunc('week',now() at time zone 'America/Bahia'))::date)
 then raise exception 'Esta semana ja foi aprovada; consumo bloqueado'; end if;
 if p_origem is not null and (not geox_private.gx06_tem_acesso(p_origem,true) or not exists(select 1 from public.almoxarifados where id=p_origem and ativo)) then raise exception 'Sem acesso a origem'; end if;
 if p_destino is not null and (not geox_private.gx06_tem_acesso(p_destino,true) or not exists(select 1 from public.almoxarifados where id=p_destino and ativo)) then raise exception 'Sem acesso ao destino'; end if;
 if p_custo_unitario is not null and (p_custo_unitario<0 or p_custo_unitario>100000000) then raise exception 'Custo invalido'; end if;
 if p_custo_unitario is not null and not exists(select 1 from public.profiles where id=v_user and role='admin' and active) then raise exception 'Apenas administrador informa custo de entrada'; end if;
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

CREATE OR REPLACE FUNCTION public.rev08_criar(p_origem uuid, p_destino uuid, p_motorista text, p_placa text, p_obs text, p_itens jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ declare rid uuid; x record; a public.almoxarifados%rowtype; b public.almoxarifados%rowtype; saldo numeric; reservado numeric; begin
 if geox_private.rev142_manutencao() then raise exception 'Perfil de manutenção sem acesso a esta operação'; end if;
if auth.uid() is null or not exists(select 1 from public.profiles where id=auth.uid() and active and role in ('admin','encarregado','operador') and not somente_almox) then raise exception 'Sem autorização logística'; end if;
if p_origem is null or p_destino is null or p_origem=p_destino or not geox_private.gx06_tem_acesso(p_origem,true) or not geox_private.gx06_tem_acesso(p_destino,true) then raise exception 'Origem/destino inválidos ou sem acesso'; end if;
select * into a from public.almoxarifados where id=p_origem and ativo; select * into b from public.almoxarifados where id=p_destino and ativo; if a.id is null or b.id is null then raise exception 'Almoxarifado inválido'; end if;
if jsonb_typeof(p_itens) is distinct from 'array' or coalesce(jsonb_array_length(p_itens),0)=0 then raise exception 'Selecione materiais'; end if;
if exists(select 1 from jsonb_to_recordset(p_itens) as j(material_id uuid,quantidade numeric) where material_id is null or quantidade is null or quantidade<=0 or quantidade>100000000) then raise exception 'Quantidade inválida'; end if;
for x in select material_id,sum(quantidade) qtd from jsonb_to_recordset(p_itens) as j(material_id uuid,quantidade numeric) group by material_id order by material_id loop
select e.saldo into saldo from public.estoque_almoxarifado e where e.almoxarifado_id=p_origem and e.material_id=x.material_id for update;
select coalesce(sum(i.quantidade),0) into reservado from public.itens_remessa i join public.remessas r on r.id=i.remessa_id where r.almox_origem=p_origem and r.status='em_transito' and i.material_id=x.material_id;
if saldo is null or saldo-reservado<x.qtd then raise exception 'Saldo disponível insuficiente'; end if; end loop;
insert into public.remessas(origem,destino,obra_id,motorista,placa,status,data_saida,observacoes,created_by,almox_origem,almox_destino) values(a.nome,b.nome,b.obra_id,p_motorista,p_placa,'em_transito',now(),p_obs,auth.uid(),a.id,b.id) returning id into rid;
insert into public.itens_remessa(remessa_id,material_id,descricao,quantidade,unidade) select rid,m.id,m.descricao,sum(j.quantidade),m.unidade from jsonb_to_recordset(p_itens) as j(material_id uuid,quantidade numeric) join public.materiais m on m.id=j.material_id group by m.id,m.descricao,m.unidade; return rid; end $function$;

CREATE OR REPLACE FUNCTION public.rev08_finalizar(p_id uuid, p_cancelar boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$ declare r public.remessas%rowtype; x record; begin
 if geox_private.rev142_manutencao() then raise exception 'Perfil de manutenção sem acesso a esta operação'; end if;
if auth.uid() is null or not exists(select 1 from public.profiles where id=auth.uid() and active and role in ('admin','encarregado','operador') and not somente_almox) then raise exception 'Sem autorização logística'; end if;
select * into r from public.remessas where id=p_id for update; if r.almox_origem is null or r.almox_destino is null then raise exception 'Remessa não integrada'; end if;
if not geox_private.gx06_tem_acesso(r.almox_origem,true) or not geox_private.gx06_tem_acesso(r.almox_destino,true) then raise exception 'Sem acesso'; end if;
if r.status<>'em_transito' then raise exception 'Remessa já finalizada'; end if;
-- Bloqueia estoque antes de liberar reserva, na mesma transação.
perform 1 from public.estoque_almoxarifado e where e.almoxarifado_id in (r.almox_origem,r.almox_destino) and e.material_id in (select material_id from public.itens_remessa where remessa_id=p_id) order by e.material_id,e.almoxarifado_id for update;
update public.remessas set status=case when p_cancelar then 'cancelada' else 'recebida' end,data_recebimento=case when p_cancelar then null else now() end where id=p_id;
if not p_cancelar then for x in select material_id,quantidade from public.itens_remessa where remessa_id=p_id order by material_id loop perform public.gx06_movimentar('transferencia',x.material_id,x.quantidade,r.almox_origem,r.almox_destino,null,'Remessa '||r.numero::text); end loop; end if; end $function$;

CREATE OR REPLACE FUNCTION public.rev10_material(p_dados jsonb, p_id uuid, p_alm uuid, p_qtd numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare mid uuid; r text; c numeric; begin
 if geox_private.rev142_manutencao() then raise exception 'Perfil de manutenção sem acesso a esta operação'; end if;
select role into r from public.profiles where id=auth.uid() and active;
if r is null or r not in ('admin','encarregado','operador') then raise exception 'Sem autorização'; end if;
if p_qtd is null or p_qtd<0 or p_qtd>100000000 or (p_qtd>0 and p_alm is null) then raise exception 'Quantidade ou obra inválida'; end if;
if p_alm is not null and not geox_private.gx06_tem_acesso(p_alm,true) then raise exception 'Sem acesso à obra'; end if;
if p_id is null then
insert into public.materiais(codigo,descricao,unidade,categoria,custo_unitario,estoque_minimo,saldo,fornecedor,localizacao) values(p_dados->>'codigo',p_dados->>'descricao',p_dados->>'unidade',p_dados->>'categoria',case when r='admin' then coalesce((p_dados->>'custo_unitario')::numeric,0) else 0 end,coalesce((p_dados->>'estoque_minimo')::numeric,0),0,p_dados->>'fornecedor',p_dados->>'localizacao') returning id into mid;
else mid:=p_id; if r='admin' and p_dados is not null then update public.materiais set descricao=p_dados->>'descricao',categoria=p_dados->>'categoria',fornecedor=p_dados->>'fornecedor',localizacao=p_dados->>'localizacao' where id=mid; end if; end if;
if p_qtd>0 then perform public.gx06_movimentar('entrada',mid,p_qtd,null,p_alm,null,'Cadastro/alocação REV10'); end if; return mid; end $function$;

CREATE OR REPLACE FUNCTION public.rev10_remessa(p_id uuid, p_acao text, p_motorista text DEFAULT NULL::text, p_placa text DEFAULT NULL::text, p_obs text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.remessas%rowtype; perfil text; x record; begin
 if geox_private.rev142_manutencao() then raise exception 'Perfil de manutenção sem acesso a esta operação'; end if;
select role into perfil from public.profiles where id=auth.uid() and active and not somente_almox;
if perfil is null or perfil not in ('admin','encarregado','operador') then raise exception 'Sem autorização'; end if;
select * into r from public.remessas where id=p_id for update;
if not found or r.arquivada or r.almox_origem is null then raise exception 'Remessa inválida'; end if;
if not geox_private.gx06_tem_acesso(r.almox_origem,true) or not geox_private.gx06_tem_acesso(r.almox_destino,true) then raise exception 'Sem acesso'; end if;
if p_acao='editar' then update public.remessas set motorista=p_motorista,placa=p_placa,observacoes=p_obs where id=p_id;
elsif p_acao='excluir' and perfil='admin' then
if r.status='recebida' then raise exception 'Remessa recebida: estorne antes de excluir'; end if;
if r.status='em_transito' then perform public.rev08_finalizar(p_id,true); end if;
update public.remessas set arquivada=true where id=p_id;
elsif p_acao='estornar' and perfil='admin' and r.status='recebida' then
for x in select material_id,sum(quantidade) quantidade from public.itens_remessa where remessa_id=p_id group by material_id order by material_id loop perform public.gx06_movimentar('transferencia',x.material_id,x.quantidade,r.almox_destino,r.almox_origem,null,'Estorno remessa '||r.numero::text); end loop;
update public.remessas set status='cancelada',observacoes=concat_ws(' | ',observacoes,'Estornada REV10') where id=p_id;
else raise exception 'Ação não permitida'; end if; end $function$;

CREATE OR REPLACE FUNCTION public.rev11_editar(p_id uuid, p_origem uuid, p_destino uuid, p_motorista text, p_placa text, p_obs text, p_itens jsonb, p_status text, p_saida timestamp with time zone, p_recebimento timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.remessas%rowtype; n uuid; perfil text; x record; begin
 if geox_private.rev142_manutencao() then raise exception 'Perfil de manutenção sem acesso a esta operação'; end if;
select role into perfil from public.profiles where id=auth.uid() and active and not somente_almox;
if perfil is null or perfil not in ('admin','encarregado','operador') then raise exception 'Sem autorização'; end if;
select * into r from public.remessas where id=p_id for update;
if not found or r.arquivada or r.almox_origem is null then raise exception 'Remessa inválida'; end if;
if r.status='recebida' and perfil<>'admin' then raise exception 'Somente administrador altera remessa concluída'; end if;
if p_status is null or p_status not in ('em_transito','recebida','cancelada','pendente') or p_saida is null or (p_status='recebida' and p_recebimento is not null and p_recebimento<p_saida) then raise exception 'Status ou data inválida'; end if;
if not geox_private.gx06_tem_acesso(r.almox_origem,true) or not geox_private.gx06_tem_acesso(r.almox_destino,true) then raise exception 'Sem acesso'; end if;
if r.status='recebida' then perform public.rev10_remessa(p_id,'estornar'); elsif r.status='em_transito' then perform public.rev08_finalizar(p_id,true); end if;
n:=public.rev08_criar(p_origem,p_destino,p_motorista,p_placa,p_obs,p_itens);
-- Remove temporary reservation before moving its items to original ID.
update public.remessas set status='cancelada' where id=n;
delete from public.itens_remessa where remessa_id=p_id;
update public.itens_remessa set remessa_id=p_id where remessa_id=n;
update public.remessas set almox_origem=p_origem,almox_destino=p_destino,origem=(select nome from public.almoxarifados where id=p_origem),destino=(select nome from public.almoxarifados where id=p_destino),obra_id=(select obra_id from public.almoxarifados where id=p_destino),motorista=p_motorista,placa=p_placa,observacoes=p_obs,data_saida=p_saida,data_recebimento=null,status='em_transito' where id=p_id;
delete from public.remessas where id=n;
if p_status='recebida' then perform public.rev08_finalizar(p_id,false); update public.remessas set data_recebimento=coalesce(p_recebimento,now()) where id=p_id; elsif p_status<>'em_transito' then perform public.rev08_finalizar(p_id,true); update public.remessas set status=p_status where id=p_id; end if;
end $function$;

commit;