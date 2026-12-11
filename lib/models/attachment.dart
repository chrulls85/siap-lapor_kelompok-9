import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

/// Foto yang sudah dipilih pengguna tetapi belum diunggah.
class PickedAttachment {
  final String name;
  final Uint8List bytes;
  final String contentType; // image/jpeg | image/png | image/webp

  const PickedAttachment({
    required this.name,
    required this.bytes,
    required this.contentType,
  });

  int get size => bytes.length;
}

/// Lampiran yang sudah tersimpan di Firebase Storage (dibaca dari dokumen laporan).
/// Yang disimpan hanya lokasi file; tautan unduhan diminta saat foto ditampilkan,
/// sehingga akses tetap dijaga oleh storage.rules.
class ReportAttachment {
  final String path; // contoh: reports/{uid}/{idLaporan}/1_foto.jpg
  final String nama;
  final int ukuran; // byte
  final String tipe;

  // Khusus foto tindak lanjut (diunggah admin): kapan dan oleh siapa.
  final DateTime? waktu;
  final String? oleh;

  const ReportAttachment({
    required this.path,
    required this.nama,
    required this.ukuran,
    required this.tipe,
    this.waktu,
    this.oleh,
  });

  factory ReportAttachment.fromMap(Map<String, dynamic> m) => ReportAttachment(
        path: (m['path'] as String?) ?? '',
        nama: (m['nama'] as String?) ?? 'foto',
        ukuran: (m['ukuran'] as num?)?.toInt() ?? 0,
        tipe: (m['tipe'] as String?) ?? 'image/jpeg',
        waktu: (m['waktu'] as Timestamp?)?.toDate(),
        oleh: m['oleh'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'path': path,
        'nama': nama,
        'ukuran': ukuran,
        'tipe': tipe,
        if (waktu != null) 'waktu': Timestamp.fromDate(waktu!),
        if (oleh != null) 'oleh': oleh,
      };
}

/// 1_300_000 -> "1,2 MB", 820_000 -> "801 KB".
String formatUkuran(int bytes) {
  if (bytes >= 1024 * 1024) {
    final mb = (bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',');
    return '$mb MB';
  }
  return '${(bytes / 1024).round()} KB';
}
