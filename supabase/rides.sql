-- KA DRIVE : tarifs, courses, offres des chauffeurs, temps réel.

-- Administrateurs (ajoutés à la main par KA DRIVE).
create table if not exists public.admins (user_id uuid primary key references auth.users(id) on delete cascade);
alter table public.admins enable row level security;
create policy "admins : voir soi-même" on public.admins for select to authenticated using (user_id = (select auth.uid()));

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.admins where user_id = auth.uid());
$$;

create or replace function public.is_driver() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'driver');
$$;

-- Tarifs par zone.
create table if not exists public.tariffs (
  zone text primary key,
  name text not null,
  base numeric not null check (base >= 0),
  per_km numeric not null check (per_km >= 0)
);
insert into public.tariffs (zone, name, base, per_km) values
  ('casablanca', 'Casablanca', 7.5, 7),
  ('rabat', 'Rabat', 5, 5),
  ('maroc', 'Maroc', 6, 6)
on conflict (zone) do nothing;

create table if not exists public.app_settings (
  id int primary key default 1 check (id = 1),
  discount numeric not null default 5,
  abs_min numeric not null default 10,
  night_surcharge numeric not null default 0.5,
  commission numeric not null default 0.10
);
insert into public.app_settings (id) values (1) on conflict (id) do nothing;

alter table public.tariffs enable row level security;
alter table public.app_settings enable row level security;
create policy "tarifs : lecture" on public.tariffs for select to authenticated using (true);
create policy "tarifs : admin" on public.tariffs for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));
create policy "réglages : lecture" on public.app_settings for select to authenticated using (true);
create policy "réglages : admin" on public.app_settings for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()));

-- Prix minimum (même formule que l'application).
create or replace function public.ka_min_price(p_zone text, p_km numeric, p_at timestamptz default now()) returns int
language plpgsql stable security definer set search_path = public as $$
declare t public.tariffs; s public.app_settings; taxi numeric; h int;
begin
  select * into t from public.tariffs where zone = p_zone;
  if not found then select * into t from public.tariffs where zone = 'maroc'; end if;
  select * into s from public.app_settings where id = 1;
  taxi := t.base + p_km * t.per_km;
  h := extract(hour from p_at at time zone 'Africa/Casablanca');
  if h >= 20 or h < 6 then taxi := taxi * (1 + s.night_surcharge); end if;
  return round(greatest(s.abs_min, round(taxi) - s.discount));
end $$;

-- Courses.
create table if not exists public.rides (
  id uuid primary key default gen_random_uuid(),
  passenger_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  passenger_name text,
  status text not null default 'searching'
    check (status in ('searching', 'accepted', 'in_progress', 'completed', 'cancelled')),
  zone text not null default 'maroc',
  city text,
  from_lat double precision not null, from_lng double precision not null, from_label text,
  to_lat double precision not null, to_lng double precision not null, to_label text,
  km numeric not null check (km > 0 and km < 1500),
  minutes int,
  min_price int,
  offer int not null,
  driver_id uuid references public.profiles(id),
  final_price int,
  commission numeric,
  created_at timestamptz not null default now(),
  accepted_at timestamptz, started_at timestamptz, completed_at timestamptz
);
create index if not exists rides_status_idx on public.rides (status, created_at desc);
create index if not exists rides_driver_idx on public.rides (driver_id);
create index if not exists rides_passenger_idx on public.rides (passenger_id);

create or replace function public.rides_before_insert() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.passenger_id := auth.uid();
  select full_name into new.passenger_name from public.profiles where id = auth.uid();
  if new.passenger_name is null then raise exception 'profil manquant'; end if;
  if not exists (select 1 from public.tariffs where zone = new.zone) then new.zone := 'maroc'; end if;
  new.status := 'searching';
  new.driver_id := null; new.final_price := null; new.commission := null;
  new.accepted_at := null; new.started_at := null; new.completed_at := null;
  new.created_at := now();
  new.min_price := public.ka_min_price(new.zone, new.km, now());
  if new.offer < new.min_price - 1 then
    raise exception 'offre inférieure au prix minimum (% MAD)', new.min_price;
  end if;
  -- Une seule course en recherche à la fois par passager.
  update public.rides set status = 'cancelled'
   where passenger_id = new.passenger_id and status = 'searching';
  return new;
end $$;
drop trigger if exists rides_before_insert on public.rides;
create trigger rides_before_insert before insert on public.rides
  for each row execute function public.rides_before_insert();

alter table public.rides enable row level security;
create policy "courses : création par le passager" on public.rides
  for insert to authenticated with check (passenger_id = (select auth.uid()));
create policy "courses : lecture" on public.rides
  for select to authenticated using (
    passenger_id = (select auth.uid())
    or driver_id = (select auth.uid())
    or (status = 'searching' and (select public.is_driver()))
  );
revoke update, delete on public.rides from anon, authenticated;

-- Offres des chauffeurs.
create table if not exists public.ride_offers (
  id uuid primary key default gen_random_uuid(),
  ride_id uuid not null references public.rides(id) on delete cascade,
  driver_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  driver_name text, car_model text, plate text,
  price int not null,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'rejected')),
  created_at timestamptz not null default now(),
  unique (ride_id, driver_id)
);
create index if not exists ride_offers_ride_idx on public.ride_offers (ride_id);
create index if not exists ride_offers_driver_idx on public.ride_offers (driver_id);

