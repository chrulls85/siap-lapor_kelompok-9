import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constrants/colors.dart';
import '../services/two_factor_service.dart';
import 'buttons.dart';

/// Menampilkan kotak "masukkan kode 6 digit" saat masuk.
/// Mengembalikan true jika verifikasi berhasil (login selesai).
Future<bool> showTwoFactorChallenge(
  BuildContext context,
  MultiFactorResolver resolver,
) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ChallengeSheet(resolver: resolver),
  );
  return ok == true;
}

class _ChallengeSheet extends StatefulWidget {
  final MultiFactorResolver resolver;
  const _ChallengeSheet({required this.resolver});

  @override
  State<_ChallengeSheet> createState() => _ChallengeSheetState();
}

class _ChallengeSheetState extends State<_ChallengeSheet> {
  final _codeC = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _codeC.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_codeC.text.trim().length != 6) {
      setState(() => _error = 'Masukkan 6 digit kode.');
      return;
    }
    final navigator = Navigator.of(context);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await TwoFactorService.instance.resolveSignIn(widget.resolver, _codeC.text);
      navigator.pop(true);
    } on TwoFactorException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Terjadi kesalahan. Coba lagi.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.verified_user_outlined, color: AppColors.primary),
            ),
            const SizedBox(height: 14),
            const Text(
              'Verifikasi dua langkah',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Buka aplikasi autentikator Anda (mis. Google Authenticator), lalu masukkan kode 6 digit untuk Siap Lapor.',
              style: TextStyle(fontSize: 13, height: 1.4, color: AppColors.textMuted),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _codeC,
              enabled: !_loading,
              autofocus: true,
              maxLength: 6,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onSubmitted: (_) => _verify(),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                letterSpacing: 10,
                color: AppColors.textDark,
              ),
              decoration: InputDecoration(
                counterText: '',
                hintText: '••••••',
                errorText: _error,
                errorMaxLines: 3,
                filled: true,
                fillColor: AppColors.pageBackground,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 16),
            AppButton(
              label: 'Verifikasi dan masuk',
              icon: Icons.arrow_forward,
              isLoading: _loading,
              onPressed: _verify,
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: _loading ? null : () => Navigator.of(context).pop(false),
                child: const Text('Batal', style: TextStyle(color: AppColors.textMuted)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
