import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../constrants/colors.dart';
import '../models/petugas.dart';
import '../models/report.dart';

// Kata kunci instansi yang cocok untuk tiap kategori (untuk label "Sesuai kategori").
const _kataInstansi = <ReportCategory, List<String>>{
  ReportCategory.jalan: ['pekerjaan umum', 'bina marga', 'jalan'],
  ReportCategory.kebersihan: ['lingkungan', 'kebersihan'],
  ReportCategory.laluLintas: ['perhubungan', 'lalu lintas'],
};

/// Menampilkan daftar petugas untuk dipilih admin. Mengembalikan petugas terpilih,
/// atau null jika dibatalkan.
Future<Petugas?> showPetugasPicker(BuildContext context, {required Report report}) {
  return showModalBottomSheet<Petugas>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _PetugasPicker(report: report),
  );
}

class _Candidate {
  final Petugas petugas;
  final bool cocokWilayah;
  final bool cocokKategori;
  final bool saatIni;

  const _Candidate(this.petugas, this.cocokWilayah, this.cocokKategori, this.saatIni);

  bool get bisaDipilih => petugas.bisaDitugaskan && !saatIni;

  /// Makin tinggi makin disarankan.
  double get skor {
    var s = 0.0;
    if (bisaDipilih) s += 100;
    if (cocokWilayah) s += 10;
    if (cocokKategori) s += 10;
    s -= petugas.aktif / petugas.kapasitas; // beban lebih ringan lebih baik
    return s;
  }
}

class _PetugasPicker extends StatefulWidget {
  final Report report;
  const _PetugasPicker({required this.report});

  @override
  State<_PetugasPicker> createState() => _PetugasPickerState();
}

class _PetugasPickerState extends State<_PetugasPicker> {
  late final Stream<List<Petugas>> _stream = FirebaseFirestore.instance
      .collection('petugas')
      .orderBy('kode')
      .snapshots()
      .map((s) => s.docs.map(Petugas.fromDoc).toList());

  List<_Candidate> _rank(List<Petugas> all) {
    final r = widget.report;
    final lokasi = r.lokasi.toLowerCase();
    final kata = _kataInstansi[r.category] ?? const <String>[];

    final list = all.map((p) {
      final wilayah = p.wilayah.trim().toLowerCase();
      final instansi = p.instansi.toLowerCase();
      return _Candidate(
        p,
        wilayah.isNotEmpty && wilayah != '-' && lokasi.contains(wilayah),
        kata.any(instansi.contains),
        r.petugasId == p.id,
      );
    }).toList();
    list.sort((a, b) => b.skor.compareTo(a.skor));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
            child: Text(
              widget.report.adaPetugas ? 'Ganti petugas' : 'Tugaskan petugas',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.textDark,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(
              '${widget.report.nomor} · ${widget.report.category.shortLabel} · ${widget.report.lokasi}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, height: 1.4, color: AppColors.textMuted),
            ),
          ),
          Flexible(
            child: StreamBuilder<List<Petugas>>(
              stream: _stream,
              builder: (context, snap) {
                if (snap.hasError) {
                  return const _Message('Daftar petugas belum bisa dimuat. Periksa koneksi dan firestore.rules.');
                }
                if (!snap.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final items = _rank(snap.data!);
                if (items.isEmpty) {
                  return const _Message('Belum ada petugas. Tambahkan dulu di tab Petugas.');
                }
                return ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) => _CandidateTile(
                    item: items[i],
                    onTap: () => Navigator.of(context).pop(items[i].petugas),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CandidateTile extends StatelessWidget {
  final _Candidate item;
  final VoidCallback onTap;

  const _CandidateTile({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = item.petugas;
    final enabled = item.bisaDipilih;

    String? alasan;
    if (item.saatIni) {
      alasan = 'Petugas saat ini';
    } else if (p.status == PetugasStatus.tidakAktif) {
      alasan = 'Tidak aktif';
    } else if (p.aktif >= p.kapasitas) {
      alasan = 'Kapasitas penuh';
    }

    return Opacity(
      opacity: enabled ? 1 : 0.55,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: enabled ? onTap : null,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: AppColors.primarySoft,
                  child: Text(
                    p.inisial,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.nama,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${p.instansi} · ${p.wilayah}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                      ),
                      if (item.cocokWilayah || item.cocokKategori || alasan != null) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (item.cocokWilayah && enabled) const _Tag('Cocok wilayah'),
                            if (item.cocokKategori && enabled) const _Tag('Sesuai kategori'),
                            if (alasan != null)
                              _Tag(alasan, color: AppColors.warning, bg: AppColors.warningSoft),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${p.aktif}/${p.kapasitas}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textDark,
                      ),
                    ),
                    const Text(
                      'laporan aktif',
                      style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  final Color bg;

  const _Tag(this.text, {this.color = AppColors.success, this.bg = AppColors.successSoft});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(
        text,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final String text;
  const _Message(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      child: Text(
        text,
        style: const TextStyle(fontSize: 13, height: 1.4, color: AppColors.textMuted),
      ),
    );
  }
}
