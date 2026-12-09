import 'dart:typed_data';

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

  const ReportAttachment({
    required this.path,
    required this.nama,
    required this.ukuran,
    required this.tipe,
  });

  factory ReportAttachment.fromMap(Map<String, dynamic> m) => ReportAttachment(
        path: (m['path'] as String?) ?? '',
        nama: (m['nama'] as String?) ?? 'foto',
        ukuran: (m['ukuran'] as num?)?.toInt() ?? 0,
        tipe: (m['tipe'] as String?) ?? 'image/jpeg',
      );

  Map<String, dynamic> toMap() => {
        'path': path,
        'nama': nama,
        'ukuran': ukuran,
        'tipe': tipe,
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
