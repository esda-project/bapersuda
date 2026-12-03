-- ============================================================================
-- 14_cek_keamanan.sql — PEMERIKSAAN SAJA (read-only). Tidak mengubah apa pun.
-- Jalankan di Supabase → SQL Editor, lalu periksa tiap hasil. Cocok dijalankan rutin (mis. tiap bulan).
-- ============================================================================

-- A. Semua tabel di schema public HARUS ber-RLS (rls_aktif = true). Baris false = celah.
select c.relname as tabel, c.relrowsecurity as rls_aktif
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind = 'r'
order by c.relrowsecurity, c.relname;

-- B. Peran anon (pengunjung tanpa login) TIDAK boleh punya hak pada tabel aplikasi. Hasil harus KOSONG.
select table_name, privilege_type
from information_schema.role_table_grants
where table_schema = 'public' and grantee = 'anon'
order by table_name, privilege_type;

-- C. Kebijakan yang terbuka lebar (using = true / tanpa syarat) — periksa satu per satu. Idealnya KOSONG.
select tablename, policyname, cmd, roles, qual
from pg_policies
where schemaname = 'public'
  and (qual is null or lower(qual) in ('true', '(true)'))
  and cmd <> 'INSERT'
order by tablename, policyname;

-- D. Kebijakan yang memberi akses ke peran anon atau public. Hasil harus KOSONG.
select tablename, policyname, cmd, roles
from pg_policies
where schemaname = 'public' and (roles::text ilike '%anon%' or roles::text ilike '%public%')
order by tablename, policyname;

-- E. Fungsi SECURITY DEFINER yang masih bisa dipanggil anon. Hasil harus KOSONG.
select p.proname as fungsi
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.prosecdef
  and has_function_privilege('anon', p.oid, 'execute');  -- anon ikut mewarisi hak PUBLIC, jadi satu cek ini cukup

-- F. Akun administrator (pastikan hanya orang yang berwenang)
select username, nama, role from public.sianggaran_profiles where role = 'admin' order by username;

-- G. Aktivitas tulis terbaru dari riwayat (butuh 08_riwayat_aktivitas.sql)
select waktu, tabel, aksi, username, role
from public.sianggaran_riwayat order by waktu desc limit 30;
