import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constrants/colors.dart';
import '../models/report.dart';
import '../services/auth_service.dart';
import '../services/report_service.dart';
import '../utils/formatters.dart';
import '../models/attachment.dart';
import 'attachment_gallery.dart';
import 'attachment_picker.dart';
import 'auth_widgets.dart';
import 'buttons.dart';
import 'petugas_picker_sheet.dart';
import 'report_detail_sheet.dart';
import 'status_chip.dart';

/// Membuka detail laporan untuk admin.
/// (Nama fungsi dipertahankan agar pemanggil lama tidak perlu diubah;
/// sekarang membuka halaman penuh, bukan lagi sheet kecil.)
void showAdminReportSheet(BuildContext context, Report report) {
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => AdminReportDetailPage(report: report)),
  );
}

class AdminReportDetailPage extends StatefulWidget {
  final Report report;

  const AdminReportDetailPage({super.key, required this.report});

  @override
  State<AdminReportDetailPage> createState() => _AdminReportDetailPageState();
}

class _AdminReportDetailPageState extends State<AdminReportDetailPage> {
  late ReportStatus _status = widget.report.status;
  late final TextEditingController _noteC =
      TextEditingController(text: widget.report.catatan);
  bool _saving = false;
  bool _assigning = false;
  List<PickedAttachment> _newPhotos = []; // foto tindak lanjut yang akan diunggah
  String? _progress;
  late Report _r = widget.report; // disegarkan setelah penugasan berubah

  @override
  void dispose() {
    _noteC.dispose();
    super.dispose();
  }

