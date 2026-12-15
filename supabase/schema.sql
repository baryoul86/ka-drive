-- KA DRIVE : profils, positions des chauffeurs, photos privées.

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  role text not null check (role in ('passenger', 'driver')),
  full_name text not null,
  phone text not null,
  city text not null default 'Casablanca',
  car_model text,
  plate text,
  photos jsonb not null default '{}'::jsonb,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

create policy "profil : lecture du sien" on public.profiles
  for select to authenticated using ((select auth.uid()) = id);
create policy "profil : création du sien" on public.profiles
  for insert to authenticated with check ((select auth.uid()) = id and status = 'pending');
create policy "profil : modification du sien" on public.profiles
  for update to authenticated using ((select auth.uid()) = id) with check ((select auth.uid()) = id);

-- Seul KA DRIVE (administrateur) peut changer le statut de vérification.
revoke update on public.profiles from anon, authenticated;
grant update (email, role, full_name, phone, city, car_model, plate, photos) on public.profiles to authenticated;

create table if not exists public.driver_locations (
  driver_id uuid primary key references public.profiles(id) on delete cascade,
  lat double precision not null,
  lng double precision not null,
  online boolean not null default false,
  updated_at timestamptz not null default now()
);

alter table public.driver_locations enable row level security;

create policy "position : le chauffeur écrit la sienne" on public.driver_locations
  for all to authenticated
  using ((select auth.uid()) = driver_id)
  with check (
    (select auth.uid()) = driver_id
    and exists (select 1 from public.profiles p where p.id = driver_id and p.role = 'driver')
  );
create policy "position : les connectés voient les chauffeurs en ligne" on public.driver_locations
  for select to authenticated using (online);

-- Photos et documents : bucket privé, chaque utilisateur dans son dossier.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('documents', 'documents', false, 10485760, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

create policy "documents : envoi dans son dossier" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'documents' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "documents : remplacement dans son dossier" on storage.objects
  for update to authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "documents : lecture de son dossier" on storage.objects
  for select to authenticated
  using (bucket_id = 'documents' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- grant ajouté
grant update (id) on public.profiles to authenticated;
