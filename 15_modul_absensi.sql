-- ============================================================================
-- SIANGGARAN — 15 MODUL ABSENSI & PENGUPAHAN JASA TENAGA KEBERSIHAN (e-Purchasing)
-- Tidak mengubah/menghapus data anggaran. Aman diulang. Rollback: 99_rollback_absensi.sql
-- Peran modul: penyedia (role baru), pptk (=role input), ppk (=role kpa), admin, pp (tabel abs_akses)
-- Jalankan di Supabase > SQL Editor SETELAH 01..14.
-- ============================================================================
do $$ declare n text; begin
  for n in select con.conname from pg_constraint con join pg_class r on r.oid=con.conrelid
           where r.relname='sianggaran_profiles' and con.contype='c' and pg_get_constraintdef(con.oid) ilike '%role%' loop
    execute format('alter table public.sianggaran_profiles drop constraint %I', n);
  end loop;
  alter table public.sianggaran_profiles add constraint sianggaran_profiles_role_check
    check (role in ('admin','kpa','input','view','penyedia'));
end $$;

create table if not exists public.abs_akses(
  user_id uuid primary key references auth.users on delete cascade,
  peran text not null check (peran in ('pp')));

create or replace function public.abs_peran() returns text language sql stable security definer set search_path='' as $$
  select case p.role when 'penyedia' then 'penyedia' when 'input' then 'pptk' when 'kpa' then 'ppk' when 'admin' then 'admin'
         else (select a.peran from public.abs_akses a where a.user_id=p.id) end
  from public.sianggaran_profiles p where p.id=(select auth.uid()) $$;

create table if not exists public.abs_kontrak(
  id uuid primary key default gen_random_uuid(),
  no_paket text not null, no_pesanan text, nama_paket text not null,
  penyedia_id uuid not null references public.sianggaran_profiles(id),
  pptk_id uuid not null references public.sianggaran_profiles(id),
  ppk_id uuid not null references public.sianggaran_profiles(id),
  pp_id uuid references public.sianggaran_profiles(id),
  nama_penyedia text not null, nik text, nama_pptk text, nip_pptk text, nama_ppk text, nip_ppk text,
  nilai_total numeric not null check (nilai_total>0), nilai_bulanan numeric not null check (nilai_bulanan>0),
  tgl_mulai date not null, tgl_selesai date not null,
  tol_menit int not null default 15, jam_per_hari int not null default 8,
  jam_masuk time not null default '07:00', jam_pulang time not null default '16:00',
  tarif_pph numeric not null default 5, punya_npwp boolean not null default true,
  created_at timestamptz default now());

create or replace function public.abs_boleh(k uuid) returns boolean language sql stable security definer set search_path='' as $$
  select public.abs_peran()='admin' or exists(select 1 from public.abs_kontrak c where c.id=k
    and (select auth.uid()) in (c.penyedia_id,c.pptk_id,c.ppk_id,c.pp_id)) $$;

create table if not exists public.abs_libur(tanggal date primary key, ket text);
create table if not exists public.abs_absensi(
  id uuid primary key default gen_random_uuid(),
  kontrak_id uuid not null references public.abs_kontrak on delete cascade, tanggal date not null,
  status text not null default 'H' check (status in ('H','STP','ITP','SP','IP')),
  jam_datang time, jam_pulang time, menit_telat int not null default 0,
  pengganti text, pengganti_disetujui boolean not null default false,
  lat numeric, lng numeric, laporan text, foto_data text check (length(foto_data)<=300000),
  verif text check (verif in ('ok','no')), verif_by uuid, updated_at timestamptz default now(),
  unique(kontrak_id,tanggal));
create table if not exists public.abs_rekap(
  kontrak_id uuid references public.abs_kontrak on delete cascade, periode date,
  status text not null default 'draft' check (status in ('draft','submitted','verified','approved')),
  snapshot jsonb, updated_by uuid, updated_at timestamptz default now(), primary key(kontrak_id,periode));
