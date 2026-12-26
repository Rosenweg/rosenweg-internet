// SPDX-License-Identifier: GPL-3.0-or-later
//
// Technik-Sicht, Seite «Aufgaben» (Welle D1): alle offenen Antraege quer durch die Bereiche in EINER
// Liste, die aeltesten zuoberst. Keine eigene Abfrage beim Server: die Liste entsteht aus den
// vorhandenen Abrufen der einzelnen Seiten. Faellt einer aus, fehlt nur sein Teil.
import 'daten.dart';
import 'daten_technik.dart';
import 'daten_technik_mail.dart';
import 'daten_technik_netze.dart';
import 'daten_technik_ports.dart';
import 'daten_technik_v6.dart';
import 'daten_technik_web.dart';
import 'texte.dart';

/// Art eines Antrags, ueber den die Technik entscheidet.
enum TkAufgabeArt {
  erschliessung,
  netz,
  portweiterleitung,
  ipv6,
  allgemein,
  mailbox,
  webadresse,
  weiterleitung,
  mailDomain;

  /// So heisst die Art in der Liste – die Woerter der Wortliste.
  String get titel => switch (this) {
        erschliessung => mitFachImmer(Wort.anschluss, 'Erschliessung'),
        netz => Wort.eigenesNetz,
        portweiterleitung => mitFachImmer(Wort.vonAussenKurz, Wort.vonAussenFach),
        ipv6 => 'IPv6 für eigenen Router',
        allgemein => Wort.allgemeinerAnschluss,
        mailbox => 'Mailbox',
        webadresse => Wort.webadresse,
        weiterleitung => Wort.umleitung,
        mailDomain => Wort.mailDomain,
      };

  /// Seite der Technik, auf der die Antraege dieser Art stehen (ID wie bei den bisherigen Reitern).
  String get seiteId => switch (this) {
        erschliessung => 'erschliessung',
        netz => 'vlan',
        portweiterleitung => 'portfreigaben',
        ipv6 => 'clientrouter',
        allgemein => 'allgemein',
        mailbox || mailDomain => 'mail',
        webadresse || weiterleitung => 'rp',
      };
}

/// Ein offener Antrag in der Aufgabenliste.
class TkAufgabe {
  const TkAufgabe({required this.art, required this.id, required this.was, required this.roh, this.wer, this.seit});
  final TkAufgabeArt art;
  final int id;

  /// Worum es geht, in einer Zeile.
  final String was;

  /// Person und Wohnung, soweit der Antrag sie nennt.
  final String? wer;

  /// Wann der Antrag gestellt wurde (`created_at` des Servers); null, wenn er nichts Lesbares schickt.
  final DateTime? seit;

  /// Der Antrag selbst ([TkErschlAntrag], [TkNetzAntrag], [TkPortfreigabe], [TkV6Antrag], [TkAllgAntrag],
  /// [TkMailbox], [TkRoute], [TkUmleitung] oder [TkMailRelay]) – fuer die Dialoge der Seiten.
  final Object roh;
}

/// Was die Dialoge «Bewilligen» ausser dem Antrag brauchen – kommt aus denselben Abrufen wie die Liste.
class TkAufgabenZusatz {
  const TkAufgabenZusatz({this.haeuser = const [], this.router = const [], this.allgemein});

  /// Waehlbare Quell-Haeuser einer Portweiterleitung.
  final List<int> haeuser;

  /// Aktive Router fuer eigene Netze; leer, wenn sich die Liste nicht laden liess (wie auf der Seite).
  final List<TkRouter> router;

  /// Allgemeine Anschluesse samt Geraeten; null, wenn sich die Quelle nicht laden liess.
  final TkAllgDaten? allgemein;
}

class TkAufgaben {
  const TkAufgaben({
    this.liste = const [],
    this.nichtGeladen = const [],
    this.gescheitert = const {},
    this.zusatz = const TkAufgabenZusatz(),
    this.nichtsGeladen = false,
    this.fehler,
  });

  /// Aelteste zuerst; Antraege ohne Datum am Schluss.
  final List<TkAufgabe> liste;

  /// Titel der Arten, deren Abruf scheiterte ([TkAufgabeArt.titel]); ihre Antraege fehlen in [liste].
  final List<String> nichtGeladen;

  /// Dieselben Arten wie [nichtGeladen], als Art.
  final Set<TkAufgabeArt> gescheitert;
  final TkAufgabenZusatz zusatz;

  /// Kein einziger Abruf ging: es gibt keine Zahl offener Aufgaben.
  final bool nichtsGeladen;

  /// Der erste Fehler eines Abrufs (fuer die Anzeige, wenn gar nichts ging).
  final Object? fehler;

