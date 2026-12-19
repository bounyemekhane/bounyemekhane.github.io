-- Boğaziçi Yemekhane: kampüs canlı durumu (paket kaldı mı, tatlı bitti mi, yoğunluk)
-- Supabase > SQL Editor'a yapıştırıp Run'a basın. Birden fazla kez çalıştırmak zarar vermez.
-- 01_puanlar.sql daha önce çalıştırılmış olmalı (bogazici_mi fonksiyonunu kullanır).

create table if not exists public.kampus_durumu (
  id         bigint generated always as identity primary key,
  kullanici  uuid not null default auth.uid() references auth.users (id) on delete cascade,
  kampus     text not null check (kampus in ('kuzey', 'guney', 'hisar', 'saritepe', 'kandilli', 'anadolu_hisari')),
  tur        text not null check (tur in ('paket', 'tatli', 'yogunluk')),
  deger      text not null,
  zaman      timestamptz not null default now(),
  check (
    (tur in ('paket', 'tatli') and deger in ('var', 'bitti')) or
    (tur = 'yogunluk' and deger in ('bos', 'normal', 'kalabalik'))
  )
);

create index if not exists kampus_durumu_idx on public.kampus_durumu (kampus, tur, zaman desc);

alter table public.kampus_durumu enable row level security;

-- Herkes yalnızca kendi bildirimlerini görebilir.
drop policy if exists "kendi bildirimini gor" on public.kampus_durumu;
create policy "kendi bildirimini gor" on public.kampus_durumu
  for select to authenticated
  using (kullanici = auth.uid());

-- Boğaziçi e-postasıyla giriş yapan herkes bildirim verebilir; aynı kampüs ve konu için 2 dakikada bir.
-- İleri tarihli bildirim yok; paket bildirimi yalnızca Güney ve Kuzey için.
drop policy if exists "bildirim ver" on public.kampus_durumu;
create policy "bildirim ver" on public.kampus_durumu
  for insert to authenticated
  with check (
    kullanici = auth.uid()
    and public.bogazici_mi()
    and zaman > now() - interval '1 minute'
    and zaman <= now()
    and (tur <> 'paket' or kampus in ('guney', 'kuzey'))
    and not exists (
      select 1 from public.kampus_durumu d
      where d.kullanici = auth.uid() and d.kampus = kampus_durumu.kampus and d.tur = kampus_durumu.tur
        and d.zaman > now() - interval '2 minutes'
    )
  );

revoke all on public.kampus_durumu from anon;
grant select, insert on public.kampus_durumu to authenticated;

-- Sitenin gördüğü: son 1 saatteki en yeni bildirim ve o değeri kaç kişinin bildirdiği. Kimin bildirdiği dışarı çıkmaz.
create or replace function public.kampus_durumlari()
returns table (kampus text, tur text, deger text, zaman timestamptz, ayni_bildirim integer)
language sql stable
security definer
set search_path = public
as $$
  with son_saat as (
    select * from public.kampus_durumu where zaman > now() - interval '60 minutes'
  ), en_yeni as (
    select distinct on (kampus, tur) kampus, tur, deger, zaman
    from son_saat order by kampus, tur, zaman desc
  )
  select e.kampus, e.tur, e.deger, e.zaman,
         (select count(distinct s.kullanici)::integer from son_saat s
           where s.kampus = e.kampus and s.tur = e.tur and s.deger = e.deger
             and s.zaman > now() - interval '30 minutes')
  from en_yeni e
$$;

revoke all on function public.kampus_durumlari() from public;
grant execute on function public.kampus_durumlari() to anon, authenticated;