create table if not exists public.abs_audit(id bigserial primary key, waktu timestamptz default now(),
  user_id uuid, tabel text, aksi text, data jsonb);

-- Perhitungan resmi dilakukan di server (identik dengan Excel acuan)
create or replace function public.abs_hitung(k uuid, p date) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare c public.abs_kontrak; x public.abs_absensi; g timestamp; today date:=(now() at time zone 'Asia/Jakarta')::date;
  hke int:=0; h int:=0; a int:=0; tp int:=0; pg int:=0; pend int:=0; late int:=0; kon int; hth int; pot numeric; br numeric; pph numeric;
begin
  if not public.abs_boleh(k) then raise exception 'Tidak berhak' using errcode='42501'; end if;
  select * into c from public.abs_kontrak where id=k;
  for g in select generate_series(p::timestamp,(p+interval '1 month - 1 day')::timestamp,'1 day') loop
    continue when extract(isodow from g)>5 or exists(select 1 from public.abs_libur l where l.tanggal=g::date);
    hke:=hke+1;
    select * into x from public.abs_absensi where kontrak_id=k and tanggal=g::date;
    if not found then if g::date<today then a:=a+1; end if; continue; end if;
    if x.status='H' then h:=h+1; if x.menit_telat>c.tol_menit then late:=late+x.menit_telat; end if;
    elsif x.status in ('STP','ITP') then tp:=tp+1;
    elsif x.pengganti_disetujui then pg:=pg+1; else tp:=tp+1; pend:=pend+1; end if;
  end loop;
  kon:=late/(c.jam_per_hari*60); hth:=least(hke,a+tp+kon);
  pot:=case when hke>0 then round(hth::numeric/hke*c.nilai_bulanan) else 0 end; br:=c.nilai_bulanan-pot;
  pph:=round(br*0.5*(c.tarif_pph/100)*case when c.punya_npwp then 1 else 1.2 end);
  return jsonb_build_object('hke',hke,'hadir',h,'alpa',a,'tp',tp,'pg',pg,'pend',pend,'late',late,'kon',kon,'hth',hth,
    'nilai',c.nilai_bulanan,'pot',pot,'bruto',br,'pph',pph,'net',br-pph);
end $$;

-- Absen bertanda waktu SERVER (jam tidak bisa diubah dari browser)
create or replace function public.abs_absen(k uuid, tipe text, plat numeric default null, plng numeric default null) returns void
language plpgsql security definer set search_path='' as $$
declare c public.abs_kontrak; n timestamp:=now() at time zone 'Asia/Jakarta'; d date:=(now() at time zone 'Asia/Jakarta')::date; t time:=date_trunc('minute',now() at time zone 'Asia/Jakarta')::time;
begin
  select * into c from public.abs_kontrak where id=k and penyedia_id=(select auth.uid());
  if not found then raise exception 'Bukan kontrak Anda'; end if;
  if d<c.tgl_mulai or d>c.tgl_selesai then raise exception 'Di luar masa kontrak'; end if;
  if extract(isodow from d)>5 or exists(select 1 from public.abs_libur where tanggal=d) then raise exception 'Hari libur'; end if;
  if coalesce((select status from public.abs_rekap where kontrak_id=k and periode=date_trunc('month',d)::date),'draft')<>'draft' then raise exception 'Bulan terkunci'; end if;
  perform set_config('abs.rpc','1',true);
  if tipe='datang' then
    insert into public.abs_absensi(kontrak_id,tanggal,status,jam_datang,menit_telat,lat,lng)
    values(k,d,'H',t,greatest(0,floor(extract(epoch from (t-c.jam_masuk))/60))::int,plat,plng)
    on conflict(kontrak_id,tanggal) do update set status='H',jam_datang=excluded.jam_datang,menit_telat=excluded.menit_telat,lat=excluded.lat,lng=excluded.lng
      where public.abs_absensi.jam_datang is null;
    if not found then raise exception 'Sudah absen datang'; end if;
  elsif tipe='pulang' then
    update public.abs_absensi set jam_pulang=t, menit_telat=menit_telat+greatest(0,floor(extract(epoch from (c.jam_pulang-t))/60))::int
    where kontrak_id=k and tanggal=d and jam_datang is not null and jam_pulang is null;
    if not found then raise exception 'Belum absen datang / sudah absen pulang'; end if;
  else raise exception 'Tipe tidak valid'; end if;
