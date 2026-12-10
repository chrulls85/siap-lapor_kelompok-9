# 📢 SIAP LAPOR – Sistem Pengaduan Masyarakat

**Siap Lapor** merupakan aplikasi berbasis digital yang dirancang untuk memudahkan masyarakat dalam menyampaikan pengaduan kepada dinas terkait. Aplikasi ini membantu masyarakat membuat laporan, memantau perkembangan penanganan pengaduan, serta membantu admin dinas mengelola dan menindaklanjuti laporan yang masuk.

<div align="center">


https://github.com/user-attachments/assets/72a79b91-b003-4ea8-967e-5a3109dc9f74


</div>

---

## 📌 Permasalahan & Solusi

**Permasalahan:**
- Masyarakat kesulitan menyampaikan pengaduan kepada dinas terkait.
- Kurangnya transparansi dalam proses penanganan laporan.
- Masyarakat kesulitan mengetahui perkembangan laporan yang telah dikirimkan.
- Admin kesulitan memantau laporan yang masuk dan menentukan prioritas penanganan.

**Solusi:**

Mengembangkan aplikasi Siap Lapor sebagai sarana pengaduan digital yang menyediakan pembuatan laporan (lengkap dengan titik lokasi GPS dan foto bukti), pemantauan status laporan secara langsung, serta dasbor admin untuk memeriksa dan memperbarui status penanganan.

---

## ✨ Fitur Aplikasi

### 👤 Masyarakat
- Registrasi akun dengan validasi data (nama, email, nomor ponsel, alamat, kata sandi).
- Login dan autentikasi pengguna (Firebase Authentication).
- Lupa kata sandi melalui tautan reset yang dikirim ke email.
- Beranda: sapaan, ringkasan jumlah laporan (total, diproses, selesai), pilihan kategori, dan pembaruan terbaru.
- Membuat pengaduan: judul, kategori, tanggal kejadian, lokasi, dan isi pengaduan.
- Pengisian lokasi otomatis menggunakan **GPS** (lokasi saat ini), atau memakai alamat profil, atau diketik manual.
- **Lampiran foto bukti**: hingga 3 foto (JPG, PNG, atau WEBP, maksimal 5 MB per foto) dari kamera atau galeri.
- Opsi menyamarkan identitas pelapor.
- Halaman Laporan Saya: pencarian, filter status, pengurutan, dan detail laporan beserta foto, petugas yang menangani, dan catatan tindak lanjut.
- Profil pengguna: biodata, edit profil, verifikasi email, dan keluar akun.
- Verifikasi dua langkah (kode 6 digit dari aplikasi autentikator).
- Pusat bantuan.

### 🏢 Admin Dinas
- Dasbor admin: ringkasan laporan (bulan ini / semua waktu), persentase laporan terselesaikan, dan prioritas tindak lanjut.
- Daftar seluruh laporan masuk dengan pencarian dan filter status.
- Preview laporan lengkap: data pelapor (nama, email, nomor ponsel), waktu kirim, tanggal kejadian, lokasi, titik GPS dengan tautan Google Maps, foto bukti (dapat diperbesar), serta isi pengaduan.
- Pembaruan status laporan (Menunggu, Diproses, Selesai) disertai catatan untuk pelapor.
- Pencatatan nama admin yang menangani dan waktu pembaruan terakhir.
- Manajemen data petugas lapangan (instansi, wilayah tugas, kapasitas, dan status).
- Penugasan petugas pada laporan: daftar petugas diurutkan berdasarkan kecocokan wilayah, kategori, dan beban kerja. Jumlah laporan aktif dan status petugas diperbarui otomatis.
- Profil admin dan verifikasi dua langkah.

### 🔐 Pembedaan Peran (Role)
Peran disimpan pada field `role` di dokumen `users/{uid}` pada Firestore:

| Role | Tampilan | Hak akses |
|---|---|---|
| `warga` (otomatis saat registrasi) | Beranda warga | Membuat dan melihat laporan serta foto miliknya sendiri |
| `admin` | Dasbor admin | Melihat semua laporan dan foto, serta mengubah status dan catatannya |

Peran hanya dapat diubah melalui Firebase Console, bukan dari aplikasi. Hak akses data dikunci oleh `firestore.rules`, dan hak akses foto dikunci oleh `storage.rules`.

---

## 🛠️ Teknologi yang Digunakan

- **Flutter** – Pengembangan antarmuka aplikasi.
- **Dart** – Bahasa pemrograman aplikasi.
- **Firebase Authentication** – Registrasi, login, reset kata sandi, verifikasi email, dan verifikasi dua langkah.
- **Cloud Firestore** – Penyimpanan data pengguna, laporan, dan petugas, dengan aturan keamanan berbasis peran.
- **Firebase Storage** – Penyimpanan foto bukti pengaduan, dengan aturan keamanan berbasis peran.
- **Geolocator** – Membaca lokasi GPS perangkat.
- **OpenStreetMap Nominatim** – Mengubah koordinat GPS menjadi alamat.
- **image_picker** – Memilih foto dari kamera atau galeri.
- **qr_flutter, url_launcher, http** – Kode QR autentikator, membuka Google Maps/telepon/WhatsApp, dan permintaan jaringan.
- **Git & GitHub** – Pengelolaan versi dan kolaborasi project.

---

## 📱 Progress Pengembangan

