// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/daten_technik_ports.dart' show tkZeit;
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/haupt.dart';
import 'technik_hilfe.dart';

/// Technik-Reiter «Mailserver/PMG»: Mail-Relays aller und Mailbox-Anträge samt Mailboxen.
void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  final geoeffnet = <Uri>[];

  Future<Attrappe> zeigen(WidgetTester t, {void Function(Attrappe a)? vorher, bool technik = true}) async {
    // schmaler als die Tabelle der Listen (tkTabelleAb): die Karten stehen untereinander
    t.view.physicalSize = const Size(690, 9000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    geoeffnet.clear();
    final a = Attrappe()..technik = technik;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(
        sitzung: s,
        inhalt: (_) => Haupt(
            sitzung: s,
            dienste: Dienste(
                vpn: SpeicherVpnSpeicher(),
                oeffnen: (u) async {
                  geoeffnet.add(u);
                  return true;
                }))));
    await t.pumpAndSettle();
    if (!technik) return a;
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')));
    await t.pumpAndSettle();
    await tkOeffnen(t, 'Mail (Server und Domains)');
    return a;
  }

  Finder inRelay(int id, String text) => find.descendant(of: find.byKey(ValueKey('relay-$id')), matching: find.text(text));
  Finder inBox(int id, String text) => find.descendant(of: find.byKey(ValueKey('mailbox-$id')), matching: find.text(text));

  Future<void> tippen(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Iterable<({String methode, String pfad, Object? koerper})> schreibend(Attrappe a) =>
      a.anfragen.where((x) => x.methode != 'GET' && (x.pfad.startsWith('/api/isp/mail-relays') || x.pfad.startsWith('/api/isp/mailbox-requests') || x.pfad == '/api/isp/admin-create-mailbox'));

  testWidgets('Uebersicht: Stand der Mailserver, Relays mit Ziel und Smarthost, Mailboxen ohne sichtbares Passwort', (t) async {
    final a = await zeigen(t);
    expect(find.descendant(of: find.byKey(const ValueKey('mail-pmg')), matching: find.text('läuft')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('mail-mailcow')), matching: find.text('läuft')), findsOneWidget);
    await tippen(t, find.text('Webmail (SOGo)'));
    expect(geoeffnet.single.toString(), 'https://mailcow.rosenweg9.ch/SOGo');

    expect(inRelay(1, 'beispiel.example'), findsOneWidget);
    expect(inRelay(1, 'bewilligt'), findsOneWidget);
    expect(inRelay(1, 'aktiv'), findsOneWidget);
    expect(inRelay(1, 'Rosenweg-managed'), findsOneWidget);
    expect(inRelay(1, 'Smarthost'), findsOneWidget);
    expect(inRelay(1, '42 versendet'), findsOneWidget);
    expect(inRelay(1, 'Besitzer: technik@example.org'), findsOneWidget);
    expect(inRelay(1, '› 100.64.2.33:25'), findsOneWidget);
    expect(inRelay(1, 'DKIM-Selector: dkim'), findsOneWidget);
    expect(inRelay(1, 'IMAPS imap.beispiel.example › 100.64.2.33:993'), findsOneWidget);
    expect(inRelay(1, 'SMTPS smtp.beispiel.example › 100.64.2.33:465'), findsOneWidget);
    expect(inRelay(1, 'Erlaubte Gruppen: r9-eigentuemer'), findsOneWidget);
    expect(inRelay(1, 'Ausgang über SMTP2GO · DKIM: geprüft · Return-Path: geprüft'), findsOneWidget);
    expect(inRelay(1, 'Zuletzt geprüft: ${tkZeit('2026-12-20T08:00:00Z')}'), findsOneWidget);
    expect(inRelay(1, 'Bewilligen'), findsNothing);
    expect(inRelay(1, 'MX prüfen'), findsNothing);
    // wartet auf die Freigabe
    expect(inRelay(3, 'wartet'), findsOneWidget);
    expect(inRelay(3, 'inaktiv'), findsOneWidget);
    expect(inRelay(3, '› mail.verein.example:2525'), findsOneWidget);
    expect(inRelay(3, 'DNS ok — Ziel wartet auf Admin-Freigabe'), findsOneWidget);
    expect(inRelay(3, 'Bewilligen'), findsOneWidget);
    expect(inRelay(3, 'MX prüfen'), findsNothing);
    // MX noch offen, Smarthost noch nicht bestaetigt: die Eintraege stehen da
    expect(inRelay(4, 'MX wird geprüft'), findsOneWidget);
    expect(inRelay(4, '› neu.example:25 · MX-Lookup'), findsOneWidget);
    expect(inRelay(4, 'Ausgang über SMTP2GO · DKIM: offen · Return-Path: offen'), findsOneWidget);
    expect(inRelay(4, 'DKIM · CNAME · s1._domainkey.neu.example › dkim.smtp2go.example'), findsOneWidget);
    expect(inRelay(4, 'MX prüfen'), findsOneWidget);

    expect(find.text('Mailbox-Anträge & Mailboxen (1 offen)'), findsOneWidget);
    expect(inBox(61, 'anna@beispiel.example'), findsOneWidget);
    expect(inBox(61, 'wartet'), findsOneWidget);
    expect(inBox(61, 'Antragsteller: anna@example.org'), findsOneWidget);
    expect(inBox(61, 'Name: Anna Beispiel · Quota: 2048 MB'), findsOneWidget);
    expect(inBox(61, 'für die Arbeit'), findsOneWidget);
    expect(inBox(61, 'Bewilligen'), findsOneWidget);
    expect(inBox(61, 'Passwort neu'), findsNothing);
    // geteilte Mailbox: das Passwort ist da, aber verdeckt
    expect(inBox(62, 'geteilt'), findsOneWidget);
    expect(inBox(62, 'Anfangspasswort (geteilte Mailbox): ••••••••'), findsOneWidget);
    expect(find.textContaining('Beispiel-Shared-1234'), findsNothing);
    expect(inBox(62, 'Passwort neu'), findsOneWidget);
    // persoenliche Mailbox: die Technik sieht das Passwort nie
    expect(inBox(63, 'auto'), findsOneWidget);
    expect(inBox(63, 'Das Anfangspasswort liegt für die Person bereit (die Technik sieht es nicht).'), findsOneWidget);
    expect(inBox(63, 'Anzeigen'), findsNothing);
    expect(inBox(64, 'abgelehnt'), findsOneWidget);
    expect(inBox(64, 'Grund: Funktionsadresse'), findsOneWidget);
    expect(inBox(64, 'Löschen'), findsNothing);
    expect(schreibend(a), isEmpty);
  });

  testWidgets('Relay genehmigen sagt, wohin danach verbunden wird; MX und Smarthost pruefen; loeschen fragt nach', (t) async {
    final a = await zeigen(t);
    await tippen(t, inRelay(3, 'Bewilligen'));
    expect(find.text('Eigene Mail-Domain bewilligen?'), findsOneWidget);
    expect(find.text('Mailfilter und TCP-Relay verbinden danach zu: mail.verein.example:2525, IMAPS 100.64.99.40:993'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);
    await tippen(t, inRelay(3, 'Bewilligen'));
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.methode, 'PUT');
    expect(schreibend(a).single.pfad, '/api/isp/mail-relays/3');
    expect(schreibend(a).single.koerper, {'approval_status': 'approved', 'active': true});
    expect(inRelay(3, 'bewilligt'), findsOneWidget);
    expect(inRelay(3, 'aktiv'), findsOneWidget);
    expect(inRelay(3, 'Bewilligen'), findsNothing);

    await tippen(t, inRelay(4, 'MX prüfen'));
    expect(find.text('MX zeigt nicht auf pmg.rosenweg4303.ch. Gefunden: 10 mx.fremd.example'), findsOneWidget);
    expect(inRelay(4, 'MX wird geprüft'), findsOneWidget);
    a.tk.mailMxStimmt = true;
    await tippen(t, inRelay(4, 'MX prüfen'));
    expect(find.text('MX stimmt – wartet auf die Bewilligung.'), findsOneWidget);
    expect(inRelay(4, 'wartet'), findsOneWidget);

    a.tk.smarthostFehler = 'SMTP2GO-Abfrage fehlgeschlagen';
    await tippen(t, inRelay(4, 'Neu prüfen'));
    expect(find.text('SMTP2GO-Abfrage fehlgeschlagen'), findsOneWidget);
    a.tk.smarthostFehler = null;
    await tippen(t, inRelay(4, 'Neu prüfen'));
    expect(schreibend(a).last.pfad, '/api/isp/mail-relays/4/smarthost/recheck');
    expect(inRelay(4, 'Ausgang über SMTP2GO · DKIM: geprüft · Return-Path: geprüft'), findsOneWidget);

    await tippen(t, inRelay(2, 'Löschen'));
    expect(find.text('Eigene Mail-Domain löschen?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.methode, 'DELETE');
    expect(schreibend(a).last.pfad, '/api/isp/mail-relays/2');
    expect(find.byKey(const ValueKey('relay-2')), findsNothing);
  });

  testWidgets('Relay erfassen und bearbeiten: Felder wie im Web, Smarthost als eigener Schritt', (t) async {
    final a = await zeigen(t);
    await tippen(t, find.text('Mail-Domain erfassen'));
    expect(find.textContaining('Im DNS der Domain muss stehen: MX 10 › pmg.rosenweg4303.ch.'), findsOneWidget);
    await tippen(t, find.text('Speichern'));
    expect(find.text('Domain und Ziel-Host sind Pflicht.'), findsOneWidget);
    expect(schreibend(a), isEmpty);
    await t.enterText(find.byKey(const ValueKey('rel-dom')), 'Beispiel.Example');
    await t.enterText(find.byKey(const ValueKey('rel-host')), 'mail.x.example');
    await tippen(t, find.text('Speichern'));
    expect(find.text('Domain bereits registriert'), findsOneWidget);

    await t.enterText(find.byKey(const ValueKey('rel-dom')), 'Garten.Example');
    await t.enterText(find.byKey(const ValueKey('rel-owner')), 'anna@example.org');
    await t.enterText(find.byKey(const ValueKey('rel-groups')), 'r9-eigentuemer, , stweg3-eigentuemer');
    await tippen(t, find.byKey(const ValueKey('rel-managed')));
    await tippen(t, find.byKey(const ValueKey('rel-smarthost')));
    // der Versanddienst antwortet nicht: das Relay ist gespeichert, der Hinweis sagt es
    a.tk.smarthostFehler = 'SMTP2GO-Abfrage fehlgeschlagen';
    await tippen(t, find.text('Speichern'));
    final neu = schreibend(a).where((x) => x.methode == 'POST' && x.pfad == '/api/isp/mail-relays').last;
    expect(neu.koerper, {
      'domain': 'garten.example', 'target_host': 'mail.x.example', 'target_port': 25, 'target_use_mx': false, 'dkim_selector': null, 'owner_email': 'anna@example.org',
      'notizen': null, 'imap_sni_hostname': null, 'imap_host': null, 'imap_port': 993, 'smtps_sni_hostname': null, 'smtps_host': null, 'smtps_port': 465,
      'mailcow_managed': true, 'allowed_groups': ['r9-eigentuemer', 'stweg3-eigentuemer'],
    });
    expect(schreibend(a).last.pfad, '/api/isp/mail-relays/10/smarthost');
    expect(schreibend(a).last.koerper, {'enable': true});
    expect(find.text('Gespeichert. Der Versand über den Rosenweg (Smarthost) liess sich aber nicht umschalten: SMTP2GO-Abfrage fehlgeschlagen'), findsOneWidget);
    // auch fuer die Technik entscheidet die DNS-Pruefung
    expect(inRelay(10, 'MX wird geprüft'), findsOneWidget);
    expect(inRelay(10, 'Besitzer: anna@example.org'), findsOneWidget);
    expect(inRelay(10, 'Smarthost'), findsNothing);

    a.tk.smarthostFehler = null;
    await tippen(t, inRelay(1, 'Bearbeiten'));
    expect(find.text('Eigene Mail-Domain bearbeiten (Mail-Relay)'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const ValueKey('rel-imap-host'))).controller!.text, '100.64.2.33');
    await t.enterText(find.byKey(const ValueKey('rel-port')), '2525');
    await tippen(t, find.byKey(const ValueKey('rel-smarthost')));
    final vorher = schreibend(a).length;
    await tippen(t, find.text('Speichern'));
    final danach = schreibend(a).skip(vorher).toList();
    expect(danach.map((x) => '${x.methode} ${x.pfad}'), ['PUT /api/isp/mail-relays/1', 'POST /api/isp/mail-relays/1/smarthost']);
    expect((danach[0].koerper as Map)['target_port'], 2525);
    expect((danach[0].koerper as Map)['allowed_groups'], ['r9-eigentuemer']);
    expect(danach[1].koerper, {'enable': false});
    expect(inRelay(1, '› 100.64.2.33:2525'), findsOneWidget);
    expect(inRelay(1, 'Smarthost'), findsNothing);
  });

  testWidgets('Mailbox bewilligen und ablehnen: persoenlich ohne Passwort fuer die Technik', (t) async {
    final a = await zeigen(t, vorher: (a) => a.tk.mailboxen.add({...a.tk.mailboxen.firstWhere((m) => m['id'] == 64), 'id': 65, 'local_part': 'verwaltung', 'status': 'pending', 'approval_reason': null}));
    expect(find.text('Mailbox-Anträge & Mailboxen (2 offen)'), findsOneWidget);
    await tippen(t, inBox(61, 'Bewilligen'));
    expect(find.text('Mailbox bewilligen?'), findsOneWidget);
    expect(find.text('Das Anfangspasswort liegt danach für die Person unter «Mail» bereit; die Technik sieht es nicht.'), findsOneWidget);
    // der Mailserver antwortet nicht: sein Satz, der Antrag bleibt offen
    a.tk.mailcowFehler = 'Mailcow-Provisionierung fehlgeschlagen';
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Mailcow-Provisionierung fehlgeschlagen'), findsOneWidget);
    expect(inBox(61, 'wartet'), findsOneWidget);

    a.tk.mailcowFehler = null;
    await tippen(t, inBox(61, 'Bewilligen'));
    await t.enterText(find.widgetWithText(TextField, 'Notiz (optional)'), 'geprüft');
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Bewilligen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.pfad, '/api/isp/mailbox-requests/61/approve');
    expect(schreibend(a).last.koerper, {'reason': 'geprüft'});
    expect(find.text('Mailbox anna@beispiel.example angelegt. Das Anfangspasswort liegt für die Person bereit.'), findsOneWidget);
    expect(inBox(61, 'läuft'), findsOneWidget);
    expect(inBox(61, 'Anzeigen'), findsNothing);
    expect(find.text('Mailbox-Anträge & Mailboxen (1 offen)'), findsOneWidget);

    await tippen(t, inBox(65, 'Ablehnen'));
    expect(find.text('Mailbox-Antrag ablehnen?'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Grund der Ablehnung'), 'Funktionsadresse');
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.pfad, '/api/isp/mailbox-requests/65/reject');
    expect(schreibend(a).last.koerper, {'reason': 'Funktionsadresse'});
    expect(inBox(65, 'abgelehnt'), findsOneWidget);
    expect(inBox(65, 'Grund: Funktionsadresse'), findsOneWidget);
    expect(find.text('Mailbox-Anträge & Mailboxen'), findsOneWidget);
  });

  testWidgets('Geteilte Mailbox: Passwort nur auf Tipp, neu setzen, verbergen, loeschen', (t) async {
    final a = await zeigen(t);
    await tippen(t, inBox(62, 'Anzeigen'));
    expect(find.text('Beispiel-Shared-1234'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Fertig'));
    await t.pumpAndSettle();
    expect(find.textContaining('Beispiel-Shared-1234'), findsNothing);
    expect(schreibend(a), isEmpty);

    await tippen(t, inBox(62, 'Passwort neu'));
    expect(find.text('Passwort zurücksetzen?'), findsOneWidget);
    expect(find.text('Im Mailserver wird sofort ein neues Passwort gesetzt; das bisherige gilt nicht mehr.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Zurücksetzen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.pfad, '/api/isp/mailbox-requests/62/reset-password');
    expect(find.text('Beispiel-Zurueck-9753'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Fertig'));
    await t.pumpAndSettle();
    expect(find.textContaining('Beispiel-Zurueck-9753'), findsNothing);

    // persoenliche Mailbox: neues Passwort geht nur an die Person
    await tippen(t, inBox(63, 'Passwort neu'));
    expect(find.text('Das neue Passwort liegt danach für die Person unter «Mail» bereit; die Technik sieht es nicht.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Zurücksetzen'));
    await t.pumpAndSettle();
    expect(find.text('Passwort gesetzt. Die Person sieht es unter «Mail».'), findsOneWidget);
    expect(find.textContaining('Beispiel-Zurueck'), findsNothing);

    await tippen(t, inBox(62, 'Notiert – verbergen'));
    expect(find.text('Passwort hier nicht mehr zeigen?'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Nicht mehr zeigen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.pfad, '/api/isp/mailbox-requests/62/clear-password');
    expect(inBox(62, 'Anzeigen'), findsNothing);

    await tippen(t, inBox(62, 'Löschen'));
    expect(find.text('Mailbox und Antrag löschen?'), findsOneWidget);
    expect(find.text('Die Mailbox wird im Mailserver (Mailcow) gelöscht.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Löschen'));
    await t.pumpAndSettle();
    expect(schreibend(a).last.methode, 'DELETE');
    expect(schreibend(a).last.pfad, '/api/isp/mailbox-requests/62');
    expect(find.byKey(const ValueKey('mailbox-62')), findsNothing);
  });

  testWidgets('Mailbox direkt erstellen: geteilt zeigt das Passwort einmal, mit Person nicht', (t) async {
    final a = await zeigen(t);
    await tippen(t, find.text('Mailbox direkt erstellen'));
    expect(find.textContaining('Ohne Person ist es eine geteilte Mailbox'), findsOneWidget);
    await tippen(t, find.text('Erstellen'));
    expect(find.text('Domain und Adresse vor dem @ sind Pflicht.'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('acm-local')), 'carla');
    await tippen(t, find.text('Erstellen'));
    expect(find.text('Diese Mailbox existiert bereits'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('acm-local')), 'Hauswart');
    await t.enterText(find.byKey(const ValueKey('acm-name')), 'Hauswart Rosenweg 9');
    await tippen(t, find.text('Erstellen'));
    expect(schreibend(a).last.pfad, '/api/isp/admin-create-mailbox');
    expect(schreibend(a).last.koerper, {'relay_id': 1, 'local_part': 'Hauswart', 'full_name': 'Hauswart Rosenweg 9', 'assigned_user_email': null, 'quota_mb': 1024, 'notizen': null});
    expect(find.text('Beispiel-Direkt-2468'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Fertig'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('mailbox-70')), findsOneWidget);
    expect(inBox(70, 'hauswart@beispiel.example'), findsOneWidget);
    expect(inBox(70, 'geteilt'), findsOneWidget);

    // mit Person: aus den Treffern waehlen
    await tippen(t, find.text('Mailbox direkt erstellen'));
    await t.enterText(find.byKey(const ValueKey('acm-local')), 'bruno');
    await t.enterText(find.byKey(const ValueKey('acm-user')), 'bru');
    await t.pumpAndSettle();
    expect(a.anfragen.last.pfad, '/api/isp/user-search?q=bru');
    await tippen(t, find.byKey(const ValueKey('acm-treffer-bruno@example.org')));
    expect(t.widget<TextField>(find.byKey(const ValueKey('acm-user'))).controller!.text, 'bruno@example.org');
    await t.enterText(find.byKey(const ValueKey('acm-quota')), '4096');
    await tippen(t, find.text('Erstellen'));
    expect((schreibend(a).last.koerper as Map)['assigned_user_email'], 'bruno@example.org');
    expect((schreibend(a).last.koerper as Map)['quota_mb'], 4096);
    expect(find.text('Mailbox bruno@beispiel.example angelegt. Das Anfangspasswort liegt für die zugeordnete Person bereit.'), findsOneWidget);
    expect(find.textContaining('Beispiel-Direkt'), findsNothing);
    expect(inBox(71, 'Antragsteller: technik@example.org · zugeordnet: bruno@example.org'), findsOneWidget);
  });

  testWidgets('403 vom Server oder nur die eigenen Eintraege: ruhiger Hinweis statt Listen', (t) async {
    final a = await zeigen(t, vorher: (a) => a.erzwungenImmer['GET /api/isp/mailbox-requests'] = (status: 403, json: {'error': 'Nur Technik/Präsident'}));
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    expect(find.byKey(const ValueKey('relay-1')), findsNothing);
    expect(find.text('Mailbox direkt erstellen'), findsNothing);
    // die Rolle wurde entzogen: der Server gibt dann nur noch die eigenen Relays (kein 403)
    a.erzwungenImmer.clear();
    a.erzwungen['GET /api/isp/mail-relays'] = (status: 200, json: {'mail_relays': <Object>[], 'is_admin': false});
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Keine Berechtigung: Dieser Bereich ist nur für Technik und Präsident.'), findsOneWidget);
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('relay-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('mailbox-61')), findsOneWidget);
  });

  testWidgets('Bewohner: kein Technik-Bereich, keine Abfrage der Technik-Listen', (t) async {
    final a = await zeigen(t, technik: false);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('Technik')), findsNothing);
    expect(find.text('Mail (Server und Domains)'), findsNothing);
    expect(a.anfragen.where((x) => x.pfad == '/api/isp/mailbox-requests' || x.pfad.startsWith('/api/isp/user-search')), isEmpty);
  });
}
