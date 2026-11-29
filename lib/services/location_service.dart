import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

class LocationException implements Exception {
  final String message;
  const LocationException(this.message);

  @override
  String toString() => message;
}

/// Hasil pembacaan GPS.
class GpsFix {
  final double lat;
  final double lng;
  final double akurasi; // meter
  final String? alamat; // null jika alamat tidak berhasil dibaca

  const GpsFix({
    required this.lat,
    required this.lng,
    required this.akurasi,
    this.alamat,
  });
}

class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();

  /// Meminta izin, membaca titik GPS saat ini, lalu mencoba mengubahnya
  /// menjadi alamat (OpenStreetMap Nominatim).
  Future<GpsFix> getCurrent() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      throw const LocationException(
        'Layanan lokasi (GPS) di perangkat Anda mati. Aktifkan lalu coba lagi.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const LocationException(
        'Izin lokasi ditolak. Anda tetap bisa mengisi lokasi secara manual.',
      );
    }
    if (permission == LocationPermission.deniedForever) {
      throw LocationException(
        kIsWeb
            ? 'Izin lokasi diblokir. Klik ikon gembok di address bar browser, izinkan Lokasi, lalu coba lagi.'
            : 'Izin lokasi diblokir. Aktifkan lewat Pengaturan > Aplikasi > Siap Lapor > Izin.',
      );
    }

    final Position pos;
    try {
      pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
    } on TimeoutException {
      throw const LocationException(
        'Titik GPS belum didapat (waktu habis). Coba lagi di tempat terbuka.',
      );
    } on LocationServiceDisabledException {
      throw const LocationException('Layanan lokasi (GPS) mati. Aktifkan lalu coba lagi.');
    } on PermissionDeniedException {
      throw const LocationException('Izin lokasi ditolak.');
    } catch (_) {
      throw const LocationException('Tidak bisa membaca lokasi saat ini. Coba lagi.');
    }

    final alamat = await _reverseGeocode(pos.latitude, pos.longitude);
    return GpsFix(
      lat: pos.latitude,
      lng: pos.longitude,
      akurasi: pos.accuracy,
      alamat: alamat,
    );
  }

  /// Koordinat -> alamat. Gagal diam-diam (null) agar tidak menghalangi laporan.
  /// Catatan: server publik Nominatim punya batas pemakaian (sekitar 1 permintaan/detik);
  /// untuk produksi pakai layanan geocoding berbayar atau server sendiri.
  Future<String?> _reverseGeocode(double lat, double lng) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'jsonv2',
        'lat': '$lat',
        'lon': '$lng',
        'zoom': '18',
        'addressdetails': '1',
        'accept-language': 'id',
      });
      // Browser melarang mengatur User-Agent; di aplikasi mobile kita isi.
      final res = await http
          .get(uri, headers: kIsWeb ? null : {'User-Agent': 'SiapLapor/1.0'})
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return null;

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final addr = data['address'];
      if (addr is Map<String, dynamic>) {
        String? pick(List<String> keys) {
          for (final k in keys) {
            final v = addr[k];
            if (v is String && v.trim().isNotEmpty) return v.trim();
          }
          return null;
        }

        final parts = <String>[
          pick(['road', 'pedestrian', 'footway', 'path']) ?? '',
          pick(['village', 'suburb', 'neighbourhood', 'quarter']) ?? '',
          pick(['city_district', 'subdistrict', 'county']) ?? '',
          pick(['city', 'town', 'municipality', 'regency', 'state_district']) ?? '',
        ].where((p) => p.isNotEmpty).toList();

        if (parts.isNotEmpty) {
          final joined = parts.toSet().join(', ');
          return joined.length > 250 ? joined.substring(0, 250) : joined;
        }
      }
      final display = data['display_name'];
      if (display is String && display.trim().isNotEmpty) {
        return display.length > 250 ? display.substring(0, 250) : display;
      }
    } catch (_) {
      // abaikan: alamat bisa diisi manual
    }
    return null;
  }
}
