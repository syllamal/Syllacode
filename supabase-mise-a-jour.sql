-- =====================================================================
-- SYLLALA KABILA : mise à jour (paiements déclarés, validation, numéro marchand)
-- À exécuter UNE SEULE FOIS dans : Supabase > SQL Editor > New query > Run
-- (ne pas réexécuter supabase.sql)
-- =====================================================================

-- Numéro marchand Orange Money de la famille
alter table groups add column if not exists merchant_number text not null default '';
alter table groups add column if not exists merchant_name text not null default '';

-- Référence de transaction et statut des paiements
alter table payments add column if not exists reference text not null default '';
alter table payments add column if not exists status text not null default 'validated';
alter table payments drop constraint if exists payments_status_check;
alter table payments add constraint payments_status_check check (status in ('pending', 'validated'));

-- Une même transaction ne peut être enregistrée qu'une fois par famille
create unique index if not exists payments_reference_unique
  on payments (group_id, reference) where reference <> '';

-- Règle : seul le créateur valide ; un paiement déclaré par un membre reste « pending »
create or replace function payments_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare is_owner boolean;
begin
  select (g.owner = auth.uid()) into is_owner from groups g where g.id = new.group_id;
  if tg_op = 'INSERT' then
    if not coalesce(is_owner, false) then
      new.status := 'pending';
    end if;
  elsif tg_op = 'UPDATE' then
    if new.status is distinct from old.status and not coalesce(is_owner, false) then
      raise exception 'Seul le trésorier peut valider un paiement';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists payments_guard_trg on payments;
create trigger payments_guard_trg
  before insert or update on payments
  for each row execute function payments_guard();

-- Droits : tous les membres voient et déclarent ; seul le créateur modifie ou supprime
drop policy if exists "payments_all" on payments;
create policy "payments_select" on payments for select using (is_member(group_id));
create policy "payments_insert" on payments for insert with check (is_member(group_id));
create policy "payments_owner_update" on payments for update
  using (exists (select 1 from groups g where g.id = group_id and g.owner = auth.uid()));
create policy "payments_owner_delete" on payments for delete
  using (exists (select 1 from groups g where g.id = group_id and g.owner = auth.uid()));
