/* SIANGGARAN — Modul Absensi & Pengupahan Jasa Tenaga Kebersihan (e-Purchasing Inaproc)
   Memakai: sbClient, STATE, showToast dari index.html. Perhitungan resmi di server (rpc abs_hitung). */
(function () {
'use strict';
const ST = {H:'Hadir Penuh',STP:'Sakit (Tanpa Pengganti)',ITP:'Izin (Tanpa Pengganti)',SP:'Sakit (Ada Pengganti)',IP:'Izin (Ada Pengganti)'};
const WF = {draft:'Draft (Penyedia)',submitted:'Diajukan, menunggu PPTK',verified:'Terverifikasi PPTK, menunggu PPK',approved:'Disetujui PPK (BAPHP)'};
const HR = ['Min','Sen','Sel','Rab','Kam','Jum','Sab'];
const A = {peran:null,kid:null,bln:'',kon:[],ab:[],rek:null,hit:null,lib:[],sel:null,prof:[],page:'absHarian'};
const E = s => String(s==null?'':s).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const rp = n => 'Rp' + new Intl.NumberFormat('id-ID').format(Math.round(n||0));
const today = () => new Date().toLocaleDateString('sv-SE',{timeZone:'Asia/Jakarta'});
const dm = d => d.slice(8)+'/'+d.slice(5,7);
const wk = () => (A.rek && A.rek.status) || 'draft';
const K = () => A.kon.find(x=>x.id===A.kid);
const box = h => { const b = document.getElementById('absBox'); if (b) b.innerHTML = h; };
const ok = (m) => showToast(m,'success'), er = (e) => showToast((e && e.message) || String(e), 'error');
A.bln = today().slice(0,7);

const ABS_PAGES = {absHarian:['penyedia','pptk','ppk','pp','admin'], absRekap:['penyedia','pptk','ppk','pp','admin'], absKontrak:['pp','admin']};
window.absBoleh = p => !!ABS_PAGES[p] && ABS_PAGES[p].includes(A.peran);

window.absInit = async function () {
  try { const r = await sbClient.rpc('abs_peran'); A.peran = r.data || ''; } catch (e) { A.peran = ''; }
  const pen = STATE.user && STATE.user.role === 'penyedia';
  document.querySelectorAll('.abs-only').forEach(n => n.style.display = A.peran ? '' : 'none');
  const kon = document.getElementById('nav-absKontrak'); if (kon) kon.style.display = ['pp','admin'].includes(A.peran) ? '' : 'none';
  if (pen) document.querySelectorAll('.sidebar-nav > *').forEach(n => { if (!n.classList.contains('abs-only')) n.style.display = 'none'; });
};

async function load() {
  const k = await sbClient.from('abs_kontrak').select('*').order('created_at');
  A.kon = k.data || [];
  if (!A.kon.some(x => x.id === A.kid)) A.kid = A.kon[0] ? A.kon[0].id : null;
  A.ab = []; A.rek = null; A.hit = null;
  if (!A.kid) return;
  const [y,m] = A.bln.split('-').map(Number), p = A.bln+'-01', e = A.bln+'-'+String(new Date(y,m,0).getDate());
  const [a,r,l,h] = await Promise.all([
    sbClient.from('abs_absensi').select('*').eq('kontrak_id',A.kid).gte('tanggal',p).lte('tanggal',e).order('tanggal'),
    sbClient.from('abs_rekap').select('*').eq('kontrak_id',A.kid).eq('periode',p).maybeSingle(),
    sbClient.from('abs_libur').select('tanggal'),
    sbClient.rpc('abs_hitung',{k:A.kid,p:p})]);
  A.ab = a.data || []; A.rek = r.data; A.lib = (l.data||[]).map(x=>x.tanggal);
  A.hit = (A.rek && A.rek.status==='approved' && A.rek.snapshot) ? A.rek.snapshot : h.data;
}
function days() {
  const [y,m] = A.bln.split('-').map(Number), o = [];
  for (let d=1; d<=new Date(y,m,0).getDate(); d++) { const x = new Date(y,m-1,d), w = x.getDay(), s = A.bln+'-'+String(d).padStart(2,'0');
    if (w>0 && w<6 && !A.lib.includes(s)) o.push(s); }
  return o;
}
const rec = d => A.ab.find(x => x.tanggal === d);
const head = () => `<div class="abs-r"><select class="form-select" onchange="absPilih(this.value)">${A.kon.map(k=>`<option value="${k.id}" ${k.id===A.kid?'selected':''}>${E(k.nama_penyedia)} — ${E(k.no_paket)}</option>`).join('')}</select>
<input type="month" class="form-input" value="${A.bln}" onchange="absBln(this.value)"><span class="abs-b">${WF[wk()]}</span></div>`;
const shell = (t, s) => `<style>.abs-r{display:flex;flex-wrap:wrap;gap:8px;align-items:center;margin-bottom:12px}.abs-c{background:var(--c-surface,#fff);border:1px solid var(--c-border,#ddd);border-radius:14px;padding:16px;margin-bottom:14px}.abs-b{padding:3px 12px;border-radius:99px;background:var(--c-border,#ddd);font-size:12px;font-weight:600}.abs-t{width:100%;border-collapse:collapse;font-size:13px}.abs-t th,.abs-t td{padding:7px 8px;border-bottom:1px solid var(--c-border,#ddd);text-align:left}.abs-sc{overflow-x:auto}.abs-kv{display:grid;grid-template-columns:1fr auto;gap:5px 14px}.abs-kv b{text-align:right}.abs-sg{display:flex;justify-content:space-around;text-align:center;margin-top:22px;gap:10px}.abs-g{display:grid;grid-template-columns:repeat(auto-fill,minmax(150px,1fr));gap:8px}.abs-g img{width:100%;border-radius:6px}
@media print{@page{size:A4;margin:15mm}body *{visibility:hidden}#absLap,#absLap *{visibility:visible}#absLap{position:absolute;left:0;top:0;width:100%;color:#000;background:#fff;border:0}#absLap th,#absLap td{border:1px solid #444;color:#000}.abs-np{display:none!important}.abs-pb{break-before:page}}</style>
<div id="absBox" data-p="${t}">Memuat…</div>`;
function boot(t, fn) { setTimeout(async () => { try { await load(); box(A.kid || A.peran==='pp' || A.peran==='admin' ? fn() : '<div class="abs-c">Belum ada kontrak yang terhubung dengan akun Anda.</div>' + (t==='absKontrak'?fn():'')); } catch (e) { box('<div class="abs-c">Gagal memuat: '+E(e.message)+'</div>'); } }, 0); }
const redraw = async () => { await load(); const p = document.querySelector('#absBox').dataset.p; box(({absHarian:harian,absRekap:rekap,absKontrak:kontrak})[p]()); };

window.absPilih = v => { A.kid = v; redraw(); };
window.absBln = v => { if (v) { A.bln = v; A.sel = null; redraw(); } };

/* ---------------- ABSEN HARIAN ---------------- */
window.renderAbsHarian = () => { boot('absHarian', harian); return shell('absHarian'); };
function harian() {
  const k = K(), p = A.peran, w = wk(), td = today(), r0 = rec(td); let h = head();
  if (!k) return h;
  if (p === 'penyedia' && A.bln === td.slice(0,7) && days().includes(td)) {
    const lock = w !== 'draft';
    h += `<div class="abs-c"><b>Absen hari ini (${td})</b> — jam baku ${E(k.jam_masuk.slice(0,5))}–${E(k.jam_pulang.slice(0,5))}<div class="abs-r" style="margin-top:8px">
<button class="btn btn-primary" ${lock||(r0&&r0.jam_datang)?'disabled':''} onclick="absAbsen('datang')">Absen Datang${r0&&r0.jam_datang?' '+r0.jam_datang.slice(0,5):''}</button>
<button class="btn btn-primary" ${lock||!r0||!r0.jam_datang||r0.jam_pulang?'disabled':''} onclick="absAbsen('pulang')">Absen Pulang${r0&&r0.jam_pulang?' '+r0.jam_pulang.slice(0,5):''}</button></div>
<small>Waktu dicatat oleh server, lokasi GPS dicatat bila diizinkan.</small></div>`;
  }
  h += `<div class="abs-c"><div class="abs-sc"><table class="abs-t"><tr><th>Tgl</th><th>Status</th><th>Datang</th><th>Pulang</th><th>Telat/Awal</th><th>Verif PPTK</th><th>Pengganti</th><th></th></tr>`;
  for (const d of days()) { const x = rec(d), past = d < td;
    h += `<tr><td>${dm(d)}</td><td>${x?E(ST[x.status]):(past?'<span style="color:#c0392b">Alpa (otomatis)</span>':'-')}</td><td>${x&&x.jam_datang?x.jam_datang.slice(0,5):''}</td><td>${x&&x.jam_pulang?x.jam_pulang.slice(0,5):''}</td><td>${x?x.menit_telat:0}</td>
<td>${x?(x.verif==='ok'?'Sah':x.verif==='no'?'Ditolak':'-'):''}</td><td>${x&&/^(SP|IP)$/.test(x.status)?E(x.pengganti||'?')+(x.pengganti_disetujui?' ✔':''):''}</td><td>
${p==='penyedia'&&w==='draft'&&d<=td?`<button class="btn btn-outline btn-sm" onclick="absBuka('${d}')">Isi</button>`:`<button class="btn btn-outline btn-sm" onclick="absBuka('${d}')">Lihat</button>`}
${p==='pptk'&&x&&w==='submitted'?`<button class="btn btn-primary btn-sm" onclick="absVerif('${x.id}','ok')">Sah</button> <button class="btn btn-red btn-sm" onclick="absVerif('${x.id}','no')">Tolak</button>`:''}
${p==='ppk'&&x&&/^(SP|IP)$/.test(x.status)&&w!=='approved'?`<button class="btn btn-outline btn-sm" onclick="absPengganti('${x.id}',${!x.pengganti_disetujui})">${x.pengganti_disetujui?'Batal':'Setujui'} pengganti</button>`:''}
${['ppk','pp','admin'].includes(p)&&w!=='approved'?`<button class="btn btn-outline btn-sm" onclick="absLibur('${d}')">Libur</button>`:''}</td></tr>`; }
  h += `</table></div></div>`;
  if (A.sel) h += detail(A.sel);
  return h;
}
function detail(d) {
  const x = rec(d) || {status:'STP'}, can = A.peran==='penyedia' && wk()==='draft' && d<=today(), dis = can?'':'disabled';
  const opts = Object.entries(ST).filter(([c])=>c!=='H' || x.status==='H').map(([c,v])=>`<option value="${c}" ${x.status===c?'selected':''}>${v}</option>`).join('');
  return `<div class="abs-c"><b>Catatan ${d}</b><div class="abs-r" style="margin-top:8px"><select id="aS" class="form-select" ${dis}>${opts}</select>
<input id="aP" class="form-input" placeholder="Nama pengganti / No. surat dokter" value="${E(x.pengganti||'')}" ${dis}></div>
<textarea id="aL" class="form-textarea" rows="4" placeholder="Uraian kegiatan / laporan kinerja hari ini" style="width:100%" ${dis}>${E(x.laporan||'')}</textarea>
<div class="abs-r" style="margin-top:8px"><input type="file" id="aF" accept="image/*" capture="environment" ${dis}>${x.foto_data?`<img src="${x.foto_data}" alt="Dokumentasi" style="max-height:90px;border-radius:8px">`:''}</div>
${x.lat?`<small>Lokasi: ${(+x.lat).toFixed(5)}, ${(+x.lng).toFixed(5)}</small><br>`:''}
<div class="abs-r"><button class="btn btn-primary" ${dis} onclick="absSimpan('${d}')">Simpan</button><button class="btn btn-outline" onclick="A_close()">Tutup</button></div></div>`;
}
window.A_close = () => { A.sel = null; redraw(); };
window.absBuka = d => { A.sel = d; redraw(); };
window.absAbsen = async tipe => {
  let lat = null, lng = null;
  try { const p = await new Promise((s,j) => navigator.geolocation.getCurrentPosition(s,j,{timeout:6000,enableHighAccuracy:true})); lat = p.coords.latitude; lng = p.coords.longitude; } catch (e) {}
  const { error } = await sbClient.rpc('abs_absen',{k:A.kid,tipe,plat:lat,plng:lng});
  if (error) return er(error); ok('Absen '+tipe+' tercatat'); redraw();
};
function kecil(f) { return new Promise((res) => { const im = new Image(); im.onload = () => { const s = Math.min(1,640/im.width), c = document.createElement('canvas'); c.width = im.width*s; c.height = im.height*s; c.getContext('2d').drawImage(im,0,0,c.width,c.height); res(c.toDataURL('image/jpeg',.65)); }; im.src = URL.createObjectURL(f); }); }
window.absSimpan = async d => {
  const f = document.getElementById('aF').files[0], old = rec(d);
  const row = {kontrak_id:A.kid,tanggal:d,status:document.getElementById('aS').value,pengganti:document.getElementById('aP').value.trim()||null,laporan:document.getElementById('aL').value.trim()||null};
  row.foto_data = f ? await kecil(f) : (old ? old.foto_data : null);
  if (/^(SP|IP)$/.test(row.status) && !row.pengganti) return er('Nama pengganti wajib diisi');
  const { error } = await sbClient.from('abs_absensi').upsert(row,{onConflict:'kontrak_id,tanggal'});
  if (error) return er(error); ok('Tersimpan'); A.sel = null; redraw();
};
window.absVerif = async (id,v) => { const { error } = await sbClient.from('abs_absensi').update({verif:v}).eq('id',id); error ? er(error) : redraw(); };
window.absPengganti = async (id,v) => { const { error } = await sbClient.from('abs_absensi').update({pengganti_disetujui:v}).eq('id',id); error ? er(error) : redraw(); };
window.absLibur = async d => { const i = A.lib.includes(d); const { error } = i ? await sbClient.from('abs_libur').delete().eq('tanggal',d) : await sbClient.from('abs_libur').insert({tanggal:d,ket:'Libur nasional/cuti bersama'}); error ? er(error) : redraw(); };

/* ---------------- REKAP, ALUR, LAPORAN CETAK ---------------- */
window.renderAbsRekap = () => { boot('absRekap', rekap); return shell('absRekap'); };
window.absAlur = async s => {
  if (s==='submitted' && !confirm('Ajukan rekap bulan ini ke PPTK? Data akan terkunci.')) return;
  const { error } = await sbClient.from('abs_rekap').upsert({kontrak_id:A.kid,periode:A.bln+'-01',status:s},{onConflict:'kontrak_id,periode'});
  error ? er(error) : (ok('Status diperbarui'), redraw());
};
function rekap() {
  const k = K(), p = A.peran, w = wk(), t = A.hit || {}; if (!k) return head();
  const b = (s,l,cond,cls) => `<button class="btn ${cls||'btn-primary'}" ${cond?'':'disabled'} onclick="absAlur('${s}')">${l}</button>`;
  let h = head() + `<div class="abs-c abs-np"><div class="abs-r">${b('submitted','Ajukan ke PPTK',p==='penyedia'&&w==='draft')}${b('verified','Verifikasi (PPTK)',p==='pptk'&&w==='submitted')}${b('approved','Setujui (PPK)',p==='ppk'&&w==='verified')}${b('draft','Kembalikan',(p==='pptk'&&w==='submitted')||(p==='ppk'&&w==='verified'),'btn-outline')}
<button class="btn btn-outline" onclick="window.print()">🖨️ Cetak Laporan</button></div></div>
<div class="abs-c abs-np"><b>Rekap ${A.bln}</b>${w==='approved'?' (snapshot BAPHP)':' (hitung server, sementara)'}<div class="abs-kv" style="margin-top:8px">
<span>Hari Kerja Efektif</span><b>${t.hke}</b><span>Hadir penuh</span><b>${t.hadir}</b><span>Alpa (potong + SP)</span><b>${t.alpa}</b><span>Sakit/Izin tanpa pengganti</span><b>${t.tp}</b>
<span>Sakit/Izin pengganti disetujui PPK</span><b>${t.pg}</b><span>Menit telat diperhitungkan (&gt;${k.tol_menit} mnt)</span><b>${t.late}</b><span>Konversi telat</span><b>${t.kon} hari</b><span>Total hari potongan (HTH)</span><b>${t.hth}</b>
<span>Nilai bulanan maksimal</span><b>${rp(t.nilai)}</b><span>Potongan</span><b>${rp(t.pot)}</b><b style="text-align:left">Bruto dibayar (BAPHP)</b><b>${rp(t.bruto)}</b><span>PPh 21 (50% × ${k.tarif_pph}%${k.punya_npwp?'':' × 120%'})</span><b>${rp(t.pph)}</b><b style="text-align:left">Estimasi bersih</b><b>${rp(t.net)}</b></div>
${t.pend?`<p style="color:#b26a00">${t.pend} hari izin/sakit berpengganti belum disetujui PPK dihitung sebagai potongan sementara.</p>`:''}</div>`;
  let n = 0, ph = '';
  const rows = days().map(d => { const x = rec(d), a = !x && d < today(); if (!x && !a) return ''; n++;
    if (x && x.foto_data) ph += `<figure style="margin:0"><img src="${x.foto_data}" alt=""><figcaption>${dm(d)}</figcaption></figure>`;
    return `<tr><td>${n}</td><td>${dm(d)}/${d.slice(0,4)}</td><td>${HR[new Date(d+'T12:00:00').getDay()]}</td><td>${x&&x.jam_datang?x.jam_datang.slice(0,5):'-'}–${x&&x.jam_pulang?x.jam_pulang.slice(0,5):'-'}</td><td>${E(x?x.laporan:'')||'-'}</td><td>${x?E(ST[x.status]):'Alpa'}</td><td>${x&&x.verif==='ok'?'Sah':''}</td></tr>`; }).join('');
  const sg = (j,nm,nip) => `<div>${j}<br><br><br><br><u>${E(nm)||'(................................)'}</u><br>${nip?'NIP. '+E(nip):'&nbsp;'}</div>`;
  return h + `<div class="abs-c" id="absLap"><h3 style="text-align:center;margin:4px 0">LAPORAN KINERJA HARIAN<br>JASA TENAGA KEBERSIHAN PERORANGAN</h3>
<p>Periode: <b>${A.bln}</b><br>Penyedia: <b>${E(k.nama_penyedia)}</b>${k.nik?' ('+E(k.nik)+')':''}<br>Paket e-Purchasing: ${E(k.no_paket)} | Pesanan/Kontrak: ${E(k.no_pesanan)||'-'}<br>Pekerjaan: ${E(k.nama_paket)}</p>
<div class="abs-sc"><table class="abs-t"><tr><th>No</th><th>Tanggal</th><th>Hari</th><th>Jam</th><th>Uraian kegiatan</th><th>Status</th><th>Verif. PPTK</th></tr>${rows}</table></div>
<p>Ringkasan: HKE ${t.hke} hari; hadir ${t.hadir}; alpa ${t.alpa}; sakit/izin tanpa pengganti ${t.tp}; berpengganti ${t.pg}; telat diperhitungkan ${t.late} menit. Demikian laporan ini dibuat dengan sebenarnya.</p>
<div class="abs-sg">${sg('Penyedia',k.nama_penyedia,'')}${sg('PPTK',k.nama_pptk,k.nip_pptk)}${sg('PPK',k.nama_ppk,k.nip_ppk)}</div>
${ph?`<h4 class="abs-pb" style="text-align:center">Lampiran Dokumentasi</h4><div class="abs-g">${ph}</div>`:''}</div>`;
}

/* ---------------- KONTRAK & AKUN PENYEDIA (PP / Admin) ---------------- */
window.renderAbsKontrak = () => { boot('absKontrak', kontrak); setTimeout(async () => { const r = await sbClient.from('sianggaran_profiles').select('id,username,nama,role,nip').order('nama'); A.prof = r.data || []; const o = document.getElementById('kOpt'); if (o) { const op = (rs) => A.prof.filter(x=>rs.includes(x.role)).map(x=>`<option value="${x.id}">${E(x.nama)} (${E(x.username)})</option>`).join(''); document.getElementById('kPen').innerHTML = op(['penyedia']); document.getElementById('kPptk').innerHTML = op(['input']); document.getElementById('kPpk').innerHTML = op(['kpa']); } }, 400); return shell('absKontrak'); };
function kontrak() {
  const f = (id,l,t,v) => `<label style="flex:1 1 170px;font-size:12px">${l}<input id="${id}" type="${t||'text'}" class="form-input" value="${v==null?'':v}" style="width:100%"></label>`;
  const sel = (id,l) => `<label style="flex:1 1 220px;font-size:12px">${l}<select id="${id}" class="form-select" style="width:100%"></select></label>`;
  return `<div class="abs-c"><b>Kontrak terdaftar</b><div class="abs-sc"><table class="abs-t"><tr><th>Paket e-Purchasing</th><th>Penyedia</th><th>Nilai/bulan</th><th>Masa</th></tr>${A.kon.map(k=>`<tr><td>${E(k.no_paket)}</td><td>${E(k.nama_penyedia)}</td><td>${rp(k.nilai_bulanan)}</td><td>${k.tgl_mulai} s.d. ${k.tgl_selesai}</td></tr>`).join('')||'<tr><td colspan="4">Belum ada.</td></tr>'}</table></div></div>
<div class="abs-c" id="kOpt"><b>Tambah kontrak</b><div class="abs-r" style="margin-top:8px">${f('kPkt','No. Paket e-Purchasing (Inaproc)')}${f('kPsn','No. Surat Pesanan / Kontrak')}${f('kNm','Nama paket pekerjaan','text','Jasa Tenaga Kebersihan')}</div>
<div class="abs-r">${sel('kPen','Penyedia')}${sel('kPptk','PPTK')}${sel('kPpk','PPK')}</div>
<div class="abs-r">${f('kNt','Nilai total (Rp)','number',33000000)}${f('kNb','Nilai bulanan maks. (Rp)','number',2750000)}${f('kMl','Mulai','date','2026-01-01')}${f('kSl','Selesai','date','2026-12-31')}</div>
<div class="abs-r">${f('kTol','Toleransi telat (mnt)','number',15)}${f('kJam','Jam kerja/hari','number',8)}${f('kIn','Jam masuk','time','07:00')}${f('kOut','Jam pulang','time','16:00')}${f('kTr','Tarif Ps.17 (%)','number',5)}
<label style="font-size:12px">NPWP/NIK valid<select id="kNp" class="form-select"><option value="1">Ya</option><option value="0">Tidak (+20%)</option></select></label></div>
<button class="btn btn-primary" onclick="absKontrakSimpan()">Simpan kontrak</button> <small>Verifikasi tarif/DPP PPh 21 dengan Bendahara/KPP.</small></div>
${A.peran==='admin'?`<div class="abs-c"><b>Buat akun penyedia</b><div class="abs-r" style="margin-top:8px">${f('uU','Username')}${f('uN','Nama lengkap')}${f('uK','NIK/NPWP')}${f('uP','Password awal (min. 12)','password')}</div><button class="btn btn-primary" onclick="absAkunBuat()">Buat akun</button></div>`:''}`;
}
window.absKontrakSimpan = async () => {
  const v = i => document.getElementById(i).value, pf = id => A.prof.find(x => x.id === v(id)) || {};
  const pen = pf('kPen'), pt = pf('kPptk'), pk = pf('kPpk'); if (!pen.id || !pt.id || !pk.id || !v('kPkt')) return er('Lengkapi paket, penyedia, PPTK, dan PPK');
  const row = {no_paket:v('kPkt'),no_pesanan:v('kPsn')||null,nama_paket:v('kNm'),penyedia_id:pen.id,pptk_id:pt.id,ppk_id:pk.id,nama_penyedia:pen.nama,nik:pen.nip||null,nama_pptk:pt.nama,nip_pptk:pt.nip,nama_ppk:pk.nama,nip_ppk:pk.nip,
    nilai_total:+v('kNt'),nilai_bulanan:+v('kNb'),tgl_mulai:v('kMl'),tgl_selesai:v('kSl'),tol_menit:+v('kTol'),jam_per_hari:+v('kJam'),jam_masuk:v('kIn'),jam_pulang:v('kOut'),tarif_pph:+v('kTr'),punya_npwp:v('kNp')==='1'};
  if (A.peran==='pp') row.pp_id = STATE.user.id;
  const { error } = await sbClient.from('abs_kontrak').insert(row); error ? er(error) : (ok('Kontrak tersimpan'), redraw());
};
window.absAkunBuat = async () => {
  const v = i => document.getElementById(i).value;
  const { error } = await sbClient.rpc('abs_admin_penyedia',{p:{username:v('uU'),nama:v('uN'),nik:v('uK'),password:v('uP')}});
  if (error) return er(error); ok('Akun penyedia dibuat (wajib ganti password saat login pertama)'); redraw();
};
})();
