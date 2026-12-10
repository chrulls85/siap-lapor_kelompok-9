import 'package:cloud_firestore/cloud_firestore.dart';

enum PetugasStatus {
  tersedia('Tersedia'),
  menangani('Menangani'),
  tidakAktif('Tidak aktif');

  final String label;
  const PetugasStatus(this.label);

  static PetugasStatus fromName(String? name) => PetugasStatus.values.firstWhere(
        (s) => s.name == name,
        orElse: () => PetugasStatus.tersedia,
      );
}

class Petugas {
  final String id;
  final String nama;
  final String instansi;
  final String wilayah;
  final String kode; // contoh: PTG-001
  final PetugasStatus status;
  final int aktif; // jumlah laporan yang sedang ditangani
  final int kapasitas;

  const Petugas({
    required this.id,
    required this.nama,
    required this.instansi,
    required this.wilayah,
    required this.kode,
    required this.status,
    required this.aktif,
    required this.kapasitas,
  });

  String get inisial {
    final parts = nama.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  /// Masih bisa diberi laporan baru?
  bool get bisaDitugaskan => status != PetugasStatus.tidakAktif && aktif < kapasitas;

  factory Petugas.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    return Petugas(
      id: doc.id,
      nama: (d['nama'] as String?) ?? 'Tanpa nama',
      instansi: (d['instansi'] as String?) ?? '-',
      wilayah: (d['wilayah'] as String?) ?? '-',
      kode: (d['kode'] as String?) ?? doc.id,
      status: PetugasStatus.fromName(d['status'] as String?),
      aktif: (d['laporanAktif'] as num?)?.toInt() ?? 0,
      kapasitas: ((d['kapasitas'] as num?)?.toInt() ?? 5).clamp(1, 999),
    );
  }
}
