class ChangelogItem {
  final String version;
  final String date;
  final String title;
  final bool isCurrent;
  final List<String> features;
  final List<String> improvements;

  const ChangelogItem({
    required this.version,
    required this.date,
    required this.title,
    this.isCurrent = false,
    required this.features,
    required this.improvements,
  });
}

class ChangelogData {
  static const String currentVersion = '2.0.12';

  static ChangelogItem? getRelease(String tagOrVersion) {
    final clean =
        tagOrVersion.replaceAll(RegExp(r'^[vV]'), '').split('+').first.trim();
    for (final item in history) {
      if (item.version == clean) return item;
    }
    return null;
  }

  static const List<ChangelogItem> history = [
    ChangelogItem(
      version: '2.0.12',
      date: '29 Desember 2026',
      title: 'Streak Pencatatan Interaktif, Native Alarm Pengingat, & Normalisasi UTC Cloud',
      isCurrent: true,
      features: [
        'Halaman & Tombol Streak Pencatatan di Beranda: pantau api streak animasi Lottie, rekor terbaik, tanggal mulai, kalender mingguan, dan target milestone 7/14/30 hari.',
        'Native Android AlarmManager (DailyReminderReceiver): pengingat transaksi harian lebih andal di background serta otomatis terjadwal ulang saat boot, update app, atau ubah zona waktu.',
      ],
      improvements: [
        'Normalisasi timestamp transaksi ke UTC saat unggah ke Supabase dan kembali ke waktu lokal saat pull cloud agar lintas zona waktu tetap akurat.',
        'Perhitungan streak pencatatan memakai kunci tanggal UTC sehingga bebas pergeseran DST.',
        'Antrean sinkronisasi jadwal pengingat harian (replaceDailyReminders) dan pembersihan alarm legacy.',
        'Fitur Kosongkan Riwayat Transaksi kini ikut menghapus transaksi, mereset saldo dompet ke nol, dan mengosongkan status lunas tagihan di Supabase (dengan dukungan antrean offline) sambil mempertahankan profil, kategori, daftar dompet, dan budget.',
      ],
    ),
    ChangelogItem(
      version: '2.0.11',
      date: '26 November 2026',
      title: 'Halaman Detail Dompet, Konsistensi FAB, & Perbaikan Pengingat Harian/Tagihan',
      isCurrent: false,
      features: [
        'Halaman baru Detail Dompet: ketuk dompet manapun untuk melihat info saldo, total pemasukan & pengeluaran dompet, filter transaksi, dan seluruh riwayat transaksi dompet tersebut.',
        'Floating Action Button (+) seragam di pojok kanan bawah untuk menu Dompet, Tagihan, dan Budget.',
        'Penjadwalan alarm OS H-1 & Hari H (09:00 WIB) untuk tagihan rutin serta rollback transaksi otomatis saat status lunas dibatalkan.',
      ],
      improvements: [
        'Auto-rekonsiliasi saldo dompet dari riwayat transaksi + sinkronisasi berurutan ke cloud agar saldo dompet tidak pernah selisih.',
        'Pembaruan desain ikon Tagihan (filled rounded), card list tagihan, dan bottom sheet aksi tagihan.',
        'Perbaikan pengingat transaksi harian: bebas notifikasi dobel, deteksi zona waktu lokal dinamis, dan mengabaikan transaksi sistem Saldo Awal/Penyesuaian Saldo.',
      ],
    ),
    ChangelogItem(
      version: '2.0.10',
      date: '24 November 2026',
      title: 'Sinkronisasi Cloud Realtime & Pemulihan Otomatis Kategori Kustom',
      isCurrent: false,
      features: [
        'Sinkronisasi cloud realtime untuk kategori kustom: pembuatan, ubah, dan hapus kategori langsung tersimpan ke akun cloud sehingga tidak hilang di hari berikutnya.',
        'Mekanisme Self-Healing kategori: kategori kustom dari riwayat transaksi lama otomatis dipulihkan jika sempat terhapus saat sinkronisasi.',
        'Sinkronisasi cloud realtime untuk Tagihan & Langganan Rutin (Subscriptions), perubahan limit Anggaran (Budget), serta pembaruan Profil.',
      ],
      improvements: [
        'Proteksi Intelligent Merge pada snapshot cloud agar data lokal terbaru (kategori kustom, tagihan rutin, dan status lunas) tidak tertimpa data cloud lama.',
        'Pemetaan ID kategori yang lebih presisi saat mencatat transaksi baru.',
      ],
    ),
    ChangelogItem(
      version: '2.0.9',
      date: '20 November 2026',
      title: 'Fitur Tagihan & Langganan Rutin (Subscriptions) & Smart Reminder',
      isCurrent: false,
      features: [
        'Fitur Tagihan & Layanan Langganan Rutin: catat komitmen pengeluaran berulang (Bulanan, Mingguan, Tahunan) lengkap dengan preset populer Indonesia (Netflix, Spotify, WiFi, PLN, BPJS, Kos, iCloud, ChatGPT Plus, Gym).',
        'Bayar tagihan 1-tap: otomatis potong saldo dompet pilihan, catat mutasi pengeluaran, dan tandai lunas pada periode berjalan.',
        'Pengingat jatuh tempo tagihan otomatis (H-1 & Hari H) serta status jatuh tempo cerdas.',
        'Pengingat transaksi harian cerdas: alarm OS dan kartu Beranda otomatis tidak akan muncul jika pada hari tersebut pengguna sudah mencatat transaksi.',
        'Sinkronisasi filter bulan Laporan Keuangan: breakdown kategori dan jumlah mutasi 100% konsisten dengan periode bulan yang dipilih.',
      ],
      improvements: [
        'Ikon baru menu Tagihan berdesain solid filled shape seirama dengan Dompet, Budget, dan Analisis.',
        'Penyempurnaan ergonomi tombol formulir tagihan dengan tinggi standar 52px yang nyaman disentuh.',
        'Fitur Split Bill tetap dipertahankan aman di codebase.',
      ],
    ),
    ChangelogItem(
      version: '2.0.8',
      date: '16 November 2026',
      title: 'Enkripsi Client-Side (Zero-Knowledge) & Kalender Mutasi Harian',
      isCurrent: false,
      features: [
        'Enkripsi data transaksi (judul, nominal, catatan) menggunakan AES-256-CBC sebelum dikirim ke cloud Supabase tanpa meminta PIN pengguna.',
        'Riwayat mutasi harian kalender: ketuk tanggal berapapun di kalender Beranda untuk membuka detail transaksi hari tersebut.',
        'Pembersihan skema database: menghapus kolom gender dari tabel profil.',
      ],
      improvements: [
        'Tata letak bottom sheet mutasi harian anti-slop: metrik simetris 50/50, tanpa double padding, dan label mutasi di atas kartu.',
        'Backward-compatibility penuh untuk pembacaan nominal angka legacy di cloud.',
        'Optimasi biner APK rilis terkompresi (~41 MB ARM64 / ~35 MB ARMv7).',
      ],
    ),
    ChangelogItem(
      version: '2.0.7',
      date: '15 November 2026',
      title: 'Akumulasi Anggaran Kategori & Kustomisasi Siklus Reset',
      isCurrent: false,
      features: [
        'Total anggaran bulanan kini merupakan akumulasi otomatis dari seluruh kategori aktif (Envelope Budgeting).',
        'Kustomisasi tanggal reset anggaran bulanan (1–31) di Profil & Pengaturan dengan preset cepat (Awal Bulan, Tanggal Gajian, Akhir Bulan).',
        'Fitur Streak Pencatatan Finansial di Profil untuk melacak konsistensi pencatatan harian.',
      ],
      improvements: [
        'Redesain anti-slop kartu rincian anggaran: tata letak responsif bertingkat yang kokoh untuk nominal puluhan juta hingga miliaran.',
        'Eliminasi tombol edit langsung pada kartu anggaran; opsi ubah dan hapus budget kategori dialihkan bersih ke menu titik tiga.',
        'Perbaikan grafik batang harian pada rincian anggaran agar menempel presisi di garis baseline 0.',
        'Pembersihan modal reset siklus anggaran menjadi grid kalender 7 kolom ringkas tanpa scroll.',
      ],
    ),
    ChangelogItem(
      version: '2.0.6',
      date: '15 November 2026',
      title: 'Sinkronisasi Real-Time Saldo Dompet & Rekonsiliasi Otomatis',
      isCurrent: false,
      features: [
        'Sinkronisasi real-time saldo dompet langsung ke database cloud Supabase pada setiap transaksi baru, ubah, atau hapus.',
        'Pemulihan mandiri otomatis (Self-Healing) yang menghitung dan memulihkan saldo dompet yang sempat reset menjadi Rp 0 dari riwayat transaksi.',
      ],
      improvements: [
        'Proteksi saldo dompet lokal agar tidak tertimpa snapshot cloud kosong saat aplikasi dibuka atau saat pull-to-refresh.',
        'Layar pemuatan (loading screen) informatif saat masuk dan menyinkronkan akun Google.',
        'Optimalisasi tombol aksi ringkasan OCR agar teks tetap satu baris rapi di berbagai ukuran layar ponsel.',
        'Default tipe dompet baru otomatis memilih Tunai (Cash) untuk mencegah opsi kosong.',
      ],
    ),
    ChangelogItem(
      version: '2.0.5',
      date: '14 November 2026',
      title: 'Pemulihan Stabilitas Android',
      isCurrent: false,
      features: [
        'Pembaruan aplikasi menggunakan APK universal yang diuji langsung sebelum diterbitkan.',
      ],
      improvements: [
        'Menonaktifkan pemangkasan kode Android pada rilis untuk mencegah aplikasi berhenti saat dibuka.',
        'Pemeriksaan versi terbaru tetap berjalan otomatis saat aplikasi dibuka.',
      ],
    ),
    ChangelogItem(
      version: '2.0.4',
      date: '13 November 2026',
      title: 'Pembaruan Android Lebih Aman',
      isCurrent: false,
      features: [
        'Pembaruan Android kini diterbitkan melalui rilis resmi dengan kunci aplikasi yang konsisten.',
      ],
      improvements: [
        'Mencegah paket pembaruan dari build validasi terdeteksi sebagai rilis aplikasi.',
        'Distribusi APK difokuskan untuk perangkat Android modern 64-bit.',
      ],
    ),
    ChangelogItem(
      version: '2.0.3',
      date: '13 November 2026',
      title: 'Optimalisasi Tampilan & Pembaruan Sistem',
      isCurrent: false,
      features: [
        'Penyempurnaan tombol pembaruan menjadi lebih rapi dan responsif dalam satu baris.',
        'Catatan pembaruan otomatis menggunakan bahasa pengguna yang jelas tanpa tautan teknis.',
      ],
      improvements: [
        'Pembaruan performa dan efisiensi aplikasi yang lebih optimal.',
        'Peningkatan stabilitas pencatatan transaksi dan konsumsi memori.',
      ],
    ),
    ChangelogItem(
      version: '2.0.2',
      date: '13 November 2026',
      title: 'Peningkatan Stabilitas Rilis Otomatis',
      isCurrent: false,
      features: [
        'Pembaruan aplikasi diterbitkan langsung melalui otomatisasi rilis resmi yang aman.',
      ],
      improvements: [
        'Validasi versi rilis dan signing key produksi mencegah APK pembaruan yang tidak kompatibel.',
        'Peningkatan konsistensi deteksi versi terbaru di dalam aplikasi.',
      ],
    ),
    ChangelogItem(
      version: '2.0.0',
      date: '13 November 2026',
      title: 'Sinkronisasi Cloud, Auth Gate, & Manajemen Akun',
      isCurrent: false,
      features: [
        'Integrasi Cloud Supabase: Masuk dengan Google, Email & Password, dan sinkronisasi data transaksi dua arah otomatis.',
        'Mode Tamu 100% Offline: Pengguna dapat langsung menggunakan aplikasi secara lokal tanpa login dan tanpa internet.',
        'Auth Gate Onboarding Terfokus: Layar login mandiri sebelum rangkaian setup Data Diri, Tema, Dompet, dan Kategori.',
        'Fitur Lupa Kata Sandi & Ganti Kata Sandi pada form login dan profil pengguna terhubung cloud.',
        'Fitur Hapus Akun Yotro di Zona Bahaya dengan penghapusan permanen data cloud dan reset memori lokal.',
        'In-App OTA Updater: Deteksi dan pasang pembaruan APK langsung di dalam aplikasi.',
      ],
      improvements: [
        'Pembersihan branding antarmuka: Tanpa teks teknis, private cloud sync, zero slop.',
        'Kompensasi layout keyboard virtual dan scrollable onboarding setup.',
        'Validasi password minimum 6 karakter dan konfirmasi kecocokan sandi.',
      ],
    ),
    ChangelogItem(
      version: '1.0.6',
      date: '8 November 2026',
      title: 'Atmospheric Glow, OCR On-Device, & Voice Input',
      isCurrent: false,
      features: [
        'Atmospheric Sapphire Radial Glow di Beranda, Riwayat, Laporan, dan Profil.',
        'OCR Struk Belanja 100% On-Device & Offline via Google ML Kit.',
        'Visualizer Input Suara Circular Spectrum pada layar penuh.',
        'Redesain Analisis Keuangan: Half Circular Gauge, Kurva Alur Kas, dan Donut Chart.',
      ],
      improvements: [
        'Format desimal rapi (k, jt, M) pada display angka besar.',
        'Dukungan filter multi-transaksi dan reset filter cepat.',
      ],
    ),
    ChangelogItem(
      version: '1.0.5',
      date: '2 November 2026',
      title: 'Split Bill, Filter Bulanan, & Scooped Dock Cutout',
      isCurrent: false,
      features: [
        'Fitur Advanced Split Bill: Bagi Rata, Bagi Kustom, dan Per Item.',
        'Filter Bulanan interaktif dengan grid 12 bulan di Beranda dan Laporan.',
        'Fixed Bottom Dock Bar dengan Scooped Cradle Cutout & Floating FAB.',
        'Dual Theme Mode: Dark Slate Matte dan Monochrome Neutral Light Mode.',
      ],
      improvements: [
        'Sinkronisasi otomatis mutasi saat ubah saldo dompet.',
        'Komponen TransactionTile seragam dengan avatar kategori representatif.',
      ],
    ),
    ChangelogItem(
      version: '1.0.0',
      date: '25 Oktober 2026',
      title: 'Rilis Perdana Yotro Money Tracker',
      isCurrent: false,
      features: [
        'Pencatatan Pemasukan, Pengeluaran, dan Transfer Antar-Dompet.',
        'Multi-Wallet (Dompet Bank, E-Wallet, Tunai, Tabungan).',
        'Anggaran Bulanan (Budget) per Kategori dengan threshold peringatan 80% dan 100%.',
        'Ekspor & Impor Cadangan Data lokal format JSON.',
      ],
      improvements: [
        'Desain anti-slop dark matte palette (#0C131D, #131A26).',
        '100% offline-first architecture.',
      ],
    ),
  ];
}
