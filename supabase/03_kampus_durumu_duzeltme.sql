-- Boğaziçi Yemekhane: kampüs durumu bildirim kuralı düzeltmesi
-- Supabase > SQL Editor'a yapıştırıp Run'a basın. Birden fazla kez çalıştırmak zarar vermez.
-- 02_kampus_durumu.sql daha önce çalıştırılmış olmalı.
--
-- 1) İleri tarihli bildirim girilemez: zaman en fazla "şimdi" olabilir.
-- 2) "Paket kaldı mı?" bildirimi yalnızca Güney ve Kuzey kampüsleri için verilebilir.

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