| Fitur | Status |
|---|---|
| UI dan autentikasi Login | ✅ Selesai |
| UI dan validasi Registrasi | ✅ Selesai |
| Lupa kata sandi (Firebase) | ✅ Selesai |
| Integrasi Firebase Authentication | ✅ Selesai |
| Pemisahan tampilan warga dan admin (role) | ✅ Selesai |
| UI Beranda warga | ✅ Selesai |
| Form Pengaduan | ✅ Selesai |
| Penyimpanan Data Laporan (Firestore) | ✅ Selesai |
| UI Halaman Laporan Saya | ✅ Selesai |
| Pelacakan Status Laporan | ✅ Selesai |
| UI Profil dan Edit Profil | ✅ Selesai |
| Pusat Bantuan | ✅ Selesai |
| Dasbor Admin | ✅ Selesai |
| Daftar dan Preview Laporan Admin | ✅ Selesai |
| Pembaruan Status oleh Admin | ✅ Selesai |
| Manajemen Petugas | ✅ Selesai |
| Aturan Keamanan Firestore | ✅ Selesai |
| Lokasi GPS pada Pengaduan | ✅ Selesai |
| Verifikasi Dua Langkah | ✅ Selesai (memerlukan Identity Platform) |
| Lampiran Foto Bukti (Firebase Storage) | ✅ Selesai (memerlukan paket Blaze) |
| Aturan Keamanan Storage | ✅ Selesai |
| Penugasan Petugas ke Laporan | ✅ Selesai |

---

## 🔄 Alur Sistem

**Masyarakat**
1. Masyarakat membuka aplikasi Siap Lapor.
2. Pengguna melakukan registrasi atau login (dan memasukkan kode 2 langkah jika diaktifkan).
3. Pengguna masuk ke halaman beranda.
4. Pengguna memilih kategori atau menu Buat aduan.
5. Pengguna mengisi form pengaduan, dapat memakai lokasi GPS saat ini dan melampirkan foto bukti.
6. Pengguna mengirimkan laporan; foto diunggah dan status awal laporan adalah **Menunggu**.
7. Pengguna memantau status dan catatan tindak lanjut di menu Laporan.

**Admin**
1. Admin login; aplikasi otomatis menampilkan dasbor admin.
2. Admin memantau ringkasan dan laporan yang menunggu paling lama.
3. Admin membuka preview laporan, memeriksa data pelapor, waktu, lokasi, dan foto bukti.
4. Admin menugaskan petugas yang sesuai; status laporan otomatis menjadi **Diproses**.
5. Setelah penanganan, admin mengubah status menjadi **Selesai** dan menulis catatan untuk pelapor; beban kerja petugas berkurang otomatis.
6. Seluruh perubahan langsung terlihat oleh pelapor.

---

## 🗄️ Struktur Data

**Firestore**

- **`users/{uid}`** – `nama`, `email`, `telepon`, `alamat`, `role`, `createdAt` (opsional: `nik`, `tanggalLahir`)
- **`reports/{id}`** – `userId`, `nomor`, `title`, `kategori`, `lokasi`, `tanggalKejadian`, `description`, `anonim`, `status`, `catatan`, `createdAt`, data pelapor (`pelaporNama`, `pelaporTelepon`, `pelaporEmail`), titik GPS (`koordinat`, `akurasi`), daftar foto (`lampiran`), petugas penanggung jawab (`petugasId`, `petugasNama`, `petugasInstansi`, `petugasKode`), dan jejak penanganan (`updatedAt`, `handledBy`, `handledByNama`)
- **`petugas/{id}`** – `nama`, `instansi`, `wilayah`, `kode`, `status`, `kapasitas`, `laporanAktif` (hanya dapat dikelola admin)

**Firebase Storage**

- **`reports/{uid pelapor}/{id laporan}/{nomor}_{nama file}`** – foto bukti. Dapat dilihat oleh pelapor dan admin. Hanya pelapor yang dapat mengunggah, dan foto tidak dapat diubah atau dihapus dari aplikasi.

---

## ▶️ Cara Menjalankan

1. Clone repository, lalu jalankan `flutter pub get`.
2. Buat project Firebase, aktifkan **Authentication (Email/Password)** dan **Cloud Firestore**.
3. Aktifkan **Storage** (Build → Storage → Get started). Storage memerlukan paket **Blaze**.
4. Hubungkan aplikasi ke Firebase dengan `flutterfire configure` (menghasilkan `lib/firebase_options.dart`).
5. Salin isi `firestore.rules` ke Firebase Console → Firestore → Rules, lalu **Publish**. Lakukan hal yang sama untuk `storage.rules` di Storage → Rules.
6. Jalankan aplikasi: `flutter run -d chrome`.

**Menjadikan sebuah akun admin:** daftar dahulu lewat aplikasi, lalu di Firebase Console buka Firestore → koleksi `users` → dokumen dengan UID akun tersebut, dan ubah field `role` dari `warga` menjadi `admin`.

**Verifikasi dua langkah** memerlukan upgrade Firebase Authentication ke Identity Platform (paket Blaze) dan pengaktifan TOTP pada project.

---

## 🚧 Rencana Pengembangan Selanjutnya

- Akun dan tampilan khusus petugas lapangan.
- Dukungan lampiran dokumen PDF.
- Halaman Syarat & Ketentuan serta Kebijakan Privasi.
- Nomor laporan berurutan dan pembagian halaman (pagination) pada daftar laporan admin.

---

## 👨‍💻 Pengembangan Project

Project ini dikembangkan secara berkelompok sebagai bagian dari kegiatan perkuliahan.

Repository dikelola menggunakan GitHub untuk mendukung kolaborasi, pembaruan kode, dan pengembangan fitur aplikasi secara bertahap.
