// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_internet/app.dart';
import 'package:rosenweg_internet/attrappe.dart';
import 'package:rosenweg_internet/daten.dart';
import 'package:rosenweg_internet/daten_technik_aufgaben.dart';
import 'package:rosenweg_internet/daten_technik_ports.dart';
import 'package:rosenweg_internet/dienste.dart';
import 'package:rosenweg_internet/seiten/technik.dart';
import 'package:rosenweg_internet/seiten/technik_aufgaben.dart';

/// Alle Abrufe, aus denen die Aufgaben entstehen.
const _quellen = [
  '/api/isp/erschliessung',
  '/api/isp/vlan-requests',
  '/api/isp/portfreigaben',
  '/api/isp/ipv6-client',
  '/api/isp/allgemeine-ports',
  '/api/isp/mailbox-requests',
  '/api/isp/reverse-proxy',
  '/api/isp/mail-relays',
];

/// Die offenen Antraege der Attrappe, aelteste zuerst (nach `created_at`).
const _erwartet = [
  'mailDomain-3',
  'webadresse-72',
  'allgemein-81',
  'netz-13',
  'erschliessung-71',
  'erschliessung-72',
  'ipv6-61',
  'mailbox-61',
  'portweiterleitung-91',
  'allgemein-82',
  'portweiterleitung-92', // Einrichten gescheitert: braucht die Technik auch
];

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  late List<String> geoeffnet;
  late List<int?> gemeldet;

  /// Die Seite «Aufgaben» allein, angemeldet als Technik.
  Future<Attrappe> zeigen(WidgetTester t, {Size groesse = const Size(800, 4000), void Function(Attrappe a)? vorher}) async {
    t.view.physicalSize = groesse;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    geoeffnet = [];
    gemeldet = [];
    final a = Attrappe()..technik = true;
    vorher?.call(a);
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(RosenwegRahmen(
      sitzung: s,
      inhalt: (_) => Scaffold(
        body: TkAufgabenSeite(
          api: IspApi(s.api, gruppen: () => const ['Technik']),
          dienste: Dienste(vpn: SpeicherVpnSpeicher()),
          zurSeite: geoeffnet.add,
          offen: gemeldet.add,
        ),
      ),
    ));
    await t.pumpAndSettle();
    a.anfragen.clear();
    return a;
  }

  Finder karte(String artId) => find.byKey(ValueKey('aufgabe-$artId'));
  Finder inKarte(String artId, String text) => find.descendant(of: karte(artId), matching: find.text(text));

  Iterable<({String methode, String pfad, Object? koerper})> schreibend(Attrappe a) => a.anfragen.where((x) => x.methode != 'GET' && x.pfad.startsWith('/api/isp/'));

  test('Daten: Liste quer durch, aelteste zuerst, ohne Datum am Schluss; Zusatz fuer die Dialoge', () async {
    final a = Attrappe()..technik = true;
    final api = IspApi(RosenwegApi(a));
    var d = await api.tkAufgaben(nurTechnik: true);
    expect([for (final x in d.liste) '${x.art.name}-${x.id}'], _erwartet);
    expect(d.nichtGeladen, isEmpty);
    expect(d.nichtsGeladen, isFalse);
    expect(d.liste.every((x) => x.seit != null), isTrue);
    expect(d.zusatz.haeuser, [9, 11, 13, 0]);
    expect(d.zusatz.router.map((r) => r.id), [1, 2], reason: 'nur aktive Router stehen zur Wahl');
    expect(d.zusatz.allgemein!.ports.length, 2);
    final pf = d.liste.firstWhere((x) => x.art == TkAufgabeArt.portweiterleitung);
    expect(pf.roh, isA<TkPortfreigabe>());
    expect(pf.was, 'Kamera Keller · 100.64.139.21:8080 TCP · nur für Nachbarn im Rosenweg');
    expect(pf.wer, 'nora.neu@example.org · 13.EG.2');
    expect(d.liste.firstWhere((x) => x.art == TkAufgabeArt.mailbox).was, 'anna@beispiel.example · Anna Beispiel');

    // Die Portweiterleitung 92, deren Einrichten scheiterte, braucht die Technik («Erneut einrichten»).
    // Die Weiterleitung, deren DNS noch geprueft wird, wartet nicht auf die Technik.
    expect(d.liste.firstWhere((x) => x.art == TkAufgabeArt.portweiterleitung && x.id == 92).was, startsWith('Einrichten gescheitert: Webserver Büro'));
    expect(d.jeSeite['portfreigaben'], 2);
    expect(d.seitenUnbekannt, isEmpty);
    expect(d.liste.any((x) => x.art == TkAufgabeArt.weiterleitung), isFalse);
    a.tk.umleitungen.firstWhere((u) => u['id'] == 82)['approval_status'] = 'pending_admin';
    // Schickt der Server kein Datum, steht der Antrag am Schluss – erfunden wird nichts
    a.tk.netzAntraege.firstWhere((n) => n['id'] == 13).remove('created_at');
    d = await api.tkAufgaben(nurTechnik: true);
    expect([for (final x in d.liste) '${x.art.name}-${x.id}'], [
      for (final e in _erwartet)
        if (e != 'netz-13') e,
      'netz-13',
      'weiterleitung-82',
    ]);
    expect(d.liste.last.seit, isNull);
    expect(d.liste.last.was, 'kurz.verein.example/los · Ziel https://verein.example/anmeldung');
  });

  test('Daten: eine scheiternde Quelle steht in nichtGeladen, der Rest bleibt; nichts geladen = keine Zahl', () async {
    final a = Attrappe()..technik = true;
    final api = IspApi(RosenwegApi(a));
    a.erzwungen['GET /api/isp/reverse-proxy'] = (status: 500, json: {'error': 'kaputt'});
    a.erzwungen['GET /api/isp/client-vlan-routers'] = (status: 500, json: {'error': 'kaputt'});
    var d = await api.tkAufgaben(nurTechnik: true);
    // ein Abruf fuer Webadressen und Weiterleitungen: beide fehlen
    expect(d.nichtGeladen, ['Eigene Webadresse', 'Webadresse weiterleiten']);
    expect([for (final x in d.liste) '${x.art.name}-${x.id}'], [
      for (final e in _erwartet)
        if (e != 'webadresse-72') e,
    ]);
    expect(d.zusatz.router, isEmpty, reason: 'ohne Router-Liste bleiben die eigenen Netze in der Liste');
    expect(d.nichtsGeladen, isFalse);

    for (final q in _quellen) {
      a.erzwungen['GET $q'] = (status: 403, json: {'error': 'Nur Technik/Präsident'});
    }
    d = await api.tkAufgaben(nurTechnik: false);
    expect(d.liste, isEmpty);
    expect(d.nichtsGeladen, isTrue);
    expect(d.fehler, isA<KeineBerechtigung>());
    expect(d.nichtGeladen, [for (final art in TkAufgabeArt.values) art.titel]);
  });

  test('Arten: Titel aus der Wortliste und die Seite dazu; «seit» in Worten', () {
    expect({for (final a in TkAufgabeArt.values) a.name: a.titel}, {
      'erschliessung': 'Anschluss (Erschliessung)',
      'netz': 'Eigenes Netz',
      'portweiterleitung': 'Von aussen erreichbar (Portweiterleitung)',
      'ipv6': 'IPv6 für eigenen Router',
      'allgemein': 'Gerät an einem allgemeinen Anschluss',
      'mailbox': 'Mailbox',
      'webadresse': 'Eigene Webadresse',
      'weiterleitung': 'Webadresse weiterleiten',
      'mailDomain': 'Eigene Mail-Domain',
    });
    expect([for (final a in TkAufgabeArt.values) a.seiteId], ['erschliessung', 'vlan', 'portfreigaben', 'clientrouter', 'allgemein', 'mail', 'rp', 'rp', 'mail']);

    final jetzt = DateTime(2026, 12, 25, 9);
    expect(tkSeitText(null, jetzt: jetzt), 'Datum unbekannt');
    expect(tkSeitText(DateTime(2026, 12, 25, 1), jetzt: jetzt), 'seit heute');
    expect(tkSeitText(DateTime(2026, 12, 24, 23, 50), jetzt: jetzt), 'seit gestern');
    expect(tkSeitText(DateTime(2026, 12, 20, 12), jetzt: jetzt), 'seit 5 Tagen');
    expect(tkSeitText(DateTime(2026, 11, 2, 12), jetzt: jetzt), 'seit 02.11.2026');
  });

  testWidgets('Liste quer durch, aelteste zuoberst, mit den passenden Knoepfen; die Zahl wird gemeldet', (t) async {
    await zeigen(t);
    expect(find.text('Hier stehen alle Anträge, die auf die Technik warten – die ältesten zuoberst.'), findsOneWidget);
    for (final e in _erwartet) {
      expect(karte(e), findsOneWidget, reason: e);
      expect(t.widget(karte(e)), isA<Card>(), reason: 'schmal: Karten');
    }
    final hoehen = [for (final e in _erwartet) t.getTopLeft(karte(e)).dy];
    expect(hoehen, [...hoehen]..sort(), reason: 'aelteste zuoberst');
    expect(gemeldet.last, 11);

    expect(inKarte('portweiterleitung-91', 'Von aussen erreichbar (Portweiterleitung)'), findsOneWidget);
    expect(inKarte('portweiterleitung-91', 'Kamera Keller · 100.64.139.21:8080 TCP · nur für Nachbarn im Rosenweg'), findsOneWidget);
    expect(inKarte('portweiterleitung-91', 'nora.neu@example.org · 13.EG.2'), findsOneWidget);
    expect(find.descendant(of: karte('portweiterleitung-91'), matching: find.textContaining('seit ')), findsOneWidget);
    for (final e in ['portweiterleitung-91', 'netz-13', 'allgemein-81', 'mailbox-61', 'ipv6-61']) {
      expect(inKarte(e, 'Bewilligen'), findsOneWidget, reason: e);
      expect(inKarte(e, 'Ablehnen'), findsOneWidget, reason: e);
      expect(inKarte(e, 'Zur Seite'), findsOneWidget, reason: e);
    }
    // Erschliessung: «abschliessen» geht erst, wenn der Anschluss steht – das macht die Seite
    expect(inKarte('erschliessung-71', 'Bewilligen'), findsNothing);
    expect(inKarte('erschliessung-71', 'Ablehnen'), findsOneWidget);
    expect(inKarte('erschliessung-71', 'Zur Seite'), findsOneWidget);
    // Webadressen und Mail-Domains kennt die Seite nur mit Bewilligen und Löschen
    for (final e in ['webadresse-72', 'mailDomain-3']) {
      expect(inKarte(e, 'Bewilligen'), findsOneWidget, reason: e);
      expect(inKarte(e, 'Ablehnen'), findsNothing, reason: e);
    }
  });

  testWidgets('Breit: Zeilen mit Spalten statt Karten', (t) async {
    await zeigen(t, groesse: const Size(1400, 3000));
    for (final kopf in ['Art', 'Was', 'Wer', 'Seit']) {
      expect(find.text(kopf), findsOneWidget, reason: kopf);
    }
    for (final e in _erwartet) {
      expect(karte(e), findsOneWidget, reason: e);
      expect(t.widget(karte(e)), isNot(isA<Card>()), reason: 'breit: Zeilen');
    }
    final hoehen = [for (final e in _erwartet) t.getTopLeft(karte(e)).dy];
    expect(hoehen, [...hoehen]..sort());
    expect(inKarte('mailbox-61', 'Bewilligen'), findsOneWidget);
    expect(t.getSize(karte('mailbox-61')).width, greaterThan(1200), reason: 'die Seite nutzt die ganze Breite');
  });

  testWidgets('Ablehnen schickt den Aufruf der Art und laedt neu', (t) async {
    final a = await zeigen(t);
    await t.tap(inKarte('mailbox-61', 'Ablehnen'));
    await t.pumpAndSettle();
    expect(find.text('Mailbox-Antrag ablehnen?'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Adresse ist schon vergeben');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.pfad, '/api/isp/mailbox-requests/61/reject');
    expect((schreibend(a).single.koerper as Map)['reason'], 'Adresse ist schon vergeben');
    expect(karte('mailbox-61'), findsNothing);
    expect(gemeldet.last, 10);

    // Erschliessung: derselbe Dialog wie auf der Seite, der Grund ist Pflicht
    a.anfragen.clear();
    await t.tap(inKarte('erschliessung-71', 'Ablehnen'));
    await t.pumpAndSettle();
    expect(find.text('Antrag ablehnen?'), findsOneWidget);
    expect(find.textContaining('Erschliessung 13.2.1 von hans.beispiel@example.org ablehnen.'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty, reason: 'ohne Grund geht nichts an den Server');
    await t.enterText(find.byType(TextField), 'Leerrohr fehlt');
    await t.pump();
    await t.tap(find.widgetWithText(FilledButton, 'Ablehnen'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.pfad, '/api/isp/erschliessung/71/ablehnen');
    expect((schreibend(a).single.koerper as Map)['grund'], 'Leerrohr fehlt');
    expect(karte('erschliessung-71'), findsNothing);
    expect(karte('erschliessung-72'), findsOneWidget);
    expect(gemeldet.last, 9);
  });

  testWidgets('Ablehnen abgebrochen: nichts geht an den Server', (t) async {
    final a = await zeigen(t);
    await t.tap(inKarte('portweiterleitung-91', 'Ablehnen'));
    await t.pumpAndSettle();
    expect(find.text('Portweiterleitung ablehnen?'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);
    expect(karte('portweiterleitung-91'), findsOneWidget);
  });

  testWidgets('Bewilligen oeffnet den Dialog der Seite: Portweiterleitung mit der Haeuserwahl', (t) async {
    final a = await zeigen(t);
    await t.tap(inKarte('portweiterleitung-91', 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Portweiterleitung #91 bewilligen'), findsOneWidget);
    expect(find.textContaining('Das Gerät ist dann aus den gewählten Häusern erreichbar.'), findsOneWidget);
    expect(t.widget<FilterChip>(find.byKey(const ValueKey('pf-haus-13'))).selected, isTrue);
    expect(t.widget<FilterChip>(find.byKey(const ValueKey('pf-haus-9'))).selected, isFalse);
    await t.tap(find.byKey(const ValueKey('pf-haus-0')));
    await t.pump();
    await t.tap(find.text('Bewilligen und einrichten'));
    await t.pumpAndSettle();
    expect(schreibend(a).single.pfad, '/api/isp/portfreigaben/91/bewilligen');
    expect(schreibend(a).single.koerper, {
      'quell_haeuser': [13, 0],
    });
    expect(find.text('Portweiterleitung #91 bewilligen'), findsNothing);
    expect(karte('portweiterleitung-91'), findsNothing, reason: 'nach dem Bewilligen neu geladen');
    expect(gemeldet.last, 10);
  });

  testWidgets('Bewilligen: eigenes Netz, allgemeiner Anschluss und IPv6 oeffnen ihre Dialoge', (t) async {
    final a = await zeigen(t);
    await t.tap(inKarte('netz-13', 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Antrag #13 bewilligen'), findsOneWidget);
    expect(find.byKey(const ValueKey('ap-vlan')), findsOneWidget);
    expect(find.byKey(const ValueKey('ap-router')), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();

    await t.tap(inKarte('allgemein-81', 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Gerät bewilligen'), findsOneWidget);
    expect(find.text('Allgemeiner Anschluss'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();

    // IPv6: der Next Hop ist der Vorschlag des Servers (von UniFi gesehen) und steht in der Rueckfrage
    await t.tap(inKarte('ipv6-61', 'Bewilligen'));
    await t.pumpAndSettle();
    expect(find.text('Antrag #61 bewilligen?'), findsOneWidget);
    expect(find.textContaining('Auf der UDM wird die Route dafür an 2a02:16a:1400:9:da3a:ddff:fe10:2031 angelegt.'), findsOneWidget);
    await t.tap(find.text('Abbrechen'));
    await t.pumpAndSettle();
    expect(schreibend(a), isEmpty);
  });

  testWidgets('IPv6 ohne verlaesslichen Next Hop: kein Bewilligen in der Liste, nur zur Seite', (t) async {
    await zeigen(t, vorher: (a) => (a.tk.v6Geraete[1]![1]['vorschlag'] as Map)['quelle'] = 'berechnet-eui64');
    expect(karte('ipv6-61'), findsOneWidget);
    expect(inKarte('ipv6-61', 'Bewilligen'), findsNothing);
    expect(inKarte('ipv6-61', 'Ablehnen'), findsOneWidget);
    expect(inKarte('ipv6-61', 'Zur Seite'), findsOneWidget);
  });

  testWidgets('Eine Quelle scheitert: Warnzeile, der Rest bleibt; «Nochmals versuchen» holt sie nach', (t) async {
    await zeigen(t, vorher: (a) => a.erzwungen['GET /api/isp/portfreigaben'] = (status: 500, json: {'error': 'kaputt'}));
    expect(find.textContaining('Von aussen erreichbar (Portweiterleitung) liess sich nicht laden.'), findsOneWidget);
    expect(karte('portweiterleitung-91'), findsNothing);
    for (final e in _erwartet.where((e) => !e.startsWith('portweiterleitung-'))) {
      expect(karte(e), findsOneWidget, reason: e);
    }
    expect(gemeldet.last, 9);
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(find.textContaining('liess sich nicht laden.'), findsNothing);
    expect(karte('portweiterleitung-91'), findsOneWidget);
    expect(gemeldet.last, 11);
  });

  testWidgets('Nichts liess sich laden: keine Zahl, ruhiger Hinweis statt Liste', (t) async {
    await zeigen(t, vorher: (a) {
      for (final q in _quellen) {
        a.erzwungen['GET $q'] = (status: 403, json: {'error': 'Nur Technik/Präsident'});
      }
    });
    expect(gemeldet.last, isNull);
    expect(find.byType(TkFehler), findsOneWidget);
    expect(find.textContaining('Keine Berechtigung'), findsOneWidget);
    await t.tap(find.text('Nochmals versuchen'));
    await t.pumpAndSettle();
    expect(gemeldet.last, 11);
    expect(karte('netz-13'), findsOneWidget);
  });

  testWidgets('Nichts offen: ein Satz statt einer leeren Liste', (t) async {
    await zeigen(t, vorher: (a) {
      for (final liste in [a.tk.erschl, a.tk.netzAntraege, a.tk.pf, a.tk.v6, a.tk.antraege, a.tk.mailboxen, a.tk.routen, a.tk.umleitungen, a.tk.mailRelays]) {
        liste.clear();
      }
    });
    expect(find.text('Nichts offen. Alle Anträge sind entschieden.'), findsOneWidget);
    expect(gemeldet.last, 0);
  });

  testWidgets('«Zur Seite» nennt die Seite der Art', (t) async {
    await zeigen(t);
    await t.tap(inKarte('portweiterleitung-91', 'Zur Seite'));
    await t.tap(inKarte('mailDomain-3', 'Zur Seite'));
    await t.tap(inKarte('webadresse-72', 'Zur Seite'));
    await t.tap(inKarte('erschliessung-72', 'Zur Seite'));
    await t.tap(inKarte('netz-13', 'Zur Seite'));
    await t.tap(inKarte('ipv6-61', 'Zur Seite'));
    await t.tap(inKarte('allgemein-82', 'Zur Seite'));
    expect(geoeffnet, ['portfreigaben', 'mail', 'rp', 'erschliessung', 'vlan', 'clientrouter', 'allgemein']);
  });
}