  /// Offene Aufgaben je Seite der Technik ([TkAufgabeArt.seiteId]) – fuer die Zaehler der Navigation.
  /// Seiten, von denen eine Art nicht geladen werden konnte, fehlen (siehe [seitenUnbekannt]).
  Map<String, int> get jeSeite {
    final m = <String, int>{
      for (final a in TkAufgabeArt.values)
        if (!seitenUnbekannt.contains(a.seiteId)) a.seiteId: 0,
    };
    for (final a in liste) {
      if (m.containsKey(a.art.seiteId)) m[a.art.seiteId] = m[a.art.seiteId]! + 1;
    }
    return m;
  }

  /// Seiten, deren Zahl nicht stimmt, weil ein Abruf scheiterte.
  Set<String> get seitenUnbekannt => {for (final a in gescheitert) a.seiteId};
}

DateTime? _zeit(String? iso) => DateTime.tryParse(iso ?? '')?.toLocal();

String? _wer(Iterable<String?> teile) {
  final t = [
    for (final x in teile)
      if (x != null && x.trim().isNotEmpty) x.trim(),
  ];
  return t.isEmpty ? null : t.join(' · ');
}

/// «seit heute», «seit gestern», «seit 5 Tagen», ab drei Wochen «seit 20.11.2026»; ohne Datum «Datum unbekannt».
String tkSeitText(DateTime? seit, {DateTime? jetzt}) {
  if (seit == null) return 'Datum unbekannt';
  final j = jetzt ?? DateTime.now();
  final tage = DateTime(j.year, j.month, j.day).difference(DateTime(seit.year, seit.month, seit.day)).inHours ~/ 24;
  if (tage <= 0) return 'seit heute';
  if (tage == 1) return 'seit gestern';
  if (tage < 21) return 'seit $tage Tagen';
  String z(int n) => n.toString().padLeft(2, '0');
  return 'seit ${z(seit.day)}.${z(seit.month)}.${seit.year}';
}

