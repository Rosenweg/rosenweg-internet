// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_internet/wireguard.dart';

Uint8List hex(String s) => Uint8List.fromList([for (var i = 0; i < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);
String zuHex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  test('X25519: Vektoren aus RFC 7748, Abschnitt 5.2', () {
    expect(
      zuHex(x25519(hex('a546e36bf0527c9d3b16154b82465edd62144c0ac1fc5a18506a2244ba449ac4'),
          hex('e6db6867583030db3594c1a424b15f7c726624ec26b3353b10a903a6d0ab1c4c'))),
      'c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552',
    );
    expect(
      zuHex(x25519(hex('4b66e9d4d1b4673c5ad22691957d6af5c11b6421e0ea01d42ca4169e7918ba0d'),
          hex('e5210f12786811d3f4b7959d0538ae2c31dbe7106fc03c3efc4cd549c715a493'))),
      '95cbde9476e8907d7aade45cb4b873f88b595a68799fa152e6f8f7647aac7957',
    );
  });

  test('X25519: Schluesselaustausch aus RFC 7748, Abschnitt 6.1', () {
    final a = hex('77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a');
    final b = hex('5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb');
    expect(zuHex(wgOeffentlichAus(a)), '8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a');
    expect(zuHex(wgOeffentlichAus(b)), 'de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f');
    final gemeinsam = '4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742';
    expect(zuHex(x25519(a, wgOeffentlichAus(b))), gemeinsam);
    expect(zuHex(x25519(b, wgOeffentlichAus(a))), gemeinsam);
  });

  test('Schluesselpaar: 32 Byte, gueltig fuer die API, reproduzierbar mit festem Zufall', () {
    final s = wgSchluesselErzeugen(Random(1));
    expect(base64.decode(s.privat).length, 32);
    expect(s.oeffentlich.length, 44);
    expect(s.oeffentlich.endsWith('='), isTrue);
    expect(wgOeffentlichGueltig(s.oeffentlich), isTrue);
    // festgelegte Bits wie bei `wg genkey`
    final k = base64.decode(s.privat);
    expect(k[0] & 7, 0);
    expect(k[31] & 128, 0);
    expect(k[31] & 64, 64);
    expect(zuHex(wgOeffentlichAus(k)), zuHex(base64.decode(s.oeffentlich)));
    // zwei Aufrufe mit dem echten Zufall ergeben verschiedene Schluessel
    expect(wgSchluesselErzeugen().privat, isNot(wgSchluesselErzeugen().privat));
  });

  test('wgOeffentlichGueltig: wie die API (44 Zeichen Base64, endet auf =)', () {
    expect(wgOeffentlichGueltig('8520f0098930a754748b7ddcb43ef75a0dbf3a0d'), isFalse);
    expect(wgOeffentlichGueltig(''), isFalse);
    expect(wgOeffentlichGueltig(base64.encode(List.filled(32, 7))), isTrue);
    expect(wgOeffentlichGueltig(base64.encode(List.filled(33, 7))), isFalse);
  });

  test('Konfiguration: eigener Schluessel an die Stelle des Platzhalters', () {
    const vorlage = '[Interface]\nPrivateKey = %PRIVATKEY%\nAddress = 100.64.99.7/32\n\n[Peer]\nPublicKey = abc=\n';
    final k = wgKonfiguration(vorlage, 'GEHEIM=');
    expect(k, contains('PrivateKey = GEHEIM='));
    expect(k, isNot(contains('%PRIVATKEY%')));
    expect(() => wgKonfiguration('[Interface]\nAddress = 1\n', 'x'), throwsFormatException);
  });
}
