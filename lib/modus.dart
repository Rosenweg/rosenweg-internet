// SPDX-License-Identifier: GPL-3.0-or-later
//
// Schalter Einfach / Experte (Welle C, Entscheid Stefan 24.12.2026). «Einfach» ist die Vorgabe für
// alle, auch für die Technik (Stefan 25.12.2026): Alltagswörter und geführte Wege. «Experte» zeigt
// zusätzlich die Fachwörter und alle Felder. Nichts wird entfernt.
//
// Die Wahl gilt für dieses Gerät (im Browser: für diesen Browser); sie ist kein Geheimnis. Auf einem
// geteilten Telefon steht sie nach dem Wechsel der Person wieder auf «Einfach».
import 'package:flutter/foundation.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// true = Experte. Wer zuhört, baut sich bei einem Wechsel neu auf.
final ValueNotifier<bool> experte = ValueNotifier<bool>(false);

const _schluessel = 'experte';

/// Liest die gemerkte Wahl. Geht das nicht, bleibt es bei «Einfach».
Future<void> modusLaden() async {
  try {
    final sp = await AppSpeicher.app();
    experte.value = await sp.lesen(_schluessel) == true;
  } on Object catch (e) {
    Protokoll.schreiben('Modus', e);
  }
}

/// Stellt um und merkt sich die Wahl ([merken] false: nur für jetzt, z. B. nach dem Personenwechsel).
Future<void> modusSetzen(bool wert, {bool merken = true}) async {
  experte.value = wert;
  if (!merken) return;
  try {
    final sp = await AppSpeicher.app();
    await sp.schreiben(_schluessel, wert);
  } on Object catch (e) {
    Protokoll.schreiben('Modus', e);
  }
}
