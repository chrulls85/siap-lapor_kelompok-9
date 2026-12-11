import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../models/attachment.dart';
import '../models/petugas.dart';
import '../models/report.dart';

class ReportException implements Exception {
  final String message;
  const ReportException(this.message);

  @override
  String toString() => message;
}

class ReportService {
  ReportService._();
  static final ReportService instance = ReportService._();

  CollectionReference<Map<String, dynamic>> get _col =>
      FirebaseFirestore.instance.collection('reports');

  /// Laporan milik satu pengguna, terbaru di atas, diperbarui otomatis.
  ///
  /// Diurutkan di aplikasi (bukan di Firestore) supaya tidak perlu membuat
  /// composite index di Firebase Console.
  Stream<List<Report>> watchMyReports(String uid) {
    return _col.where('userId', isEqualTo: uid).snapshots().map((snap) {
      final list = snap.docs.map(Report.fromDoc).toList();
      list.sort((a, b) {
        final ta = a.createdAt ?? DateTime.now();
        final tb = b.createdAt ?? DateTime.now();
        return tb.compareTo(ta);
      });
      return list;
    });
  }

  /// Nama file aman untuk path Storage.
  String _safeName(String name) {
    final cleaned = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return cleaned.length > 60 ? cleaned.substring(cleaned.length - 60) : cleaned;
  }

  /// SEMUA laporan (khusus admin; aturan Firestore menolak untuk warga).
  /// Dibatasi 200 terbaru; nanti bisa dibuat per halaman.
  Stream<List<Report>> watchAllReports() {
    return _col
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots()
        .map((snap) => snap.docs.map(Report.fromDoc).toList());
  }

  CollectionReference<Map<String, dynamic>> get _petugas =>
      FirebaseFirestore.instance.collection('petugas');

  /// Satu laporan (dibaca sekali), mis. untuk menyegarkan halaman detail admin.
  Future<Report?> fetchReport(String id) async {
    final snap = await _col.doc(id).get();
    return snap.exists ? Report.fromDoc(snap) : null;
  }

  /// Laporan yang sedang ditangani seorang petugas (belum selesai), terbaru di atas.
  Stream<List<Report>> watchActiveByPetugas(String petugasId) {
    return _col.where('petugasId', isEqualTo: petugasId).snapshots().map((snap) {
      final list = snap.docs
          .map(Report.fromDoc)
          .where((r) => r.status != ReportStatus.selesai)
          .toList();
      list.sort((a, b) {
        final ta = a.createdAt ?? DateTime.now();
        final tb = b.createdAt ?? DateTime.now();
        return tb.compareTo(ta);
      });
      return list;
    });
  }

  /// Menghitung ulang beban kerja petugas setelah bertambah/berkurang [delta] laporan.
  /// Status otomatis: ada laporan aktif -> "menangani", kosong -> "tersedia".
  /// Petugas yang ditandai "tidak aktif" tidak diubah statusnya.
  Map<String, dynamic> _loadUpdate(Map<String, dynamic> p, int delta) {
    final current = (p['laporanAktif'] as num?)?.toInt() ?? 0;
    final next = (current + delta) < 0 ? 0 : current + delta;
    final st = PetugasStatus.fromName(p['status'] as String?);
    return {
      'laporanAktif': next,
      if (next > 0 && st == PetugasStatus.tersedia) 'status': PetugasStatus.menangani.name,
      if (next == 0 && st == PetugasStatus.menangani) 'status': PetugasStatus.tersedia.name,
    };
  }

  ReportException _mapError(FirebaseException e) {
    if (e.plugin == 'firebase_storage') {
      if (e.code == 'unauthorized') {
        return const ReportException(
          'Unggah foto ditolak. Pastikan akun ini admin dan storage.rules terbaru sudah di-Publish.',
        );
      }
      return ReportException('Gagal mengunggah foto (${e.code}). Coba lagi.');
    }
    switch (e.code) {
      case 'permission-denied':
        return const ReportException(
          'Ditolak: akun ini bukan admin atau firestore.rules belum di-Publish.',
        );
      case 'unavailable':
      case 'deadline-exceeded':
        return const ReportException('Koneksi bermasalah. Coba lagi sebentar.');
      default:
        return ReportException('Gagal menyimpan (${e.code}). Coba lagi.');
    }
  }

