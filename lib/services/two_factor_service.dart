import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class TwoFactorException implements Exception {
  final String message;
  const TwoFactorException(this.message);

  @override
  String toString() => message;
}

/// Data yang ditampilkan saat pengguna memasang aplikasi autentikator.
class TotpEnrollment {
  final TotpSecret secret;
  final String qrUrl; // otpauth://... untuk dijadikan QR
  const TotpEnrollment(this.secret, this.qrUrl);

  /// Kunci rahasia untuk diketik manual jika QR tidak bisa dipindai.
  String get secretKey => secret.secretKey;
}

/// Verifikasi 2 langkah memakai aplikasi autentikator (TOTP).
/// Prasyarat di Firebase: upgrade ke Identity Platform + aktifkan TOTP,
/// dan email pengguna harus sudah terverifikasi.
class TwoFactorService {
  TwoFactorService._();
  static final TwoFactorService instance = TwoFactorService._();

  static const _issuer = 'Siap Lapor';

  User? get _user => FirebaseAuth.instance.currentUser;

  /// Daftar faktor kedua yang aktif. Kosong = belum mengaktifkan.
  Future<List<MultiFactorInfo>> enrolledFactors() async {
    final user = _user;
    if (user == null) return [];
    try {
      return await user.multiFactor.getEnrolledFactors();
    } on FirebaseAuthException catch (e) {
      throw TwoFactorException(_message(e));
    }
  }

  /// Untuk tampilan status ringkas. null = tidak bisa dipastikan.
  Future<bool?> isEnabled() async {
    try {
      return (await enrolledFactors()).isNotEmpty;
    } catch (e) {
      debugPrint('Gagal membaca status 2 langkah: $e');
      return null;
    }
  }

  /// Langkah 1 pemasangan: membuat kunci rahasia + QR.
  Future<TotpEnrollment> beginEnrollment() async {
    var user = _user;
    if (user == null) throw const TwoFactorException('Anda belum masuk.');
    try {
      await user.reload();
      user = _user;
      if (user == null || !user.emailVerified) {
        throw const TwoFactorException(
          'Verifikasi email Anda terlebih dahulu. Firebase hanya mengizinkan verifikasi 2 langkah untuk email yang sudah terverifikasi.',
        );
      }
      final session = await user.multiFactor.getSession();
      final secret = await TotpMultiFactorGenerator.generateSecret(session);
      final qr = await secret.generateQrCodeUrl(
        accountName: user.email,
        issuer: _issuer,
      );
      return TotpEnrollment(secret, qr);
    } on FirebaseAuthException catch (e) {
      throw TwoFactorException(_message(e));
    }
  }

  /// Langkah 2: pengguna memasukkan kode 6 digit dari aplikasinya.
  Future<void> finishEnrollment(TotpEnrollment enrollment, String code) async {
    final user = _user;
    if (user == null) throw const TwoFactorException('Anda belum masuk.');
    try {
      final assertion = await TotpMultiFactorGenerator.getAssertionForEnrollment(
        enrollment.secret,
        code.trim(),
      );
      await user.multiFactor.enroll(assertion, displayName: 'Aplikasi autentikator');
    } on FirebaseAuthException catch (e) {
      throw TwoFactorException(_message(e));
    }
  }

  /// Mematikan verifikasi 2 langkah.
  Future<void> disable(MultiFactorInfo info) async {
    final user = _user;
    if (user == null) return;
    try {
      await user.multiFactor.unenroll(multiFactorInfo: info);
    } on FirebaseAuthException catch (e) {
      // Firebase bisa mengeluarkan akun setelah faktor terakhir dihapus;
      // itu normal, pengguna tinggal masuk lagi.
      if (e.code == 'user-token-expired') return;
      throw TwoFactorException(_message(e));
    }
  }

  /// Dipakai saat masuk: menyelesaikan login dengan kode dari autentikator.
  Future<void> resolveSignIn(MultiFactorResolver resolver, String code) async {
    final hint = resolver.hints.where((h) => h.factorId == 'totp').toList();
    if (hint.isEmpty) {
      throw const TwoFactorException(
        'Akun ini memakai metode 2 langkah yang belum didukung aplikasi.',
      );
    }
    try {
      final assertion = await TotpMultiFactorGenerator.getAssertionForSignIn(
        hint.first.uid,
        code.trim(),
      );
      await resolver.resolveSignIn(assertion);
    } on FirebaseAuthException catch (e) {
      throw TwoFactorException(_message(e));
    }
  }

  String _message(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-verification-code':
        return 'Kode salah atau sudah kedaluwarsa. Pakai kode terbaru dari aplikasi autentikator.';
      case 'unverified-email':
        return 'Verifikasi email Anda terlebih dahulu.';
      case 'requires-recent-login':
        return 'Demi keamanan, keluar lalu masuk lagi, kemudian ulangi langkah ini.';
      case 'second-factor-already-in-use':
        return 'Verifikasi 2 langkah sudah terpasang di akun ini.';
      case 'operation-not-allowed':
      case 'unsupported-first-factor':
        return 'Verifikasi 2 langkah belum diaktifkan di Firebase. Upgrade ke Identity Platform dan aktifkan TOTP dulu (lihat panduan).';
      case 'too-many-requests':
        return 'Terlalu banyak percobaan. Tunggu beberapa menit lalu coba lagi.';
      case 'network-request-failed':
        return 'Tidak ada koneksi internet. Periksa jaringan Anda.';
      default:
        return 'Terjadi kesalahan (${e.code}). Coba lagi.';
    }
  }
}
