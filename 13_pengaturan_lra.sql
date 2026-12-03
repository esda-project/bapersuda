-- ============================================================================
-- 13_pengaturan_lra.sql — Penandatangan LRA (nama, pangkat, NIP) + jejak audit
-- AMAN dijalankan berulang. TIDAK menghapus/mengubah data anggaran, realisasi, maupun kas.
-- Jalankan di Supabase → SQL Editor. Data penandatangan disimpan di tabel app_settings
-- (kunci 'lra_penandatangan'); baca = semua pengguna login, tulis = Administrator saja.
-- ============================================================================

-- 1. Pastikan tabel ada (sudah ada bila 01_tambahan_aman.sql pernah dijalankan)
create table if not exists public.app_settings (
  key   text primary key,
  value text
);
alter table public.app_settings enable row level security;

-- 2. Kebijakan akses: anon tidak boleh apa pun; login boleh baca; hanya admin boleh tulis
revoke all on public.app_settings from anon;
grant select, insert, update, delete on public.app_settings to authenticated;

drop policy if exists settings_sel_auth on public.app_settings;
drop policy if exists settings_wr_auth  on public.app_settings;
create policy settings_sel_auth on public.app_settings for select to authenticated
  using (public.sg_auth_role() is not null);
create policy settings_wr_auth on public.app_settings for all to authenticated
  using (public.sg_auth_role() = 'admin') with check (public.sg_auth_role() = 'admin');

-- 3. Jejak audit: setiap pergantian penandatangan tercatat di menu Riwayat Aktivitas
--    (membutuhkan 08_riwayat_aktivitas.sql; dilewati otomatis bila belum ada)
do $$
begin
  if to_regprocedure('public.sg_audit_trg()') is not null then
    drop trigger if exists sg_audit_app_settings on public.app_settings;
    create trigger sg_audit_app_settings
      after insert or update or delete on public.app_settings
      for each row execute function public.sg_audit_trg();
    raise notice 'Trigger audit app_settings dipasang.';
  else
    raise notice 'sg_audit_trg() belum ada — jalankan 08_riwayat_aktivitas.sql lebih dulu bila ingin jejak audit.';
  end if;
end $$;

-- 4. Verifikasi (hasilnya harus: rls_aktif = true, dan tidak ada kebijakan untuk peran anon)
select c.relname as tabel, c.relrowsecurity as rls_aktif
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relname = 'app_settings';

select policyname, cmd, roles from pg_policies
where schemaname = 'public' and tablename = 'app_settings' order by policyname;

-- ROLLBACK (opsional): drop trigger if exists sg_audit_app_settings on public.app_settings;
--                      delete from public.app_settings where key = 'lra_penandatangan';