  /// Admin mengubah status dan catatan sebuah laporan.
  /// Jika laporan punya petugas, beban kerja petugas ikut disesuaikan
  /// (selesai -> berkurang, dibuka lagi -> bertambah).
  Future<void> updateStatus({
    required String id,
    required ReportStatus status,
    required String catatan,
    required String adminUid,
    required String adminNama,
    // Foto tindak lanjut (opsional): ditambahkan ke daftar foto laporan.
    List<PickedAttachment> foto = const [],
    void Function(int selesai, int total)? onProgress,
  }) async {
    try {
      // 1) Unggah foto dulu: tindak/{idLaporan}/{n}_{waktu}_{nama}
      final diunggah = <ReportAttachment>[];
      final ts = DateTime.now().millisecondsSinceEpoch;
      for (var i = 0; i < foto.length; i++) {
        onProgress?.call(i, foto.length);
        final f = foto[i];
        final path = 'tindak/$id/${i + 1}_${ts}_${_safeName(f.name)}';
        await FirebaseStorage.instance
            .ref(path)
            .putData(f.bytes, SettableMetadata(contentType: f.contentType))
            .timeout(const Duration(seconds: 60));
        diunggah.add(ReportAttachment(
          path: path,
          nama: f.name,
          ukuran: f.size,
          tipe: f.contentType,
          waktu: DateTime.now(),
          oleh: adminNama,
        ));
      }
      onProgress?.call(foto.length, foto.length);

      // 2) Perbarui laporan (dan beban kerja petugas) dalam satu transaksi
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final rRef = _col.doc(id);
        final rSnap = await tx.get(rRef);
        if (!rSnap.exists) throw const ReportException('Laporan tidak ditemukan.');
        final r = rSnap.data()!;

        final lama = ReportStatus.fromName(r['status'] as String?);
        final pid = r['petugasId'] as String?;
        var delta = 0;
        DocumentSnapshot<Map<String, dynamic>>? pSnap;
        if (pid != null && pid.isNotEmpty) {
          final dulunyaAktif = lama != ReportStatus.selesai;
          final sekarangAktif = status != ReportStatus.selesai;
          if (dulunyaAktif && !sekarangAktif) delta = -1;
          if (!dulunyaAktif && sekarangAktif) delta = 1;
          if (delta != 0) pSnap = await tx.get(_petugas.doc(pid));
        }

        tx.update(rRef, {
          'status': status.name,
          'catatan': catatan.trim(),
          'updatedAt': FieldValue.serverTimestamp(),
          'handledBy': adminUid,
          'handledByNama': adminNama,
          if (diunggah.isNotEmpty)
            'lampiranTindak': FieldValue.arrayUnion(diunggah.map((a) => a.toMap()).toList()),
        });
        if (pSnap != null && pSnap.exists) {
          tx.update(pSnap.reference, _loadUpdate(pSnap.data()!, delta));
        }
      });
    } on ReportException {
      rethrow;
    } on FirebaseException catch (e) {
      throw _mapError(e);
    } on TimeoutException {
      throw const ReportException('Koneksi lambat. Coba lagi sebentar.');
    }
  }

  /// Menugaskan (atau mengganti) petugas pada sebuah laporan.
  /// Semua perubahan terjadi dalam satu transaksi: laporan, petugas baru,
  /// dan petugas lama, sehingga angka "laporan aktif" selalu konsisten.
  Future<void> assignPetugas({
    required String reportId,
    required Petugas petugas,
    required String adminUid,
    required String adminNama,
  }) async {
    try {
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final rRef = _col.doc(reportId);
        final pRef = _petugas.doc(petugas.id);

        // Semua pembacaan harus sebelum penulisan.
        final rSnap = await tx.get(rRef);
        final pSnap = await tx.get(pRef);
        if (!rSnap.exists) throw const ReportException('Laporan tidak ditemukan.');
        if (!pSnap.exists) throw const ReportException('Data petugas tidak ditemukan.');
        final r = rSnap.data()!;
        final p = pSnap.data()!;

        final status = ReportStatus.fromName(r['status'] as String?);
        if (status == ReportStatus.selesai) {
          throw const ReportException('Laporan yang sudah selesai tidak bisa ditugaskan ulang.');
        }
        final lamaId = r['petugasId'] as String?;
        if (lamaId == petugas.id) {
          throw ReportException('Laporan ini sudah ditugaskan ke ${petugas.nama}.');
        }
        final pStatus = PetugasStatus.fromName(p['status'] as String?);
        final aktif = (p['laporanAktif'] as num?)?.toInt() ?? 0;
        final kapasitas = (p['kapasitas'] as num?)?.toInt() ?? 5;
        if (pStatus == PetugasStatus.tidakAktif) {
          throw ReportException('${petugas.nama} sedang tidak aktif.');
        }
        if (aktif >= kapasitas) {
          throw ReportException('${petugas.nama} sudah penuh ($aktif dari $kapasitas laporan).');
        }

        DocumentSnapshot<Map<String, dynamic>>? lamaSnap;
        if (lamaId != null && lamaId.isNotEmpty) {
          lamaSnap = await tx.get(_petugas.doc(lamaId));
        }

        tx.update(rRef, {
          'petugasId': petugas.id,
          'petugasNama': petugas.nama,
          'petugasInstansi': petugas.instansi,
          'petugasKode': petugas.kode,
          // Laporan yang baru ditugaskan otomatis berstatus "diproses".
          if (status == ReportStatus.menunggu) 'status': ReportStatus.diproses.name,
          'updatedAt': FieldValue.serverTimestamp(),
          'handledBy': adminUid,
          'handledByNama': adminNama,
        });
        tx.update(pRef, _loadUpdate(p, 1));
        if (lamaSnap != null && lamaSnap.exists) {
          tx.update(lamaSnap.reference, _loadUpdate(lamaSnap.data()!, -1));
        }
      });
    } on ReportException {
      rethrow;
    } on FirebaseException catch (e) {
      throw _mapError(e);
    }
  }

  /// Melepas penugasan. Laporan "diproses" kembali menjadi "menunggu".
  Future<void> unassignPetugas({
    required String reportId,
    required String adminUid,
    required String adminNama,
  }) async {
    try {
      await FirebaseFirestore.instance.runTransaction((tx) async {
        final rRef = _col.doc(reportId);
        final rSnap = await tx.get(rRef);
        if (!rSnap.exists) throw const ReportException('Laporan tidak ditemukan.');
        final r = rSnap.data()!;

        final pid = r['petugasId'] as String?;
        if (pid == null || pid.isEmpty) return; // sudah tidak ada petugas
        final status = ReportStatus.fromName(r['status'] as String?);
        final pSnap = await tx.get(_petugas.doc(pid));

        tx.update(rRef, {
          'petugasId': FieldValue.delete(),
          'petugasNama': FieldValue.delete(),
          'petugasInstansi': FieldValue.delete(),
          'petugasKode': FieldValue.delete(),
          if (status == ReportStatus.diproses) 'status': ReportStatus.menunggu.name,
          'updatedAt': FieldValue.serverTimestamp(),
          'handledBy': adminUid,
          'handledByNama': adminNama,
        });
        // Laporan selesai sudah tidak dihitung aktif, jadi tidak perlu dikurangi lagi.
        if (status != ReportStatus.selesai && pSnap.exists) {
          tx.update(pSnap.reference, _loadUpdate(pSnap.data()!, -1));
        }
      });
    } on ReportException {
      rethrow;
    } on FirebaseException catch (e) {
      throw _mapError(e);
    }
  }

  /// Menyimpan pengaduan baru. Status awal selalu "menunggu".
  Future<void> create({
    required String uid,
    required String title,
    required ReportCategory category,
    required DateTime tanggalKejadian,
    required String lokasi,
    required String description,
    required bool anonim,
    // Data pelapor (disalin ke laporan agar admin bisa melihatnya)
    required String pelaporNama,
    String pelaporTelepon = '',
    String pelaporEmail = '',
    // Titik GPS (opsional)
    double? lat,
    double? lng,
    double? akurasi,
    // Foto bukti (opsional, maks 3) + penanda kemajuan unggah
    List<PickedAttachment> lampiran = const [],
    void Function(int selesai, int total)? onProgress,
  }) async {
    final ref = _col.doc(); // ID dibuat dulu, nomor laporan diambil dari ID
    try {
      // 1) Unggah foto ke Firebase Storage: reports/{uid}/{idLaporan}/{n}_{nama}
      final tersimpan = <ReportAttachment>[];
      for (var i = 0; i < lampiran.length; i++) {
        onProgress?.call(i, lampiran.length);
        final f = lampiran[i];
        final path = 'reports/$uid/${ref.id}/${i + 1}_${_safeName(f.name)}';
        await FirebaseStorage.instance
            .ref(path)
            .putData(f.bytes, SettableMetadata(contentType: f.contentType))
            .timeout(const Duration(seconds: 60));
        tersimpan.add(ReportAttachment(
          path: path,
          nama: f.name,
          ukuran: f.size,
          tipe: f.contentType,
        ));
      }
      onProgress?.call(lampiran.length, lampiran.length);

      // 2) Simpan dokumen laporan beserta daftar lampirannya
      await ref.set({
        if (tersimpan.isNotEmpty) 'lampiran': tersimpan.map((a) => a.toMap()).toList(),
        'userId': uid,
        'pelaporNama': pelaporNama.trim(),
        'pelaporTelepon': pelaporTelepon.trim(),
        'pelaporEmail': pelaporEmail.trim(),
        if (lat != null && lng != null) 'koordinat': GeoPoint(lat, lng),
        if (akurasi != null) 'akurasi': akurasi,
        'nomor': 'SIP-${ref.id.substring(0, 6).toUpperCase()}',
        'title': title.trim(),
        'kategori': category.name,
        'lokasi': lokasi.trim(),
        'tanggalKejadian': Timestamp.fromDate(DateTime(
          tanggalKejadian.year,
          tanggalKejadian.month,
          tanggalKejadian.day,
        )),
        'description': description.trim(),
        'anonim': anonim,
        'status': ReportStatus.menunggu.name,
        'catatan': '',
        'createdAt': FieldValue.serverTimestamp(),
      }).timeout(const Duration(seconds: 15));
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw const ReportException(
          'Pengaduan ditolak oleh aturan Firestore. Pastikan firestore.rules terbaru sudah di-Publish.',
        );
      }
      if (e.plugin == 'firebase_storage') {
        if (e.code == 'unauthorized') {
          throw const ReportException(
            'Unggah foto ditolak. Pastikan Firebase Storage sudah diaktifkan dan storage.rules terbaru sudah di-Publish.',
          );
        }
        if (e.code == 'bucket-not-found' || e.code == 'project-not-found') {
          throw const ReportException(
            'Firebase Storage belum diaktifkan di project ini (Firebase Console > Storage > Get started).',
          );
        }
        throw ReportException('Gagal mengunggah foto (${e.code}). Coba lagi.');
      }
      throw ReportException('Gagal mengirim pengaduan (${e.code}). Coba lagi.');
    } on TimeoutException {
      throw const ReportException(
        'Koneksi lambat. Cek menu Laporan sebelum mengirim ulang agar tidak dobel.',
      );
    }
  }
}