end $$;

create or replace function public.abs_guard_absensi() returns trigger language plpgsql security definer set search_path='' as $$
declare r text:=public.abs_peran(); st text; v text; pj boolean; d date:=(now() at time zone 'Asia/Jakarta')::date;
begin
  select s.status into st from public.abs_rekap s where s.kontrak_id=new.kontrak_id and s.periode=date_trunc('month',new.tanggal)::date;
  st:=coalesce(st,'draft'); new.updated_at:=now();
  if r='admin' then return new; end if;
  if r='penyedia' then
    if st<>'draft' then raise exception 'Bulan sudah diajukan/terkunci'; end if;
    if not exists(select 1 from public.abs_kontrak c where c.id=new.kontrak_id and c.penyedia_id=(select auth.uid())) then raise exception 'Bukan kontrak Anda'; end if;
    if new.tanggal>d then raise exception 'Tanggal belum tiba'; end if;
    if coalesce(current_setting('abs.rpc',true),'')<>'1' then
      if tg_op='UPDATE' then new.jam_datang:=old.jam_datang; new.jam_pulang:=old.jam_pulang; new.menit_telat:=old.menit_telat; new.lat:=old.lat; new.lng:=old.lng;
      else new.jam_datang:=null; new.jam_pulang:=null; new.menit_telat:=0; new.lat:=null; new.lng:=null; end if;
      if new.status='H' and new.jam_datang is null then raise exception 'Gunakan tombol Absen Datang'; end if;
    end if;
    new.verif:=null; new.verif_by:=null; new.pengganti_disetujui:=false; return new;
  end if;
  if tg_op='INSERT' then raise exception 'Peran % tidak boleh menambah absensi', r; end if;
  if r='pptk' and st='submitted' then v:=new.verif; new:=old; new.verif:=v; new.verif_by:=(select auth.uid()); new.updated_at:=now(); return new;
  elsif r='ppk' and st in ('draft','submitted','verified') then pj:=new.pengganti_disetujui; new:=old; new.pengganti_disetujui:=pj; new.updated_at:=now(); return new; end if;
  raise exception 'Tidak diizinkan pada status % untuk peran %', st, r;
end $$;
drop trigger if exists t_abs_guard on public.abs_absensi;
create trigger t_abs_guard before insert or update on public.abs_absensi for each row execute function public.abs_guard_absensi();

create or replace function public.abs_guard_rekap() returns trigger language plpgsql security definer set search_path='' as $$
declare r text:=public.abs_peran(); o text:=coalesce(old.status,'draft');
begin
  new.updated_by:=(select auth.uid()); new.updated_at:=now();
  if not (r='admin' or (tg_op='UPDATE' and o=new.status)
    or (r='penyedia' and o='draft' and new.status in ('draft','submitted') and exists(select 1 from public.abs_kontrak c where c.id=new.kontrak_id and c.penyedia_id=(select auth.uid())))
    or (r='pptk' and o='submitted' and new.status in ('verified','draft'))
    or (r='ppk' and o='verified' and new.status in ('approved','draft'))) then
    raise exception 'Transisi % -> % tidak diizinkan untuk %', o, new.status, coalesce(r,'-'); end if;
  if new.status='approved' and o<>'approved' then new.snapshot:=public.abs_hitung(new.kontrak_id,new.periode); end if;
  if o='approved' and tg_op='UPDATE' and r<>'admin' then raise exception 'Rekap sudah disetujui dan terkunci'; end if;
  return new;
