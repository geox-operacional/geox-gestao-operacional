begin;
alter table public.obras add column if not exists arquivada boolean not null default false;
create or replace function public.rev146_encerrar(p_obra uuid,p_galpao uuid) returns void language plpgsql security definer set search_path='' as $$
declare a record; s record; o record; g record;
begin
 if auth.uid() is null or geox_private.current_role() is distinct from 'admin' then raise exception 'Somente administrador'; end if;
 -- Serializa operações concorrentes durante o encerramento.
 lock table public.obras, public.almoxarifados, public.remessas, public.itens_remessa, public.estoque_almoxarifado, public.equipamentos, public.acessos_almoxarifado in share row exclusive mode;
 select * into o from public.obras where id=p_obra and not arquivada;
 if not found then raise exception 'Obra inexistente ou encerrada'; end if;
 select * into g from public.almoxarifados where id=p_galpao and ativo;
 if not found or g.obra_id is not distinct from p_obra or lower(trim(g.nome)) not in ('galpão','galpao','galpão geral','galpao geral') then raise exception 'Destino deve ser o Galpão Geral ativo'; end if;
 if lower(trim(o.nome)) in ('galpão','galpao','galpão geral','galpao geral') then raise exception 'Não é permitido encerrar o galpão'; end if;
 if exists(select 1 from public.remessas r where r.status in ('pendente','em_transito') and (r.obra_id=p_obra or lower(trim(r.origem))=lower(trim(o.nome)) or lower(trim(r.destino))=lower(trim(o.nome)) or r.almox_origem in (select id from public.almoxarifados where obra_id=p_obra) or r.almox_destino in (select id from public.almoxarifados where obra_id=p_obra))) then raise exception 'Existem remessas pendentes'; end if;
 if exists(select 1 from public.estoque_almoxarifado e join public.almoxarifados w on w.id=e.almoxarifado_id where w.obra_id=p_obra and (e.saldo<0 or (e.saldo>0 and not w.ativo))) then raise exception 'Regularize saldos negativos ou almoxarifados inativos antes de encerrar'; end if;
 for a in select id from public.almoxarifados where obra_id=p_obra loop
  for s in select material_id,saldo from public.estoque_almoxarifado where almoxarifado_id=a.id and saldo>0 loop
   perform public.gx06_movimentar('transferencia',s.material_id,s.saldo,a.id,p_galpao,null,'Devolução por encerramento: '||o.nome);
  end loop;
  delete from public.acessos_almoxarifado where almoxarifado_id=a.id;
  update public.almoxarifados set ativo=false where id=a.id;
 end loop;
 update public.equipamentos set obra_id=g.obra_id,localizacao=g.nome where obra_id=p_obra;
 update public.obras set arquivada=true,status='concluida' where id=p_obra;
end; $$;
revoke all on function public.rev146_encerrar(uuid,uuid) from public,anon;
grant execute on function public.rev146_encerrar(uuid,uuid) to authenticated;
-- Impede exclusão física pelo cliente.
revoke delete on public.obras from authenticated,anon;
commit;
