import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import '../constrants/colors.dart';
import '../models/attachment.dart';
import '../utils/formatters.dart';
import 'auth_widgets.dart';

/// Deretan foto lampiran. Ketuk untuk melihat layar penuh (bisa di-zoom).
/// Dipakai di detail laporan warga dan preview laporan admin.
class AttachmentGallery extends StatefulWidget {
  final List<ReportAttachment> items;

  const AttachmentGallery({super.key, required this.items});

  @override
  State<AttachmentGallery> createState() => _AttachmentGalleryState();
}

class _AttachmentGalleryState extends State<AttachmentGallery> {
  // Tautan diminta sekali per foto; akses tetap dijaga storage.rules.
  late final List<Future<String>> _urls = widget.items
      .map((a) => FirebaseStorage.instance.ref(a.path).getDownloadURL())
      .toList();

  Future<void> _open(int i) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final url = await _urls[i];
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _Viewer(url: url, attachment: widget.items[i]),
      );
    } catch (_) {
      showAppSnackBar(messenger, 'Foto tidak bisa dibuka.', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var i = 0; i < widget.items.length; i++)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _open(i),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 96,
                height: 96,
                child: FutureBuilder<String>(
                  future: _urls[i],
                  builder: (context, snap) {
                    if (snap.hasError) return const _Placeholder(failed: true);
                    if (!snap.hasData) return const _Placeholder();
                    return Image.network(
                      snap.data!,
                      fit: BoxFit.cover,
                      // Jika browser menolak (CORS), tampilkan lewat elemen <img>.
                      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                      errorBuilder: (_, __, ___) => const _Placeholder(failed: true),
                      loadingBuilder: (context, child, progress) =>
                          progress == null ? child : const _Placeholder(),
                    );
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Placeholder extends StatelessWidget {
  final bool failed;
  const _Placeholder({this.failed = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.pageBackground,
      alignment: Alignment.center,
      child: failed
          ? const Icon(Icons.broken_image_outlined, color: AppColors.textMuted)
          : const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
    );
  }
}

class _Viewer extends StatelessWidget {
  final String url;
  final ReportAttachment attachment;

  const _Viewer({required this.url, required this.attachment});

  @override
  Widget build(BuildContext context) {
    return Dialog.fullscreen(
      backgroundColor: Colors.black,
      child: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.broken_image_outlined,
                    color: Colors.white54,
                    size: 48,
                  ),
                  loadingBuilder: (context, child, progress) => progress == null
                      ? child
                      : const Center(child: CircularProgressIndicator()),
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: SafeArea(
              child: IconButton(
                tooltip: 'Tutup',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, color: Colors.white, size: 28),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 8,
            child: SafeArea(
              child: Text(
                [
                  '${attachment.nama} · ${formatUkuran(attachment.ukuran)}',
                  if (attachment.oleh != null || attachment.waktu != null)
                    [
                      if (attachment.oleh != null) 'oleh ${attachment.oleh}',
                      if (attachment.waktu != null) formatWaktuPanjang(attachment.waktu!),
                    ].join(' · '),
                ].join('\n'),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
