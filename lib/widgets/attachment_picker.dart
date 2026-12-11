import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../constrants/colors.dart';
import '../models/attachment.dart';
import 'auth_widgets.dart';

/// Bagian "Lampiran bukti" pada form pengaduan (maks 3 foto, 5 MB per foto).
/// Foto hanya dipegang di memori; baru diunggah saat laporan dikirim.
class AttachmentPicker extends StatelessWidget {
  static const maxFiles = 3;
  static const maxBytes = 5 * 1024 * 1024;

  final List<PickedAttachment> items;
  final ValueChanged<List<PickedAttachment>> onChanged;
  final bool enabled;

  // Dapat diatur agar dipakai juga untuk foto tindak lanjut admin.
  final String title;
  final String? subtitle;
  final int maxItems;

  const AttachmentPicker({
    super.key,
    required this.items,
    required this.onChanged,
    this.enabled = true,
    this.title = 'Lampiran bukti',
    this.subtitle,
    this.maxItems = maxFiles,
  });

  String? _typeOf(XFile x) {
    final n = x.name.toLowerCase();
    if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    final m = x.mimeType;
    if (m == 'image/jpeg' || m == 'image/png' || m == 'image/webp') return m;
    return null;
  }

  Future<void> _chooseSource(BuildContext context) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Kamera hanya ditawarkan di ponsel; di browser cukup pilih file.
            if (!kIsWeb)
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined, color: AppColors.primary),
                title: const Text('Ambil foto'),
                onTap: () => Navigator.of(context).pop(ImageSource.camera),
              ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: AppColors.primary),
              title: Text(kIsWeb ? 'Pilih foto' : 'Pilih dari galeri'),
              onTap: () => Navigator.of(context).pop(ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source != null && context.mounted) await _add(context, source);
  }

  Future<void> _add(BuildContext context, ImageSource source) async {
    final messenger = ScaffoldMessenger.of(context);
    final picker = ImagePicker();
    final remaining = maxItems - items.length;

    List<XFile> files;
    try {
      if (source == ImageSource.camera) {
        final f = await picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 80,
          maxWidth: 1920,
        );
        files = f == null ? [] : [f];
      } else if (remaining >= 2) {
        files = await picker.pickMultiImage(
          imageQuality: 80,
          maxWidth: 1920,
          limit: remaining,
        );
      } else {
        // pickMultiImage mensyaratkan limit minimal 2.
        final f = await picker.pickImage(
          source: ImageSource.gallery,
          imageQuality: 80,
          maxWidth: 1920,
        );
        files = f == null ? [] : [f];
      }
    } catch (_) {
      showAppSnackBar(messenger, 'Tidak bisa membuka galeri atau kamera.', isError: true);
      return;
    }

    final next = [...items];
    for (final x in files) {
      if (next.length >= maxItems) {
        showAppSnackBar(messenger, 'Maksimal $maxItems foto sekali unggah.', isError: true);
        break;
      }
      final type = _typeOf(x);
      if (type == null) {
        showAppSnackBar(messenger, '${x.name}: format harus JPG, PNG, atau WEBP.', isError: true);
        continue;
      }
      final bytes = await x.readAsBytes();
      if (bytes.length > maxBytes) {
        showAppSnackBar(messenger, '${x.name} lebih dari 5 MB.', isError: true);
        continue;
      }
      next.add(PickedAttachment(name: x.name, bytes: bytes, contentType: type));
    }
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final full = items.length >= maxItems;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textDark,
                ),
              ),
            ),
            Text(
              '${items.length}/$maxItems',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          subtitle ?? 'Foto pendukung (opsional), maksimal 5 MB per foto. Format JPG, PNG, atau WEBP.',
          style: const TextStyle(fontSize: 12, height: 1.4, color: AppColors.textMuted),
        ),
        const SizedBox(height: 12),
        for (var i = 0; i < items.length; i++) ...[
          _Tile(
            item: items[i],
            enabled: enabled,
            onRemove: () => onChanged([...items]..removeAt(i)),
          ),
          const SizedBox(height: 10),
        ],
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            onPressed: (!enabled || full) ? null : () => _chooseSource(context),
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 20),
            label: Text(
              full ? 'Batas $maxItems foto tercapai' : 'Tambah lampiran',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              backgroundColor: Colors.white,
              side: const BorderSide(color: AppColors.border),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  final PickedAttachment item;
  final bool enabled;
  final VoidCallback onRemove;

  const _Tile({required this.item, required this.enabled, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(
              item.bytes,
              width: 52,
              height: 52,
              fit: BoxFit.cover,
              cacheWidth: 120,
              errorBuilder: (_, __, ___) => Container(
                width: 52,
                height: 52,
                color: AppColors.pageBackground,
                child: const Icon(Icons.image_not_supported_outlined, color: AppColors.textMuted),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatUkuran(item.size)} · Siap diunggah',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Hapus foto',
            onPressed: enabled ? onRemove : null,
            icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}
