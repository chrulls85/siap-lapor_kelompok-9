import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../constrants/colors.dart';
import '../services/auth_service.dart';
import '../services/two_factor_service.dart';
import '../widgets/auth_widgets.dart';
import '../widgets/buttons.dart';

/// Atur verifikasi 2 langkah (aplikasi autentikator). Dipakai oleh warga DAN admin.
class TwoFactorPage extends StatefulWidget {
  const TwoFactorPage({super.key});

  @override
  State<TwoFactorPage> createState() => _TwoFactorPageState();
}

class _TwoFactorPageState extends State<TwoFactorPage> {
  final _codeC = TextEditingController();

  bool _loading = true; // memuat status awal
  bool _busy = false; // sedang memproses tombol
  String? _loadError;
  String? _codeError;
  List<MultiFactorInfo> _factors = [];
  TotpEnrollment? _enrollment;
  bool _emailVerified = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _codeC.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    await AuthService.instance.refreshUser();
    _emailVerified = AuthService.instance.currentUser?.emailVerified ?? false;
    try {
      final factors = await TwoFactorService.instance.enrolledFactors();
      if (mounted) setState(() => _factors = factors);
    } on TwoFactorException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendVerification() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AuthService.instance.sendEmailVerification();
      showAppSnackBar(messenger, 'Tautan verifikasi dikirim. Buka email Anda (cek juga folder spam), lalu kembali ke sini.');
    } on AuthException catch (e) {
      showAppSnackBar(messenger, e.message, isError: true);
    }
  }

  Future<void> _begin() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      final e = await TwoFactorService.instance.beginEnrollment();
      if (mounted) {
        setState(() {
          _enrollment = e;
          _codeC.clear();
          _codeError = null;
        });
      }
    } on TwoFactorException catch (e) {
      showAppSnackBar(messenger, e.message, isError: true);
    } catch (_) {
      showAppSnackBar(messenger, 'Terjadi kesalahan. Coba lagi.', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finish() async {
    final enrollment = _enrollment;
    if (enrollment == null) return;
    if (_codeC.text.trim().length != 6) {
      setState(() => _codeError = 'Masukkan 6 digit kode.');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() {
      _busy = true;
      _codeError = null;
    });
    try {
      await TwoFactorService.instance.finishEnrollment(enrollment, _codeC.text);
      if (!mounted) return;
      setState(() => _enrollment = null);
      await _load();
      showAppSnackBar(messenger, 'Verifikasi dua langkah aktif.');
    } on TwoFactorException catch (e) {
      if (mounted) setState(() => _codeError = e.message);
    } catch (_) {
      if (mounted) setState(() => _codeError = 'Terjadi kesalahan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disable() async {
    if (_factors.isEmpty) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nonaktifkan verifikasi 2 langkah?'),
        content: const Text('Akun Anda hanya dilindungi kata sandi. Anda bisa mengaktifkannya lagi kapan saja.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Nonaktifkan', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await TwoFactorService.instance.disable(_factors.first);
      if (!mounted) return;
      await _load();
      showAppSnackBar(messenger, 'Verifikasi dua langkah dinonaktifkan.');
    } on TwoFactorException catch (e) {
      showAppSnackBar(messenger, e.message, isError: true);
    } catch (_) {
      showAppSnackBar(messenger, 'Terjadi kesalahan. Coba lagi.', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _factors.isNotEmpty;

    return Scaffold(
      backgroundColor: AppColors.pageBackground,
      appBar: AppBar(
        backgroundColor: AppColors.pageBackground,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Verifikasi dua langkah',
          style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.textDark),
        ),
      ),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                children: [
                  _StatusCard(enabled: enabled),
                  const SizedBox(height: 16),
                  const InfoBox(
                    message:
                        'Selain kata sandi, Anda akan memasukkan kode 6 digit dari aplikasi autentikator (Google Authenticator, Microsoft Authenticator, Authy, dll) setiap kali masuk.',
                  ),
                  const SizedBox(height: 20),
                  if (_loadError != null)
                    InfoBox(
                      icon: Icons.error_outline_rounded,
                      background: const Color(0xFFFEE2E2),
                      foreground: AppColors.danger,
                      message: _loadError!,
                    )
                  else if (!_emailVerified && !enabled)
                    _VerifyEmailBlock(
                      onSend: _sendVerification,
                      onRefresh: _load,
                    )
                  else if (enabled)
                    _EnabledBlock(
                      info: _factors.first,
                      busy: _busy,
                      onDisable: _disable,
                    )
                  else if (_enrollment == null)
                    AppButton(
                      label: 'Aktifkan verifikasi dua langkah',
                      icon: Icons.shield_outlined,
                      isLoading: _busy,
                      onPressed: _begin,
                    )
                  else
                    _EnrollBlock(
                      enrollment: _enrollment!,
                      codeController: _codeC,
                      codeError: _codeError,
                      busy: _busy,
                      onFinish: _finish,
                      onCancel: () => setState(() => _enrollment = null),
                    ),
                ],
              ),
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final bool enabled;
  const _StatusCard({required this.enabled});

  @override
  Widget build(BuildContext context) {
    final fg = enabled ? AppColors.success : AppColors.warning;
    final bg = enabled ? AppColors.successSoft : AppColors.warningSoft;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
            child: Icon(
              enabled ? Icons.verified_user_rounded : Icons.shield_outlined,
              color: fg,
              size: 28,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  enabled ? 'Aktif' : 'Belum aktif',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: fg),
                ),
                const SizedBox(height: 2),
                Text(
                  enabled
                      ? 'Akun Anda dilindungi dua lapis.'
                      : 'Akun hanya dilindungi kata sandi.',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VerifyEmailBlock extends StatelessWidget {
  final VoidCallback onSend;
  final VoidCallback onRefresh;
  const _VerifyEmailBlock({required this.onSend, required this.onRefresh});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const InfoBox(
          icon: Icons.mark_email_unread_outlined,
          background: AppColors.warningSoft,
          foreground: AppColors.warning,
          message: 'Email Anda belum diverifikasi. Verifikasi email dulu sebelum mengaktifkan 2 langkah.',
        ),
        const SizedBox(height: 14),
        AppButton(
          label: 'Kirim email verifikasi',
          icon: Icons.send_outlined,
          onPressed: onSend,
        ),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: onRefresh,
            child: const Text(
              'Saya sudah verifikasi, muat ulang',
              style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary),
            ),
          ),
        ),
      ],
    );
  }
}