end $$;
drop trigger if exists t_abs_guard_rekap on public.abs_rekap;
create trigger t_abs_guard_rekap before insert or update on public.abs_rekap for each row execute function public.abs_guard_rekap();

create or replace function public.abs_log() returns trigger language plpgsql security definer set search_path='' as $$
begin insert into public.abs_audit(user_id,tabel,aksi,data) values((select auth.uid()),tg_table_name,tg_op,to_jsonb(new)-'foto_data'); return new; end $$;
drop trigger if exists a_abs_absensi on public.abs_absensi; create trigger a_abs_absensi after insert or update on public.abs_absensi for each row execute function public.abs_log();
drop trigger if exists a_abs_rekap on public.abs_rekap; create trigger a_abs_rekap after insert or update on public.abs_rekap for each row execute function public.abs_log();
drop trigger if exists a_abs_kontrak on public.abs_kontrak; create trigger a_abs_kontrak after insert or update on public.abs_kontrak for each row execute function public.abs_log();

alter table public.abs_akses enable row level security; alter table public.abs_kontrak enable row level security;
alter table public.abs_libur enable row level security;  alter table public.abs_absensi enable row level security;
alter table public.abs_rekap enable row level security;  alter table public.abs_audit enable row level security;
drop policy if exists abs_akses_r on public.abs_akses; create policy abs_akses_r on public.abs_akses for select to authenticated using (user_id=(select auth.uid()) or public.abs_peran()='admin');
drop policy if exists abs_akses_w on public.abs_akses; create policy abs_akses_w on public.abs_akses for all to authenticated using (public.abs_peran()='admin') with check (public.abs_peran()='admin');
drop policy if exists abs_kon_r on public.abs_kontrak; create policy abs_kon_r on public.abs_kontrak for select to authenticated using (public.abs_boleh(id));
drop policy if exists abs_kon_i on public.abs_kontrak; create policy abs_kon_i on public.abs_kontrak for insert to authenticated with check (public.abs_peran() in ('pp','admin'));
drop policy if exists abs_kon_u on public.abs_kontrak; create policy abs_kon_u on public.abs_kontrak for update to authenticated using (public.abs_boleh(id) and public.abs_peran() in ('pp','ppk','admin'));
drop policy if exists abs_lib_r on public.abs_libur; create policy abs_lib_r on public.abs_libur for select to authenticated using (public.abs_peran() is not null);
drop policy if exists abs_lib_w on public.abs_libur; create policy abs_lib_w on public.abs_libur for all to authenticated using (public.abs_peran() in ('ppk','pp','admin')) with check (public.abs_peran() in ('ppk','pp','admin'));
drop policy if exists abs_abs_r on public.abs_absensi; create policy abs_abs_r on public.abs_absensi for select to authenticated using (public.abs_boleh(kontrak_id));
drop policy if exists abs_abs_i on public.abs_absensi; create policy abs_abs_i on public.abs_absensi for insert to authenticated with check (public.abs_boleh(kontrak_id) and public.abs_peran() in ('penyedia','admin'));
drop policy if exists abs_abs_u on public.abs_absensi; create policy abs_abs_u on public.abs_absensi for update to authenticated using (public.abs_boleh(kontrak_id) and public.abs_peran() in ('penyedia','pptk','ppk','admin'));
drop policy if exists abs_rek_r on public.abs_rekap; create policy abs_rek_r on public.abs_rekap for select to authenticated using (public.abs_boleh(kontrak_id));
drop policy if exists abs_rek_i on public.abs_rekap; create policy abs_rek_i on public.abs_rekap for insert to authenticated with check (public.abs_boleh(kontrak_id) and public.abs_peran() in ('penyedia','admin'));
drop policy if exists abs_rek_u on public.abs_rekap; create policy abs_rek_u on public.abs_rekap for update to authenticated using (public.abs_boleh(kontrak_id) and public.abs_peran() in ('penyedia','pptk','ppk','admin'));
drop policy if exists abs_aud_r on public.abs_audit; create policy abs_aud_r on public.abs_audit for select to authenticated using (public.abs_peran() in ('admin','ppk','pp'));

