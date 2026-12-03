-- =====================================================================
-- SYLLALA KABILA : phase 2 (notifications)
-- À coller entièrement dans Supabase > SQL Editor > New query > Run
-- Réexécutable sans erreur. Aucun marqueur « $$ » dans ce script.
-- =====================================================================

-- Appareils abonnés aux notifications (un par famille et par navigateur)
create table if not exists push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  group_id uuid not null references groups(id) on delete cascade,
  endpoint text not null,
  p256dh text not null,
  auth text not null,
  created_at timestamptz not null default now(),
  unique (endpoint, group_id)
);

alter table push_subscriptions enable row level security;

drop policy if exists "push_own_select" on push_subscriptions;
drop policy if exists "push_own_insert" on push_subscriptions;
drop policy if exists "push_own_update" on push_subscriptions;
drop policy if exists "push_own_delete" on push_subscriptions;
create policy "push_own_select" on push_subscriptions for select using (user_id = auth.uid());
create policy "push_own_insert" on push_subscriptions for insert
  with check (user_id = auth.uid() and is_member(group_id));
create policy "push_own_update" on push_subscriptions for update
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy "push_own_delete" on push_subscriptions for delete using (user_id = auth.uid());

-- Mémoire des rappels envoyés, pour ne jamais envoyer deux fois la même notification
create table if not exists reminders_sent (
  group_id uuid not null references groups(id) on delete cascade,
  kind text not null,
  ref text not null,
  sent_at timestamptz not null default now(),
  primary key (group_id, kind, ref)
);

-- Aucune politique : seul le service (fonction Edge) lit et écrit cette table
alter table reminders_sent enable row level security;

-- Planification quotidienne à 7 h (heure de Bamako = UTC)
-- À exécuter SEULEMENT après avoir déployé la fonction et défini CRON_SECRET (voir le guide)
create extension if not exists pg_cron;
create extension if not exists pg_net;