class _EnabledBlock extends StatelessWidget {
  final MultiFactorInfo info;
  final bool busy;
  final VoidCallback onDisable;
  const _EnabledBlock({required this.info, required this.busy, required this.onDisable});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              const Icon(Icons.phone_android_rounded, color: AppColors.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  info.displayName ?? 'Aplikasi autentikator',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textDark,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: OutlinedButton.icon(
            onPressed: busy ? null : onDisable,
            icon: const Icon(Icons.shield_moon_outlined, size: 20),
            label: const Text('Nonaktifkan', style: TextStyle(fontWeight: FontWeight.bold)),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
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

class _EnrollBlock extends StatelessWidget {
  final TotpEnrollment enrollment;
  final TextEditingController codeController;
  final String? codeError;
  final bool busy;
  final VoidCallback onFinish;
  final VoidCallback onCancel;

  const _EnrollBlock({
    required this.enrollment,
    required this.codeController,
    required this.codeError,
    required this.busy,
    required this.onFinish,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    Widget step(int n, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 11,
                backgroundColor: AppColors.primary,
                child: Text(
                  '$n',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(fontSize: 13.5, height: 1.4, color: AppColors.textDark),
                ),
              ),
            ],
          ),
        );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          step(1, 'Pasang aplikasi autentikator di ponsel Anda (Google Authenticator, dll).'),
          step(2, 'Pindai kode QR ini dari aplikasi tersebut.'),
          Center(
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: QrImageView(
                data: enrollment.qrUrl,
                size: 190,
                backgroundColor: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Tidak bisa memindai? Ketik kunci ini secara manual:',
            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            decoration: BoxDecoration(
              color: AppColors.pageBackground,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Expanded(
                  child: SelectableText(
                    enrollment.secretKey,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.2,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Salin',
                  icon: const Icon(Icons.copy_rounded, size: 18, color: AppColors.primary),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: enrollment.secretKey));
                    showAppSnackBar(ScaffoldMessenger.of(context), 'Kunci disalin.');
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          step(3, 'Masukkan kode 6 digit yang muncul di aplikasi.'),
          TextField(
            controller: codeController,
            enabled: !busy,
            maxLength: 6,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onSubmitted: (_) => onFinish(),
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              letterSpacing: 8,
              color: AppColors.textDark,
            ),
            decoration: InputDecoration(
              counterText: '',
              hintText: '••••••',
              errorText: codeError,
              errorMaxLines: 3,
              filled: true,
              fillColor: AppColors.pageBackground,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 14),
          AppButton(
            label: 'Aktifkan',
            icon: Icons.check_rounded,
            isLoading: busy,
            onPressed: onFinish,
          ),
          const SizedBox(height: 4),
          Center(
            child: TextButton(
              onPressed: busy ? null : onCancel,
              child: const Text('Batal', style: TextStyle(color: AppColors.textMuted)),
            ),
          ),
        ],
      ),
    );
  }
}
