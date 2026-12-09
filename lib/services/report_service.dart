import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import '../models/attachment.dart';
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

  /// Admin mengubah status dan catatan sebuah laporan.
  Future<void> updateStatus({
    required String id,
    required ReportStatus status,
    required String catatan,
    required String adminUid,
    required String adminNama,
  }) async {
    try {
      await _col.doc(id).update({
        'status': status.name,
        'catatan': catatan.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
        'handledBy': adminUid,
        'handledByNama': adminNama,
      }).timeout(const Duration(seconds: 15));
    } on FirebaseException catch (e) {
      if (e.code == 'permission-denied') {
        throw const ReportException(
          'Ditolak: akun ini bukan admin atau firestore.rules belum di-Publish.',
        );
      }
      throw ReportException('Gagal menyimpan (${e.code}). Coba lagi.');
    } on TimeoutException {
      throw const ReportException('Koneksi lambat. Coba lagi sebentar.');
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
