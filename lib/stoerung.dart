// SPDX-License-Identifier: GPL-3.0-or-later
import 'daten.dart';
import 'speedtest.dart';

/// Wo Stoerungen gemeldet werden: Rosenweg Reparatur, Kategorie `netzwerk` (Entscheid
/// Stefan 28.11.2026). Auf Android und iOS oeffnet der Link die App, sonst die Web-Seite;
/// beide belegen Kategorie und Text vor, soweit sie `kategorie` und `text` kennen.
const reparaturAdresse = 'https://pwa.rosenweg4303.ch/reparatur/';

String _zeit(DateTime t) =>
    '${t.day.toString().padLeft(2, '0')}.${t.month.toString().padLeft(2, '0')}. ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String _zahl(double? v) => v == null ? '–' : (v < 10 ? v.toStringAsFixed(1) : v.toStringAsFixed(0)).replaceAll('.', ',');

/// Text der Meldung: was die Person gesehen hat, plus Anschluss und letzte Messung.
String stoerungsText({Anschluss? anschluss, Messung? messung}) {
  final z = <String>['Internet-Störung.'];
  if (anschluss != null) {
    z.add('Anschluss: ${anschluss.name}${anschluss.vlan != null ? ' (VLAN ${anschluss.vlan})' : ''}, Zustand: ${anschluss.zustandText}.');
  }
  if (messung != null) {
    z.add('Messung ${_zeit(messung.zeit)}${messung.verbindung != null ? ' (${messung.verbindung})' : ''}: '
        '${_zahl(messung.downMbps)} Mbit/s runter, ${_zahl(messung.upMbps)} rauf, Ping ${_zahl(messung.pingMs)} ms.');
  }
  z.add('Was geht nicht: ');
  return z.join('\n');
}

Uri stoerungsUri({Anschluss? anschluss, Messung? messung}) => Uri.parse(reparaturAdresse).replace(queryParameters: {
      'kategorie': 'netzwerk',
      'text': stoerungsText(anschluss: anschluss, messung: messung),
    });