  // ------------------------------------------------------------- aksi luar
  Future<void> _open(Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok) {
        showAppSnackBar(messenger, 'Tidak bisa membuka tautan ini di perangkat Anda.', isError: true);
      }
    } catch (_) {
      showAppSnackBar(messenger, 'Tidak bisa membuka tautan ini di perangkat Anda.', isError: true);
    }
  }

  Uri _mapsUri(Report r) => Uri.https('www.google.com', '/maps/search/', {
        'api': '1',
        'query': '${r.lat},${r.lng}',
      });

  /// 0812... -> https://wa.me/62812...
  Uri? _whatsappUri(String? telepon) {
    var n = (telepon ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (n.isEmpty) return null;
    if (n.startsWith('0')) n = '62${n.substring(1)}';
    return Uri.https('wa.me', '/$n');
  }

  // ------------------------------------------------------------- simpan
  static const _maxFotoTindak = 10; // harus sama dengan batas di firestore.rules

  int get _fotoTersisa {
    final sisa = _maxFotoTindak - _r.lampiranTindak.length;
    return sisa < 0 ? 0 : sisa;
  }

  String get _adminNama {
    final user = AuthService.instance.currentUser;
    if (user == null) return 'Admin';
    final n = user.displayName?.trim();
    return (n != null && n.isNotEmpty) ? n : (user.email ?? 'Admin');
  }

  /// Muat ulang laporan dari Firestore setelah penugasan berubah.
  Future<void> _refresh() async {
    final fresh = await ReportService.instance.fetchReport(_r.id);
    if (fresh != null && mounted) {
      setState(() {
        _r = fresh;
        _status = fresh.status;
      });
    }
  }

  Future<void> _pickAndAssign() async {
    final user = AuthService.instance.currentUser;
    if (user == null) return;
    final petugas = await showPetugasPicker(context, report: _r);
    if (petugas == null || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _assigning = true);
    try {
      await ReportService.instance.assignPetugas(
        reportId: _r.id,
        petugas: petugas,
        adminUid: user.uid,
        adminNama: _adminNama,
      );
      await _refresh();
      showAppSnackBar(messenger, 'Laporan ditugaskan ke ${petugas.nama}.');
    } on ReportException catch (e) {
      showAppSnackBar(messenger, e.message, isError: true);
    } catch (_) {
      showAppSnackBar(messenger, 'Terjadi kesalahan. Coba lagi.', isError: true);
    } finally {
      if (mounted) setState(() => _assigning = false);
    }
  }

  Future<void> _unassign() async {
    final user = AuthService.instance.currentUser;
    if (user == null) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Lepas penugasan?'),
        content: Text(
          _r.status == ReportStatus.diproses
              ? '${_r.petugasNama} tidak lagi menangani laporan ini, dan status kembali menjadi Menunggu.'
              : '${_r.petugasNama} tidak lagi menangani laporan ini.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Lepas', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _assigning = true);
    try {
      await ReportService.instance.unassignPetugas(
        reportId: _r.id,
        adminUid: user.uid,
        adminNama: _adminNama,
      );
      await _refresh();
      showAppSnackBar(messenger, 'Penugasan dilepas.');
    } on ReportException catch (e) {
      showAppSnackBar(messenger, e.message, isError: true);
    } catch (_) {
      showAppSnackBar(messenger, 'Terjadi kesalahan. Coba lagi.', isError: true);
    } finally {
      if (mounted) setState(() => _assigning = false);
    }
  }

  Future<void> _save() async {
    final user = AuthService.instance.currentUser;
    if (user == null) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _saving = true);
    try {
      await ReportService.instance.updateStatus(
        id: widget.report.id,
        status: _status,
        catatan: _noteC.text,
        adminUid: user.uid,
        adminNama: _adminNama,
        foto: _newPhotos,
        onProgress: (done, total) {
          if (!mounted) return;
          setState(() => _progress = done < total
              ? 'Mengunggah foto ${done + 1} dari $total...'
              : 'Menyimpan perubahan...');
        },
      );
      navigator.pop();
      showAppSnackBar(messenger, 'Laporan ${widget.report.nomor} diperbarui.');
    } on ReportException catch (e) {
      showAppSnackBar(messenger, e.message, isError: true);
    } catch (_) {
      showAppSnackBar(messenger, 'Terjadi kesalahan. Coba lagi.', isError: true);
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _progress = null;
        });
      }
    }
  }

  // ------------------------------------------------------------- tampilan
  @override
  Widget build(BuildContext context) {
    final r = _r;
    final age = DateTime.now().difference(r.createdAt ?? DateTime.now()).inDays;
    final hasPelaporData = (r.pelaporNama ?? '').trim().isNotEmpty;
    final wa = _whatsappUri(r.pelaporTelepon);

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        backgroundColor: AppColors.pageBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Detail laporan',
          style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textDark),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            20,
            4,
            20,
            24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          children: [
            // ---- Ringkasan
            _Section(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.nomor,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                    StatusChip(status: r.status),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  r.title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textDark,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _Pill(icon: r.category.icon, text: r.category.label),
                    if (r.status == ReportStatus.menunggu)
                      _Pill(
                        icon: Icons.schedule_rounded,
                        text: age < 1 ? 'Masuk hari ini' : 'Menunggu $age hari',
                        color: age >= 3 ? AppColors.danger : AppColors.warning,
                        background: age >= 3 ? const Color(0xFFFEE2E2) : AppColors.warningSoft,
                      ),
                    if (r.punyaKoordinat)
                      const _Pill(
                        icon: Icons.gps_fixed_rounded,
                        text: 'Ada titik GPS',
                        color: AppColors.success,
                        background: AppColors.successSoft,
                      ),
                    if (r.lampiran.isNotEmpty)
                      _Pill(
                        icon: Icons.photo_library_outlined,
                        text: '${r.lampiran.length} foto bukti',
                      ),
                    if (r.lampiranTindak.isNotEmpty)
                      _Pill(
                        icon: Icons.photo_camera_back_outlined,
                        text: '${r.lampiranTindak.length} foto tindak lanjut',
                        color: AppColors.success,
                        background: AppColors.successSoft,
                      ),
                    if (r.adaPetugas)
                      _Pill(
                        icon: Icons.engineering_outlined,
                        text: r.petugasNama ?? 'Petugas',
                        color: AppColors.success,
                        background: AppColors.successSoft,
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),

            // ---- Pelapor
            _Section(
              title: 'Pelapor',
              children: [
                if (!hasPelaporData)
                  const Text(
                    'Data pelapor tidak tercatat (laporan dibuat sebelum fitur ini ada).',
                    style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.textMuted),
                  )
                else ...[
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: AppColors.primarySoft,
                        child: Text(
                          r.pelaporNama!.trim()[0].toUpperCase(),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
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
                              r.pelaporNama!,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textDark,
                              ),
                            ),
                            if ((r.pelaporEmail ?? '').isNotEmpty)
                              Text(
                                r.pelaporEmail!,
                                style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if ((r.pelaporTelepon ?? '').isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DetailRow(label: 'Nomor ponsel', value: r.pelaporTelepon!),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _open(Uri(scheme: 'tel', path: r.pelaporTelepon)),
                            icon: const Icon(Icons.call_outlined, size: 18),
                            label: const Text('Telepon'),
                            style: _outlineStyle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: wa == null ? null : () => _open(wa),
                            icon: const Icon(Icons.chat_outlined, size: 18),
                            label: const Text('WhatsApp'),
                            style: _outlineStyle,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
                if (r.anonim) ...[
                  const SizedBox(height: 12),
                  const InfoBox(
                    icon: Icons.visibility_off_outlined,
                    background: AppColors.warningSoft,
                    foreground: AppColors.warning,
                    message: 'Pelapor meminta identitasnya disamarkan. Jangan tampilkan nama ini ke publik.',
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),

            // ---- Waktu
            _Section(
              title: 'Waktu',
              children: [
                DetailRow(
                  label: 'Laporan dikirim',
                  value: r.createdAt == null ? 'Baru saja' : formatWaktuPanjang(r.createdAt!),
                ),
                DetailRow(
                  label: 'Tanggal kejadian',
                  value: r.tanggalKejadian == null ? '-' : formatTanggalPanjang(r.tanggalKejadian!),
                ),
                DetailRow(
                  label: 'Terakhir diperbarui',
                  value: r.updatedAt == null ? 'Belum pernah diubah' : formatWaktuPanjang(r.updatedAt!),
                ),
                DetailRow(
                  label: 'Ditangani oleh',
                  value: (r.handledByNama ?? '').isEmpty ? '-' : r.handledByNama!,
                ),
              ],
            ),
            const SizedBox(height: 14),

            // ---- Lokasi
            _Section(
              title: 'Lokasi',
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.location_on_outlined, size: 20, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        r.lokasi,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textDark,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (r.punyaKoordinat) ...[
                  Text(
                    'Titik GPS: ${r.lat!.toStringAsFixed(6)}, ${r.lng!.toStringAsFixed(6)}'
                    '${r.akurasi != null ? '  (akurasi ±${r.akurasi!.round()} m)' : ''}',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _open(_mapsUri(r)),
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: const Text('Buka di Google Maps'),
                      style: _outlineStyle,
                    ),
                  ),
                ] else
                  const Text(
                    'Pelapor mengisi lokasi secara manual (tanpa titik GPS).',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                  ),
              ],
            ),
            const SizedBox(height: 14),

            // ---- Isi
            _Section(
              title: 'Isi pengaduan',
              children: [
                Text(
                  r.description.isEmpty ? '-' : r.description,
                  style: const TextStyle(fontSize: 14, height: 1.55, color: AppColors.textDark),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // ---- Lampiran
            if (r.lampiran.isNotEmpty) ...[
              _Section(
                title: 'Lampiran bukti (${r.lampiran.length})',
                children: [
                  AttachmentGallery(items: r.lampiran),
                  const SizedBox(height: 8),
                  const Text(
                    'Ketuk foto untuk memperbesar.',
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],

            // ---- Foto tindak lanjut
            if (r.lampiranTindak.isNotEmpty) ...[
              _Section(
                title: 'Foto tindak lanjut (${r.lampiranTindak.length})',
                children: [
                  AttachmentGallery(items: r.lampiranTindak),
                  const SizedBox(height: 8),
                  const Text(
                    'Foto ini dapat dilihat oleh pelapor.',
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],

            // ---- Penugasan petugas
            _Section(
              title: 'Petugas penanggung jawab',
              children: [
                if (r.adaPetugas) ...[
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: AppColors.successSoft,
                        child: Text(
                          (r.petugasNama ?? '?').trim().isEmpty
                              ? '?'
                              : r.petugasNama!.trim()[0].toUpperCase(),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 18,
                            color: AppColors.success,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.petugasNama ?? '-',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textDark,
                              ),
                            ),
                            Text(
                              '${r.petugasInstansi ?? '-'} · ${r.petugasKode ?? '-'}',
                              style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (r.status != ReportStatus.selesai) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _assigning ? null : _pickAndAssign,
                            icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                            label: const Text('Ganti petugas'),
                            style: _outlineStyle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _assigning ? null : _unassign,
                            icon: const Icon(Icons.person_remove_outlined, size: 18),
                            label: const Text('Lepas'),
                            style: _outlineStyle.copyWith(
                              foregroundColor: const WidgetStatePropertyAll(AppColors.danger),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ] else if (r.status == ReportStatus.selesai)
                  const Text(
                    'Laporan ini selesai tanpa penugasan petugas.',
                    style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                  )
                else ...[
                  const Text(
                    'Belum ada petugas yang ditugaskan. Pilih petugas yang tersedia, wilayah dan instansinya sesuai.',
                    style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 12),
                  AppButton(
                    label: 'Tugaskan petugas',
                    icon: Icons.person_add_alt_1_outlined,
                    isLoading: _assigning,
                    onPressed: _pickAndAssign,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),

            // ---- Tindak lanjut
            _Section(
              title: 'Tindak lanjut',
              children: [
                const Text(
                  'Status',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textMuted),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in ReportStatus.values)
                      InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: _saving ? null : () => setState(() => _status = s),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                          decoration: BoxDecoration(
                            color: _status == s ? AppColors.primary : Colors.white,
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: _status == s ? AppColors.primary : AppColors.border,
                            ),
                          ),
                          child: Text(
                            s.label,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: _status == s ? Colors.white : AppColors.textDark,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _noteC,
                  enabled: !_saving,
                  maxLength: 200,
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: 'Catatan untuk pelapor',
                    hintText: 'Contoh: Petugas Dinas PU sedang meninjau lokasi',
                    hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                if (_fotoTersisa > 0)
                  AttachmentPicker(
                    items: _newPhotos,
                    enabled: !_saving,
                    onChanged: (v) => setState(() => _newPhotos = v),
                    title: 'Foto tindak lanjut',
                    subtitle:
                        'Foto progres atau hasil penanganan (opsional). Dapat dilihat oleh pelapor. Maksimal 5 MB per foto.',
                    maxItems: _fotoTersisa < 3 ? _fotoTersisa : 3,
                  )
                else
                  const Text(
                    'Batas $_maxFotoTindak foto tindak lanjut untuk laporan ini sudah tercapai.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                  ),
                const SizedBox(height: 16),
                if (_progress != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      _progress!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                    ),
                  ),
                AppButton(
                  label: 'Simpan perubahan',
                  icon: Icons.check_rounded,
                  isLoading: _saving,
                  onPressed: _save,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  ButtonStyle get _outlineStyle => OutlinedButton.styleFrom(
        foregroundColor: AppColors.primary,
        side: const BorderSide(color: AppColors.border),
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );
}

/// Kartu putih dengan judul bagian (opsional).
class _Section extends StatelessWidget {
  final String? title;
  final List<Widget> children;

  const _Section({this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 12),
          ],
          ...children,
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  final Color background;

  const _Pill({
    required this.icon,
    required this.text,
    this.color = AppColors.primary,
    this.background = AppColors.primarySoft,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color),
          ),
        ],
      ),
    );
  }
}
