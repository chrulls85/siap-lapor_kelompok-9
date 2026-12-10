import 'package:flutter/material.dart';
import '../constrants/colors.dart';
import '../models/report.dart';
import '../services/report_service.dart';
import 'admin_report_sheet.dart';
import 'status_chip.dart';

/// Daftar laporan yang sedang ditangani seorang petugas (untuk detail petugas).
class PetugasReportsList extends StatefulWidget {
  final String petugasId;
  final int maxItems;

  const PetugasReportsList({super.key, required this.petugasId, this.maxItems = 3});

  @override
  State<PetugasReportsList> createState() => _PetugasReportsListState();
}

class _PetugasReportsListState extends State<PetugasReportsList> {
  late final Stream<List<Report>> _stream =
      ReportService.instance.watchActiveByPetugas(widget.petugasId);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Report>>(
      stream: _stream,
      builder: (context, snap) {
        final list = snap.data ?? const <Report>[];
        final shown = list.take(widget.maxItems).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Laporan ditangani (${list.length})',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 8),
            if (snap.hasError)
              const Text(
                'Daftar laporan belum bisa dimuat.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
              )
            else if (list.isEmpty)
              const Text(
                'Belum menangani laporan.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
              )
            else ...[
              for (final r in shown)
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => showAdminReportSheet(context, r),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textDark,
                                ),
                              ),
                              Text(
                                r.nomor,
                                style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        StatusChip(status: r.status),
                      ],
                    ),
                  ),
                ),
              if (list.length > shown.length)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'dan ${list.length - shown.length} laporan lainnya',
                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}
