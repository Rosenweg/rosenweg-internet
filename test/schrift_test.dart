// SPDX-License-Identifier: GPL-3.0-or-later
//
// Keine Zeichen, die die mitgelieferte Schrift (Roboto) nicht hat. Im Web fragt Flutter fuer
// solche Zeichen Ersatzschriften an (Noto Sans Symbols, Math, …); die liegen nicht bei und
// wuerden sonst von aussen geladen – Befund 25.12.2026: acht 404 in der Technik.
// Symbole kommen aus `Icons.*` (Material-Symbole liegen bei), sonst ein Wort.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Was Roboto sicher hat und die App braucht: Latein samt Umlauten und Akzenten, dazu diese.
const _erlaubt = '–—‘’‚“”„…•·«»‹›€°×÷±≠≤≥≈−µ§©®™½¼¾   ';

bool _ok(int c) => c <= 0x017F || _erlaubt.runes.contains(c);

void main() {
  test('lib/: nur Zeichen, die Roboto hat (keine Pfeile, Haken, Warnzeichen, Emojis)', () {
    final funde = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      final zeilen = f.readAsLinesSync();
      for (var i = 0; i < zeilen.length; i++) {
        final z = zeilen[i];
        final t = z.trimLeft();
        if (t.startsWith('//')) continue; // Kommentare sieht niemand im Browser
        // Kommentar am Zeilenende nicht mitzaehlen (grob: ab « // »)
        final k = z.indexOf(' // ');
        final code = k < 0 ? z : z.substring(0, k);
        final fremd = code.runes.where((c) => !_ok(c)).map(String.fromCharCode).toSet();
        if (fremd.isNotEmpty) funde.add('${f.path}:${i + 1}: ${fremd.join(' ')}');
      }
    }
    expect(funde, isEmpty, reason: 'Zeichen ausserhalb von Roboto – durch Icons.* oder ein Wort ersetzen:\n${funde.join('\n')}');
  });
}
