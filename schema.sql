-- Omnisuite: schéma de départ PostgreSQL / Supabase.
-- IMPORTANT : activer RLS sur chaque table et ne jamais exposer la service_role key au navigateur.
create extension if not exists pgcrypto;

create type public.app_role as enum ('admin_societe','chef_agence','chauffeur_convoyeur','dispatcheur','super_admin');
create type public.staff_status as enum ('en_service','pause','fin_de_service','hors_service');
create table public.companies (
 id uuid primary key default gen_random_uuid(),
 company_id text unique not null,
 company_slug text unique not null,
 name text not null,
 logo_url text,
 phone text,
 country text default 'Mali',
 active boolean not null default true,
 trial_started_at timestamptz not null default now(),
 trial_ends_at timestamptz not null default (now()+interval '7 days'),
 subscription_status text not null default 'trial',
 bus_count integer not null default 1,
 created_at timestamptz not null default now()
);
create table public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 company_id uuid not null references public.companies(id) on delete cascade,
 full_name text not null,
 email text not null,
 phone text,
 role public.app_role not null default 'chef_agence',
 agency_id uuid,
 active boolean not null default true,
 staff_status public.staff_status not null default 'hors_service',
 status_changed_at timestamptz not null default now(),
 created_at timestamptz not null default now(),
 unique(company_id,email)
);
create table public.agencies(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,name text not null,city text not null);
create table public.vehicles(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,registration text not null,model text,active boolean default true);
create table public.routes(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,departure text not null,destination text not null,price_xof integer not null,price_usd numeric(10,2),active boolean default true);
create table public.trips(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,route_id uuid references public.routes(id),vehicle_id uuid references public.vehicles(id),departure_at timestamptz not null,station text,driver_id uuid references public.profiles(id),status text default 'planned');
create table public.bookings(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,trip_id uuid not null references public.trips(id),passenger_name text not null,seat_number text not null,amount integer not null,currency text not null default 'XOF',payment_status text not null default 'pending',qr_token text unique not null default encode(gen_random_bytes(24),'hex'),created_at timestamptz default now(),unique(trip_id,seat_number));
create table public.messages(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,sender_id uuid not null references public.profiles(id),body text not null,pinned boolean default false,created_at timestamptz default now());
create table public.reports(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,reporter_id uuid not null references public.profiles(id),category text not null,description text,photo_url text,latitude double precision,longitude double precision,created_at timestamptz default now());
create table public.meetings(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,created_by uuid not null references public.profiles(id),subject text not null,starts_at timestamptz not null,minutes text,created_at timestamptz default now());
create table public.meeting_attendees(meeting_id uuid references public.meetings(id) on delete cascade,user_id uuid references public.profiles(id) on delete cascade,primary key(meeting_id,user_id));
create table public.gps_positions(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,driver_id uuid not null references public.profiles(id),vehicle_id uuid references public.vehicles(id),latitude double precision not null,longitude double precision not null,heading numeric,speed numeric,recorded_at timestamptz default now(),gps_enabled boolean default true);
create table public.alerts(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,driver_id uuid references public.profiles(id),vehicle_id uuid references public.vehicles(id),kind text not null,severity text not null,description text,latitude double precision,longitude double precision,created_at timestamptz default now(),resolved_at timestamptz);
create table public.payment_settings(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,country text not null,method text not null,enabled boolean default false,merchant_reference text,unique(company_id,country,method));
create table public.subscriptions(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,plan integer not null,currency text not null,bus_count integer not null,amount numeric not null,status text not null default 'pending',payment_method text,payment_reference text,created_at timestamptz default now());
create table public.parcels(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,agency_id uuid references public.agencies(id),sender text not null,recipient text not null,photo_url text,pickup_code text not null,created_at timestamptz default now());
create table public.fuel_expenses(id uuid primary key default gen_random_uuid(),company_id uuid not null references public.companies(id) on delete cascade,driver_id uuid not null references public.profiles(id),vehicle_id uuid references public.vehicles(id),litres numeric not null,amount_xof integer not null,receipt_url text,created_at timestamptz default now());

-- Helper : profil lié à l'utilisateur authentifié.
create or replace function public.current_company_id() returns uuid language sql stable security definer set search_path=public as $$
 select company_id from public.profiles where id=auth.uid() and active=true limit 1
$$;
create or replace function public.current_role() returns public.app_role language sql stable security definer set search_path=public as $$
 select role from public.profiles where id=auth.uid() and active=true limit 1
$$;
create or replace function public.is_company_admin() returns boolean language sql stable security definer set search_path=public as $$
 select coalesce(public.current_role() in ('admin_societe','super_admin'),false)
$$;
grant execute on function public.current_company_id() to authenticated;
grant execute on function public.current_role() to authenticated;
grant execute on function public.is_company_admin() to authenticated;

-- Isolation stricte tenant : toutes les lignes sont bornées au company_id du profil connecté.
do $$ declare t text; begin
 foreach t in array array['agencies','vehicles','routes','trips','bookings','messages','reports','meetings','gps_positions','alerts','payment_settings','subscriptions','parcels','fuel_expenses'] loop
  execute format('alter table public.%I enable row level security',t);
  execute format('create policy %I on public.%I for select to authenticated using (company_id=public.current_company_id())',t||'_tenant_select',t);
  execute format('create policy %I on public.%I for insert to authenticated with check (company_id=public.current_company_id())',t||'_tenant_insert',t);
  execute format('create policy %I on public.%I for update to authenticated using (company_id=public.current_company_id()) with check (company_id=public.current_company_id())',t||'_tenant_update',t);
  execute format('create policy %I on public.%I for delete to authenticated using (company_id=public.current_company_id() and public.is_company_admin())',t||'_tenant_delete',t);
 end loop;
end $$;
alter table public.companies enable row level security;
create policy company_read_own on public.companies for select to authenticated using (id=public.current_company_id());
create policy company_update_admin on public.companies for update to authenticated using (id=public.current_company_id() and public.is_company_admin()) with check (id=public.current_company_id());
alter table public.profiles enable row level security;
create policy profile_read_company on public.profiles for select to authenticated using (company_id=public.current_company_id());
create policy profile_read_self on public.profiles for select to authenticated using (id=auth.uid());
create policy profile_update_self on public.profiles for update to authenticated using (id=auth.uid()) with check (id=auth.uid() and company_id=public.current_company_id() and role=(select p.role from public.profiles p where p.id=auth.uid()));
create policy profile_admin_update on public.profiles for update to authenticated using (company_id=public.current_company_id() and public.is_company_admin()) with check (company_id=public.current_company_id());
create policy profile_admin_insert on public.profiles for insert to authenticated with check (company_id=public.current_company_id() and public.is_company_admin());
-- Discussions : messages, signalements et réunions restent dans la société du membre.
alter table public.meeting_attendees enable row level security;
create policy attendees_company_scope on public.meeting_attendees for all to authenticated using (exists(select 1 from public.meetings m where m.id=meeting_id and m.company_id=public.current_company_id())) with check (exists(select 1 from public.meetings m where m.id=meeting_id and m.company_id=public.current_company_id()));
-- Le profil ne doit jamais être créé par le navigateur en choisissant librement son rôle/company_id.
-- Créer une Edge Function sécurisée (service role côté serveur) pour invitations, création de société et attribution des rôles.
