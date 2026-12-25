// SPDX-License-Identifier: GPL-3.0-or-later
//
// Gemeinsames fuer die Tests der Technik: eine Seite ueber die Navigation oeffnen (Welle D1).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Titel der Seite (wie im Menue) › ID. «Erschliessung» meint die Antraege, «Anschlüsse» die Liste.
const _ids = {
  'Aufgaben': 'aufgaben',
  'Anschlüsse': 'anschluesse',
  'Erschliessung': 'erschliessung',
  'Erschliessung (Anträge)': 'erschliessung',
  'Allgemeine Anschlüsse (Ports)': 'allgemein',
  'Feste Adressen (Fix-IP)': 'ips',
  'Eigene Netze': 'vlan',
  'Router für eigene Netze (Usernetz-Router)': 'routers',
  'IPv6 für eigene Router (/60)': 'clientrouter',
  'Von aussen erreichbar (Portweiterleitung)': 'portfreigaben',
  'Eigene Webadresse (Reverse-Proxy)': 'rp',
  'VPN-Konten': 'vpn',
  'Mail (Server und Domains)': 'mail',
  'WLAN-Passwörter': 'wlanalle',
  'Access Points': 'accesspoints',
  'Lagebild (NOC)': 'noc',
  'Wartungen': 'maint',
  'Host-Meldungen': 'pvemsg',
  'App-Versionen': 'appstand',
  'Problemmeldungen': 'problem',
  'Netzwerk': 'netzwerk',
  'Zugriffsprotokoll': 'zugriffe',
  'Verbindungsnachweis': 'verbindungen',
  'Mail-Berichte (DMARC)': 'dmarc',
};

/// Eintrag der Navigation (Seitenleiste oder Menue).
Finder tkEintrag(String titelOderId) => find.byKey(Key('tk-navi-${_ids[titelOderId] ?? titelOderId}'));

/// Am Handy: das Menue mit allen Seiten zeigen (am Desktop steht die Leiste immer da).
Future<void> tkMenue(WidgetTester t) async {
  final kopf = find.byKey(const Key('tk-navi-kopf'));
  if (kopf.evaluate().isNotEmpty) {
    await t.tap(kopf);
    await t.pumpAndSettle();
  }
}

/// Oeffnet eine Seite der Technik – am Handy zuerst das Menue.
Future<void> tkOeffnen(WidgetTester t, String titelOderId) async {
  await tkMenue(t);
  final e = tkEintrag(titelOderId);
  await t.ensureVisible(e);
  await t.pumpAndSettle();
  await t.tap(e);
  await t.pumpAndSettle();
}
