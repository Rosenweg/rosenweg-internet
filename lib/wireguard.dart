// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// WireGuard-Schluessel auf dem Geraet (Entscheid Stefan 28.11.2026): das Paar
/// entsteht hier, an die API geht nur der oeffentliche Schluessel. Der private
/// bleibt im Schluesselbund dieses Geraets und steht nie in Logs.
///
/// X25519 nach RFC 7748 (Montgomery-Leiter mit BigInt). Das reicht fuer einen
/// einzelnen Schluessel je VPN-Konto; geprueft gegen die Vektoren des RFC
/// (test/wireguard_test.dart).
class WgSchluessel {
  const WgSchluessel({required this.privat, required this.oeffentlich});

  /// 32 Byte in Base64, so wie `wg genkey` sie schreibt.
  final String privat;

  /// 32 Byte in Base64 (44 Zeichen, endet auf `=`), so wie `wg pubkey`.
  final String oeffentlich;
}

/// Platzhalter, den die Haupt-API (wg-control) in der Vorlage laesst, wenn das
/// Geraet seinen eigenen Schluessel mitbringt.
const wgPlatzhalter = '%PRIVATKEY%';

final _p = (BigInt.one << 255) - BigInt.from(19);
final _a24 = BigInt.from(121665);

BigInt _lesen(List<int> b) {
  var r = BigInt.zero;
  for (var i = b.length - 1; i >= 0; i--) {
    r = (r << 8) | BigInt.from(b[i]);
  }
  return r;
}

Uint8List _schreiben(BigInt v) {
  final r = Uint8List(32);
  var x = v;
  for (var i = 0; i < 32; i++) {
    r[i] = (x & BigInt.from(255)).toInt();
    x >>= 8;
  }
  return r;
}

/// X25519(k, u) nach RFC 7748, Abschnitt 5.
Uint8List x25519(List<int> skalar, List<int> u) {
  if (skalar.length != 32 || u.length != 32) throw ArgumentError('X25519 braucht 32 Byte');
  final k = Uint8List.fromList(skalar);
  k[0] &= 248;
  k[31] &= 127;
  k[31] |= 64;
  final kk = _lesen(k);
  final uu = Uint8List.fromList(u);
  uu[31] &= 127;
  final x1 = _lesen(uu) % _p;
  var x2 = BigInt.one, z2 = BigInt.zero, x3 = x1, z3 = BigInt.one;
  var tausch = 0;
  for (var t = 254; t >= 0; t--) {
    final kt = ((kk >> t) & BigInt.one).toInt();
    tausch ^= kt;
    if (tausch == 1) {
      final a = x2, b = z2;
      x2 = x3;
      z2 = z3;
      x3 = a;
      z3 = b;
    }
    tausch = kt;
    final a = (x2 + z2) % _p;
    final aa = (a * a) % _p;
    final b = (x2 - z2) % _p;
    final bb = (b * b) % _p;
    final e = (aa - bb) % _p;
    final c = (x3 + z3) % _p;
    final d = (x3 - z3) % _p;
    final da = (d * a) % _p;
    final cb = (c * b) % _p;
    final s = (da + cb) % _p;
    final df = (da - cb) % _p;
    x3 = (s * s) % _p;
    z3 = (x1 * ((df * df) % _p)) % _p;
    x2 = (aa * bb) % _p;
    z2 = (e * ((aa + _a24 * e) % _p)) % _p;
  }
  if (tausch == 1) {
    final a = x2, b = z2;
    x2 = x3;
    z2 = z3;
    x3 = a;
    z3 = b;
  }
  return _schreiben((x2 * z2.modPow(_p - BigInt.two, _p)) % _p);
}

/// Oeffentlicher Schluessel zu einem privaten (beide 32 Byte).
Uint8List wgOeffentlichAus(List<int> privat) => x25519(privat, [9, ...List.filled(31, 0)]);

/// Neues Schluesselpaar aus dem Zufall des Betriebssystems ([zufall] nur fuer Tests).
WgSchluessel wgSchluesselErzeugen([Random? zufall]) {
  final z = zufall ?? Random.secure();
  final k = Uint8List.fromList([for (var i = 0; i < 32; i++) z.nextInt(256)]);
  // wie `wg genkey`: festgelegte Bits, damit der Schluessel in jeder Anzeige gleich bleibt
  k[0] &= 248;
  k[31] &= 127;
  k[31] |= 64;
  return WgSchluessel(privat: base64.encode(k), oeffentlich: base64.encode(wgOeffentlichAus(k)));
}

/// Oeffentlicher Schluessel wie ihn die API annimmt: 32 Byte in Base64.
bool wgOeffentlichGueltig(String s) {
  final t = s.trim();
  if (!RegExp(r'^[A-Za-z0-9+/]{43}=$').hasMatch(t)) return false;
  try {
    return base64.decode(t).length == 32;
  } on FormatException {
    return false;
  }
}

/// Vorlage der API plus eigener privater Schluessel = fertige Konfiguration
/// fuer die WireGuard-App. Fehlt der Platzhalter, ist die Vorlage unbrauchbar.
String wgKonfiguration(String vorlage, String privat) {
  if (!vorlage.contains(wgPlatzhalter)) {
    throw const FormatException('Die Vorlage vom Server enthält keine Zeile PrivateKey.');
  }
  return vorlage.replaceAll(wgPlatzhalter, privat);
}