extension TechnikAufgabenApi on IspApi {
  /// Alle Antraege, die auf die Technik warten, aus den vorhandenen Abrufen der Seiten – gleichzeitig
  /// geholt, jeder fuer sich: scheitert einer, steht seine Art in [TkAufgaben.nichtGeladen], der Rest bleibt.
  /// Wirft nie. Praesident und Technik bekommen dasselbe wie auf den einzelnen Seiten (die Rechte prueft
  /// der Server); [nurTechnik] ist fuer Quellen gedacht, die der Server allein der Gruppe Technik gibt –
  /// heute ist keine dabei.
  Future<TkAufgaben> tkAufgaben({required bool nurTechnik}) async {
    final liste = <TkAufgabe>[];
    final gescheitert = <TkAufgabeArt>{};
    Object? fehler;
    var quellen = 0;
    var ausfaelle = 0;
    var haeuser = const <int>[];
    var router = const <TkRouter>[];
    TkAllgDaten? allgemein;

    Future<void> quelle(List<TkAufgabeArt> arten, Future<void> Function() laden) async {
      quellen++;
      try {
        await laden();
      } catch (e) {
        ausfaelle++;
        fehler ??= e;
        gescheitert.addAll(arten);
      }
    }

    await Future.wait([
      quelle(const [TkAufgabeArt.erschliessung], () async {
        for (final a in await tkErschliessung()) {
          if (!a.offen) continue;
          liste.add(TkAufgabe(
            art: TkAufgabeArt.erschliessung,
            id: a.id,
            was: [a.artText ?? a.art ?? Wort.anschluss, 'für ${a.wohnung ?? 'Wohnung unbekannt'}'].join(' '),
            wer: _wer([a.email, a.rolle]),
            seit: _zeit(a.erstelltZeit),
            roh: a,
          ));
        }
      }),
      quelle(const [TkAufgabeArt.netz], () async {
        final antraege = await tkNetzAntraege();
        // Die Router braucht nur der Dialog: ohne sie bleibt die Liste benutzbar (wie auf der Seite).
        try {
          router = [
            for (final r in await tkRouter())
              if (r.aktiv) r,
          ];
        } catch (_) {}
        for (final a in antraege) {
          if (!a.offen) continue;
          liste.add(TkAufgabe(
            art: TkAufgabeArt.netz,
            id: a.id,
            was: a.zweck.isEmpty ? a.titel : '${a.titel} · ${a.zweck}',
            wer: _wer([a.antragsteller, a.wohnung]),
            seit: _zeit(a.erstellt),
            roh: a,
          ));
        }
      }),
      quelle(const [TkAufgabeArt.portweiterleitung], () async {
        final d = await tkPortfreigaben();
        haeuser = d.haeuser;
        for (final p in d.liste) {
          // Beantragte und solche, deren Einrichten scheiterte («Erneut einrichten») – beide brauchen die Technik.
          if (!p.offen) continue;
          liste.add(TkAufgabe(
            art: TkAufgabeArt.portweiterleitung,
            id: p.id,
            was: '${p.status == 'fehler' ? 'Einrichten gescheitert: ' : ''}${p.basis.bezeichnung} · ${p.basis.zielIp}:${p.basis.zielPort ?? '?'} ${p.basis.protokollText} · ${p.basis.umfangText}',
            wer: _wer([p.erstelltVon, p.wohnung]),
            seit: _zeit(p.erstellt),
            roh: p,
          ));
        }
      }),
      quelle(const [TkAufgabeArt.ipv6], () async {
        for (final a in (await tkV6Antraege()).antraege) {
          if (!a.offen) continue;
          liste.add(TkAufgabe(
            art: TkAufgabeArt.ipv6,
            id: a.id,
            was: '${a.titel} · ${a.ortText}',
            wer: _wer([a.erstelltVon, a.wohnung]),
            seit: _zeit(a.erstellt),
            roh: a,
          ));
        }
      }),
      quelle(const [TkAufgabeArt.allgemein], () async {
        final d = await tkAllgemein();
        allgemein = d;
        for (final a in d.antraege) {
          if (a.status != 'beantragt') continue;
          liste.add(TkAufgabe(
            art: TkAufgabeArt.allgemein,
            id: a.id,
            was: '${a.bezeichnung} (${a.mac}) · ${a.portBezeichnung ?? 'Ort: ${a.ort ?? 'unbekannt'}'}',
            wer: _wer([a.erstelltVon, a.fuer]),
            seit: _zeit(a.erstellt),
            roh: a,
          ));
        }
      }),
      quelle(const [TkAufgabeArt.mailbox], () async {
        for (final m in await tkMailboxen()) {
          if (m.status != 'pending') continue;
          liste.add(TkAufgabe(
            art: TkAufgabeArt.mailbox,
            id: m.id,
            was: m.name == null ? m.adresse : '${m.adresse} · ${m.name}',
            wer: _wer([m.antragsteller]),
            seit: _zeit(m.erstellt),
            roh: m,
          ));
        }
      }),
      // Ein Abruf fuer beides (wie die Seite): scheitert er, fehlen Webadressen und Weiterleitungen.
      quelle(const [TkAufgabeArt.webadresse, TkAufgabeArt.weiterleitung], () async {
        final d = await tkWeb();
        for (final r in d.routen) {
          if (r.status != 'pending_admin') continue;
          liste.add(TkAufgabe(
            art: TkAufgabeArt.webadresse,
            id: r.id,
            was: '${r.hostname} · Ziel ${r.backendUrl}',
            wer: _wer([r.besitzer, r.wohnung]),
            seit: _zeit(r.erstellt),
            roh: r,
          ));
        }
        for (final u in d.umleitungen) {
          if (u.status != 'pending_admin') continue;
          liste.add(TkAufgabe(
            art: TkAufgabeArt.weiterleitung,
            id: u.id,
            was: '${u.quelle} · Ziel ${u.ziel}',
            wer: _wer([u.besitzer, u.wohnung]),
            seit: _zeit(u.erstellt),
            roh: u,
          ));
        }
      }),
      quelle(const [TkAufgabeArt.mailDomain], () async {
        for (final r in await tkMailRelays()) {
          if (r.status != 'pending_admin') continue;
          liste.add(TkAufgabe(
            art: TkAufgabeArt.mailDomain,
            id: r.id,
            was: '${r.domain} · Ziel ${r.zielHost}:${r.zielPort}',
            wer: _wer([r.besitzer]),
            seit: _zeit(r.erstellt),
            roh: r,
          ));
        }
      }),
    ]);

    // Aelteste zuerst, ohne Datum ans Ende; bei Gleichstand feste Reihenfolge (Art, dann Nummer) –
    // die Abrufe kommen in wechselnder Folge zurueck.
    liste.sort((a, b) {
      final x = a.seit, y = b.seit;
      if (x != null && y != null) {
        final c = x.compareTo(y);
        if (c != 0) return c;
      } else if (x != null || y != null) {
        return x != null ? -1 : 1;
      }
      final c = a.art.index.compareTo(b.art.index);
      return c != 0 ? c : a.id.compareTo(b.id);
    });

    return TkAufgaben(
      liste: liste,
      nichtGeladen: [
        for (final a in TkAufgabeArt.values)
          if (gescheitert.contains(a)) a.titel,
      ],
      gescheitert: gescheitert,
      zusatz: TkAufgabenZusatz(haeuser: haeuser, router: router, allgemein: allgemein),
      nichtsGeladen: ausfaelle == quellen,
      fehler: fehler,
    );
  }
}
