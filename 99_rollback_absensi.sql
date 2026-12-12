-- Rollback modul absensi (hapus akun/profil penyedia lebih dulu bila ada)
do $$ declare t record; begin
  for t in select tablename from pg_tables where schemaname='public' and rowsecurity and tablename not like 'abs\_%' loop
    execute format('drop policy if exists abs_blok_penyedia on public.%I', t.tablename); end loop; end $$;
drop table if exists public.abs_audit, public.abs_rekap, public.abs_absensi, public.abs_libur, public.abs_kontrak, public.abs_akses cascade;
drop function if exists public.abs_admin_penyedia(jsonb), public.abs_absen(uuid,text,numeric,numeric), public.abs_hitung(uuid,date),
  public.abs_boleh(uuid), public.abs_peran(), public.abs_guard_absensi(), public.abs_guard_rekap(), public.abs_log();
-- Setelah akun 'penyedia' dihapus dari sianggaran_profiles, kembalikan constraint:
-- alter table public.sianggaran_profiles drop constraint sianggaran_profiles_role_check;
-- alter table public.sianggaran_profiles add constraint sianggaran_profiles_role_check check (role in ('admin','kpa','input','view'));
