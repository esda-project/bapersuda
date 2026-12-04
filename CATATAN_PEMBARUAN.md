# Pembaruan SIANGGARAN — Desember 2026

## Cara pasang (urut)
1. **Supabase → SQL Editor**: jalankan `13_pengaturan_lra.sql` (aman diulang; tidak menyentuh data anggaran/realisasi/kas).
2. **Ganti** `index.html` di repo dengan berkas ini, **tambahkan** `vercel.json` di folder yang sama, lalu commit → Vercel deploy otomatis.
3. Buka aplikasi, tekan **Ctrl+Shift+R** (muat ulang penuh), masuk sebagai admin.
4. Opsional, rutin: jalankan `14_cek_keamanan.sql` (hanya membaca) dan pastikan hasil B, D, E kosong dan tabel di A semuanya `true`.

**Jika ada fitur tidak berjalan setelah deploy**: hapus dulu baris `Content-Security-Policy` di `vercel.json` (atau seluruh berkas), deploy ulang, lalu kabari saya fitur yang terdampak.
Pembatalan total: kembalikan `index.html` lama dari Git (SQL 13 tidak perlu dibatalkan).

## Yang berubah
1. **Tampilan** — tema "kokpit": palet biru-malam/cyan/kuning (cyan = realisasi, kuning = rencana kas), sidebar bercahaya, topbar kaca, tabel dengan sorotan baris; **Dashboard** punya kokpit baru: pengukur busur realisasi vs pagu dengan penanda rencana kas, 4 angka berhitung naik, grafik kumulatif 12 bulan (arahkan kursor atau panah ← → untuk membaca tiap bulan), dan status "di atas/di bawah rencana kas". **Ctrl+K** membuka palet perintah (lompat menu, pindah TA/tahapan). Animasi otomatis mati bila perangkat memilih "kurangi gerakan". Mode terang dan gelap didukung.
2. **LRA — penandatangan**: tombol **✍️ Ubah Penandatangan** (khusus Administrator): nama, jabatan, pangkat/golongan, NIP (divalidasi 18 digit), dan **tanggal mulai berlaku**. LRA otomatis memakai pejabat yang berlaku pada tanggal "Sampai Tanggal", jadi laporan periode lama tetap memuat pejabat lamanya. Ada juga dropdown pilih manual. Berlaku untuk tampilan layar dan cetak PDF LRA, serta cetak Rekap Realisasi dan Rekap Triwulan. Perubahan tercatat di Riwayat Aktivitas. Sebelum diisi, tampilan sama seperti sebelumnya (nama dan NIP bawaan).
3. **Ganti Tahun & Tahapan tanpa logout**: pemilih di topbar. Ganti tahapan = hitung ulang seketika (tanpa kueri). Ganti tahun = muat ulang anggaran, realisasi, kas, nota dinas untuk tahun itu; semua filter menu direset; bila gagal (koneksi putus), tampilan **kembali utuh** ke konteks sebelumnya; permintaan ganda ditolak; formulir terbuka diminta konfirmasi. Dilengkapi pemeriksaan bahwa semua baris memang milik tahun terpilih, dan pemberitahuan bila pagu tahapan belum diisi (angka mengikuti tahapan sebelumnya).
4. **Keamanan**: pustaka CDN dikunci versinya + SRI; kalkulator kas tak lagi memakai `Function()`/eval; keluar otomatis setelah 30 menit tanpa aktivitas (peringatan 60 detik; ubah `IDLE_MS` di skrip bila perlu); header keamanan (CSP, HSTS, anti-iframe, dll.) lewat `vercel.json`; skrip audit `14_cek_keamanan.sql`.

## Koreksi akurasi yang saya temukan (di luar permintaan)
- **LRA kolom "Bln Lalu"/"Bln Ini" bergeser satu hari** di zona WIB (batas bulan lalu terhitung tanggal 29, bukan 30/31). Realisasi tanggal terakhir bulan lalu salah masuk "Bln Ini". Kolom Jumlah dan Sisa tidak terpengaruh. Sudah diperbaiki (dua tempat).
- Tanggal bawaan LRA memakai jam UTC (pukul 00–07 WIB menampilkan kemarin) → kini memakai tanggal lokal; dan untuk TA selain tahun berjalan bawaannya 31 Des (tahun lampau) / 31 Jan (tahun depan); tanggal dibatasi ke dalam tahun anggaran.
- Widget Anggaran Kas di dashboard menentukan "triwulan berjalan" dari tanggal hari ini; kini mengikuti tahun anggaran yang dipilih.

## Perbaikan kontras mode gelap (revisi 2)
Penyebab teks tak terbaca: banyak warna di kode ditulis tetap (hardcoded) sehingga tidak ikut berubah saat mode gelap, misalnya teks biru/kuning/abu tua di atas latar gelap, dan baris grup menu Kinerja yang berlatar putih kebiruan padahal teksnya ikut tema (terang-di-atas-terang, kontras 1,0:1).
Yang dilakukan: baris Kinerja dan baris pratinjau Import kini memakai latar mengikuti tema; 33 warna teks tetap dipetakan ke versi lebih terang khusus mode gelap (semua >= 5:1); teks grafik SVG, lencana, sidebar, dan tombol aktif disesuaikan. Pasangan teks gelap di atas latar pastel yang memang serasi (kotak peringatan hijau/kuning/merah) sengaja tidak diubah.
Diukur dengan browser sungguhan (Chromium): sebelum 59 teks berkontras rendah (di bawah 4,5:1), sesudah 0, pada semua menu, semua tahapan, semua jendela dialog, dan setelah mengklik tab/filter; juga di lebar HP 390px. Mode terang tidak memburuk (temuan 19 menjadi 15). Pencetakan memakai halaman putih terpisah sehingga tidak terpengaruh.
Catatan: mode terang masih punya beberapa teks hijau/kuning di atas putih sekitar 3:1 yang sudah ada sejak versi lama; belum saya ubah karena permintaan ini khusus mode gelap.

## Yang perlu Anda ketahui
- Saya mengujinya dengan simulasi browser + database palsu (80 pemeriksaan lulus, termasuk perbandingan 12 menu dengan versi lama; 1 pemeriksaan pembanding LRA hanya "gagal" karena targetnya terlalu sempit — saya cek manual: selisihnya memang hanya baris A.1 dan baris TOTAL pada kolom Bln Lalu/Bln Ini). **Belum** dilihat di browser sungguhan: periksa tampilan visual, terutama di HP, dan coba cetak LRA sekali.
- Keamanan sebenarnya ada di **RLS Supabase**, bukan di kode halaman. Jalankan `14_cek_keamanan.sql` secara berkala.
- Di Supabase → Authentication, periksa panjang minimal password dan batas laju (rate limit) login; fitur yang tersedia bergantung paket.
- Ubah TA lain mengikuti daftar di layar login (2025–2030).
- `Pangkat` untuk Nota Dinas (dropdown KPA/PPK) tidak diubah; fitur ini khusus laporan LRA dan rekap.