create or replace function public.offers_before_write() returns trigger
language plpgsql security definer set search_path = public as $$
declare r public.rides;
begin
  -- Les changements de statut passent par accept_offer (fonction sécurisée).
  if tg_op = 'UPDATE' and new.price = old.price then return new; end if;
  select * into r from public.rides where id = new.ride_id;
  if r.status is distinct from 'searching' then raise exception 'course plus disponible'; end if;
  if new.price < r.offer then raise exception 'le prix doit être au moins %', r.offer; end if;
  if tg_op = 'INSERT' then
    new.driver_id := auth.uid();
    new.status := 'pending';
    select full_name, car_model, plate into new.driver_name, new.car_model, new.plate
      from public.profiles where id = auth.uid() and role = 'driver';
    if new.driver_name is null then raise exception 'réservé aux chauffeurs'; end if;
  end if;
  return new;
end $$;
drop trigger if exists offers_before_write on public.ride_offers;
create trigger offers_before_write before insert or update on public.ride_offers
  for each row execute function public.offers_before_write();

alter table public.ride_offers enable row level security;
create policy "offres : création par un chauffeur" on public.ride_offers
  for insert to authenticated with check (driver_id = (select auth.uid()) and (select public.is_driver()));
create policy "offres : modifier son prix" on public.ride_offers
  for update to authenticated using (driver_id = (select auth.uid()) and status = 'pending')
  with check (driver_id = (select auth.uid()));
create policy "offres : lecture" on public.ride_offers
  for select to authenticated using (
    driver_id = (select auth.uid())
    or exists (select 1 from public.rides r where r.id = ride_id and r.passenger_id = (select auth.uid()))
  );
revoke update, delete on public.ride_offers from anon, authenticated;
grant update (price) on public.ride_offers to authenticated;

-- Le passager accepte une offre.
create or replace function public.accept_offer(p_offer uuid) returns void
language plpgsql security definer set search_path = public as $$
declare o public.ride_offers; r public.rides;
begin
  select * into o from public.ride_offers where id = p_offer for update;
  if not found then raise exception 'offre introuvable'; end if;
  select * into r from public.rides where id = o.ride_id for update;
  if r.passenger_id <> auth.uid() then raise exception 'non autorisé'; end if;
  if r.status <> 'searching' then raise exception 'course déjà attribuée'; end if;
  update public.rides set status = 'accepted', driver_id = o.driver_id, final_price = o.price, accepted_at = now()
   where id = r.id;
  update public.ride_offers set status = case when id = o.id then 'accepted' else 'rejected' end
   where ride_id = r.id;
