-- Boğaziçi Yemekhane: puanlama tablosu
-- Supabase > SQL Editor'a yapıştırıp Run'a basın. Birden fazla kez çalıştırmak zarar vermez.

-- Giriş yapan kişinin e-postası bogazici.edu.tr (veya std.bogazici.edu.tr gibi alt alan) mı?
create or replace function public.bogazici_mi()
returns boolean
language sql stable
as $$
  select coalesce(lower(auth.jwt() ->> 'email') ~ '^[^@]+@([a-z0-9-]+\.)*bogazici\.edu\.tr$', false)
$$;

-- İstanbul saatine göre bugünün tarihi
create or replace function public.bugun_istanbul()
returns date
language sql stable
as $$
  select (now() at time zone 'Europe/Istanbul')::date
$$;

create table if not exists public.puanlar (
  kullanici  uuid     not null default auth.uid() references auth.users (id) on delete cascade,
  yemek_id   integer  not null check (yemek_id > 0),
  tarih      date     not null default public.bugun_istanbul(),
  puan       smallint not null check (puan between 1 and 5),
  verildi    timestamptz not null default now(),
  primary key (kullanici, yemek_id, tarih)
);

create index if not exists puanlar_yemek_idx on public.puanlar (yemek_id);

alter table public.puanlar enable row level security;

-- Herkes yalnızca KENDİ puanlarını görebilir. Başkalarının puanları hiçbir zaman okunamaz.
drop policy if exists "kendi puanini gor" on public.puanlar;
create policy "kendi puanini gor" on public.puanlar
  for select to authenticated
  using (kullanici = auth.uid());

-- Yalnızca Boğaziçi e-postasıyla giriş yapanlar, yalnızca bugünün yemeğine, kendi adına puan verebilir.
drop policy if exists "puan ver" on public.puanlar;
create policy "puan ver" on public.puanlar
  for insert to authenticated
  with check (kullanici = auth.uid() and public.bogazici_mi() and tarih = public.bugun_istanbul());

-- Aynı gün içinde fikrini değiştirebilir.
drop policy if exists "puan degistir" on public.puanlar;
create policy "puan degistir" on public.puanlar
  for update to authenticated
  using (kullanici = auth.uid() and tarih = public.bugun_istanbul())
  with check (kullanici = auth.uid() and public.bogazici_mi() and tarih = public.bugun_istanbul());

revoke all on public.puanlar from anon;
grant select, insert, update on public.puanlar to authenticated;

-- Sitenin gördüğü tek şey: yemek başına ortalama ve oy sayısı. Kimin oy verdiği dışarı çıkmaz.
create or replace function public.yemek_ortalamalari(yemekler integer[])
returns table (yemek_id integer, ortalama numeric, oy_sayisi integer)
language sql stable
security definer
set search_path = public
as $$
  select p.yemek_id, round(avg(p.puan)::numeric, 1), count(*)::integer
  from public.puanlar p
  where p.yemek_id = any(yemekler)
  group by p.yemek_id
$$;

revoke all on function public.yemek_ortalamalari(integer[]) from public;
grant execute on function public.yemek_ortalamalari(integer[]) to anon, authenticated;