-- KEAMANAN: akun penyedia (pihak luar) DILARANG membaca/menulis semua tabel SIANGGARAN lain.
-- Policy RESTRICTIVE ditambahkan di atas policy lama (policy lama tidak diubah).
do $$ declare t record; begin
  for t in select tablename from pg_tables where schemaname='public' and rowsecurity
           and tablename not like 'abs\_%' and tablename<>'sianggaran_profiles' loop
    execute format('drop policy if exists abs_blok_penyedia on public.%I', t.tablename);
    execute format($f$create policy abs_blok_penyedia on public.%I as restrictive for all to authenticated
      using (coalesce(public.sg_auth_role(),'')<>'penyedia') with check (coalesce(public.sg_auth_role(),'')<>'penyedia')$f$, t.tablename);
  end loop;
end $$;
drop policy if exists abs_blok_penyedia on public.sianggaran_profiles;
create policy abs_blok_penyedia on public.sianggaran_profiles as restrictive for all to authenticated
  using (coalesce(public.sg_auth_role(),'')<>'penyedia' or id=(select auth.uid()))
  with check (coalesce(public.sg_auth_role(),'')<>'penyedia' or id=(select auth.uid()));

-- Admin membuat akun penyedia (username + password >= 12 karakter; wajib ganti saat login pertama)
create or replace function public.abs_admin_penyedia(p jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare uid uuid:=gen_random_uuid(); u text:=lower(btrim(coalesce(p->>'username',''))); pw text:=coalesce(p->>'password',''); em text; nm text:=btrim(coalesce(p->>'nama',''));
begin
  if public.sg_auth_role() is distinct from 'admin' then raise exception 'Hanya admin' using errcode='42501'; end if;
  if u !~ '^[a-z0-9._-]{3,40}$' then raise exception 'Username 3-40 karakter: a-z 0-9 . _ -'; end if;
  if length(pw)<12 then raise exception 'Password minimal 12 karakter'; end if;
  if nm='' then raise exception 'Nama wajib diisi'; end if;
  em:=u||'@sianggaran.invalid';
  if exists(select 1 from auth.users where email=em) then raise exception 'Username sudah dipakai'; end if;
  insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at,
    confirmation_token,recovery_token,email_change,email_change_token_new,email_change_token_current,phone_change,phone_change_token,reauthentication_token)
  values('00000000-0000-0000-0000-000000000000',uid,'authenticated','authenticated',em,extensions.crypt(pw,extensions.gen_salt('bf')),now(),
    '{"provider":"email","providers":["email"]}','{}',now(),now(),'','','','','','','','');
  insert into auth.identities(id,user_id,identity_data,provider,provider_id,last_sign_in_at,created_at,updated_at)
  values(gen_random_uuid(),uid,jsonb_build_object('sub',uid::text,'email',em,'email_verified',true),'email',uid::text,now(),now(),now());
  insert into public.sianggaran_profiles(id,username,nama,role,jabatan,nip,must_change_password)
  values(uid,u,left(nm,200),'penyedia','Penyedia Jasa Tenaga Kebersihan',nullif(left(btrim(coalesce(p->>'nik','')),30),''),true);
  return jsonb_build_object('id',uid,'username',u);
end $$;

revoke all on function public.abs_peran(), public.abs_boleh(uuid), public.abs_hitung(uuid,date), public.abs_absen(uuid,text,numeric,numeric), public.abs_admin_penyedia(jsonb) from public, anon;
grant execute on function public.abs_peran(), public.abs_boleh(uuid), public.abs_hitung(uuid,date), public.abs_absen(uuid,text,numeric,numeric), public.abs_admin_penyedia(jsonb) to authenticated;

-- Menetapkan Pejabat Pengadaan (akun internal, mis. role 'view'):  insert into public.abs_akses values ('<uuid user>','pp');