end $$;

-- Le passager annule.
create or replace function public.cancel_ride(p_ride uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.rides set status = 'cancelled'
   where id = p_ride and passenger_id = auth.uid() and status in ('searching', 'accepted');
end $$;

-- Le chauffeur fait avancer la course : in_progress, completed ou cancelled.
create or replace function public.driver_set_status(p_ride uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
declare r public.rides; rate numeric;
begin
  select * into r from public.rides where id = p_ride for update;
  if not found or r.driver_id <> auth.uid() then raise exception 'non autorisé'; end if;
  if p_status = 'in_progress' and r.status = 'accepted' then
    update public.rides set status = 'in_progress', started_at = now() where id = p_ride;
  elsif p_status = 'completed' and r.status = 'in_progress' then
    select commission into rate from public.app_settings where id = 1;
    update public.rides set status = 'completed', completed_at = now(),
      commission = round(r.final_price * rate, 2) where id = p_ride;
  elsif p_status = 'cancelled' and r.status = 'accepted' then
    update public.rides set status = 'cancelled' where id = p_ride;
  else
    raise exception 'changement impossible (% -> %)', r.status, p_status;
  end if;
end $$;

-- Coordonnées de l'autre personne d'une course acceptée (nom, téléphone, véhicule).
create or replace function public.ride_contact(p_ride uuid) returns json
language plpgsql stable security definer set search_path = public as $$
declare r public.rides; other uuid;
begin
  select * into r from public.rides where id = p_ride;
  if not found or r.status not in ('accepted', 'in_progress', 'completed') then return null; end if;
  if r.passenger_id = auth.uid() then other := r.driver_id;
  elsif r.driver_id = auth.uid() then other := r.passenger_id;
  else return null; end if;
  return (select json_build_object('name', full_name, 'phone', phone, 'car_model', car_model, 'plate', plate)
            from public.profiles where id = other);
end $$;

revoke execute on function public.accept_offer(uuid), public.cancel_ride(uuid),
  public.driver_set_status(uuid, text), public.ride_contact(uuid), public.ka_min_price(text, numeric, timestamptz)
  from public, anon;
grant execute on function public.accept_offer(uuid), public.cancel_ride(uuid),
  public.driver_set_status(uuid, text), public.ride_contact(uuid), public.ka_min_price(text, numeric, timestamptz)
  to authenticated;

-- Positions des chauffeurs : visibles par le chauffeur, et par le passager qui a une offre ou une course avec lui.
drop policy if exists "position : les connectés voient les chauffeurs en ligne" on public.driver_locations;
create policy "position : lecture" on public.driver_locations
  for select to authenticated using (
    driver_id = (select auth.uid())
    or exists (select 1 from public.rides r where r.driver_id = driver_locations.driver_id
               and r.passenger_id = (select auth.uid()) and r.status in ('accepted', 'in_progress'))
    or exists (select 1 from public.ride_offers o join public.rides r on r.id = o.ride_id
               where o.driver_id = driver_locations.driver_id and r.passenger_id = (select auth.uid())
               and r.status = 'searching')
  );

-- Temps réel.
alter publication supabase_realtime add table public.rides, public.ride_offers, public.driver_locations;

-- Permissions resserrées sur les fonctions.
revoke execute on function public.rides_before_insert(), public.offers_before_write() from public, anon, authenticated;
revoke execute on function public.is_admin(), public.is_driver() from public, anon;
grant execute on function public.is_admin(), public.is_driver() to authenticated;
revoke execute on function public.ka_min_price(text, numeric, timestamptz) from authenticated;

-- Abonnement : 100 MAD / 30 jours, premier mois gratuit (trigger ka_free_first_month).
