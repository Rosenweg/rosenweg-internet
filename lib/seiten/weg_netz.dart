// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../texte.dart';
import 'eigenes_netz.dart';

/// Grösse des Netzes aus der Gerätezahl – genau die vier Stufen des Formulars «Netz beantragen»
/// (bis 6 → /29, bis 14 → /28, bis 30 → /27, bis 254 → /24). Ohne Zahl oder darüber: «egal» (null),
/// die Technik wählt. Nichts Eigenes (Regel «Vorlage 1:1», Teamleiter 26.12.2026).
String? netzGroesseFuer(int? geraete) {
  if (geraete == null || geraete < 1) return null;
  if (geraete <= 6) return '/29';
  if (geraete <= 14) return '/28';
  if (geraete <= 30) return '/27';
  if (geraete <= 254) return '/24';
  return null;
}

/// Geführter Weg «Eigenes WLAN / eigenes Netz» (Welle C2): drei Fragen – für welche Wohnung, wozu,
/// wie viele Geräte. Alles andere belegt der Weg mit den Vorgaben des vollen Formulars vor: Art
/// «Fertiges Netz», Netz-Gruppe «Für sich allein», Internet an, eigenes WLAN-Passwort nur auf Wunsch.
/// Vor dem Absenden steht eine Zusammenfassung. Das volle Formular bleibt (Experte, «Alle Felder»).
class NetzWegSeite extends StatefulWidget {
  const NetzWegSeite({super.key, required this.api});
  final IspApi api;

  /// true, wenn ein Antrag abgeschickt wurde.
  static Future<bool> oeffnen(BuildContext context, {required IspApi api}) async =>
      await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => NetzWegSeite(api: api))) ?? false;

  @override
  State<NetzWegSeite> createState() => _NetzWegSeiteState();
}

class _NetzWegSeiteState extends State<NetzWegSeite> {
  final _zweck = TextEditingController();
  final _anzahl = TextEditingController();
  List<VpnOption>? _einheiten;
  int? _wohnung;
  bool _wlan = false;
  Object? _ladeFehler;
  String? _zweckFehler, _anzahlFehler, _fehler;
  bool _arbeitet = false;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  @override
  void dispose() {
    _zweck.dispose();
    _anzahl.dispose();
    super.dispose();
  }

  Future<void> _laden() async {
    setState(() => _ladeFehler = null);
    try {
      // Wie das Formular: je Einheit ein Eintrag
      final ids = <int>{};
      final o = [for (final x in await widget.api.vpnOptionen()) if (x.wohnungId != null && ids.add(x.wohnungId!)) x];
      if (mounted) {
        setState(() {
          _einheiten = o;
          _wohnung = o.firstOrNull?.wohnungId;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _ladeFehler = e);
    }
  }

  Future<void> _alleFelder() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => NetzAntragSeite(api: widget.api)));
    if (ok == true && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _senden() async {
    final zweck = _zweck.text.trim();
    final roh = _anzahl.text.trim();
    final anzahl = int.tryParse(roh);
    setState(() {
      _zweckFehler = zweck.isEmpty ? 'Bitte kurz sagen, wofür das Netz gebraucht wird.' : (zweck.length > 2000 ? 'Höchstens 2000 Zeichen.' : null);
      _anzahlFehler = roh.isNotEmpty && (anzahl == null || anzahl < 1) ? 'Eine Zahl ab 1, oder leer lassen.' : null;
      _fehler = null;
    });
    if (_zweckFehler != null || _anzahlFehler != null || _wohnung == null) return;
    final groesse = netzGroesseFuer(anzahl);
    final einheit = _einheiten!.where((x) => x.wohnungId == _wohnung).firstOrNull;
    final ja = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('So geht der Antrag an die Technik'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            _Zeile('Für', einheit?.name ?? '–'),
            _Zeile('Wozu', zweck),
            _Zeile('Geräte', anzahl == null ? 'keine Angabe' : '$anzahl'),
            _Zeile('Grösse', switch (groesse) { '/29' => 'bis 6 Geräte', '/28' => 'bis 14 Geräte', '/27' => 'bis 30 Geräte', '/24' => 'bis 254 Geräte', _ => 'wählt die Technik' }),
            const _Zeile('Art', 'Fertiges Netz: Rosenweg stellt Router und Adressvergabe'),
            const _Zeile('Andere Netze', 'Für sich allein: dieses Netz sieht keine anderen'),
            const _Zeile('Internet', 'Ja'),
            _Zeile('Eigenes WLAN', _wlan ? 'Ja, mit eigenem Passwort' : 'Nein, nur am Kabel'),
            const SizedBox(height: 8),
            Text('Die Technik bewilligt den Antrag und richtet das Netz ein. Bis dahin können Sie ihn ändern oder zurückziehen.', style: Theme.of(ctx).textTheme.bodySmall),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Zurück')),
          FilledButton(key: const Key('weg-netz-absenden'), onPressed: () => Navigator.pop(ctx, true), child: const Text('Beantragen')),
        ],
      ),
    );
    if (ja != true || !mounted) return;
    setState(() => _arbeitet = true);
    try {
      // Dieselben Felder wie das volle Formular, mit dessen Vorgaben
      await widget.api.netzBeantragen({
        'wohnung_id': _wohnung,
        'gewuenschter_name': null,
        'zweck': zweck,
        'gewuenschte_groesse': groesse,
        'geraete_anzahl': anzahl,
        'internet_zugriff': true,
        'kind': 'subnet',
        'with_wlan': _wlan,
        'mitnutzer_emails': const <String>[],
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _arbeitet = false;
          _fehler = fehlerSatz(e).satz;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = _einheiten;
    final f = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    const rahmen = OutlineInputBorder();
    return Scaffold(
      appBar: AppBar(title: const Text('Eigenes Netz beantragen')),
      body: _ladeFehler != null
          ? FehlerAnzeige(text: fehlerText(_ladeFehler!), nochmals: _laden)
          : e == null
              ? const LadeAnzeige()
              : RosenwegInhalt(
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    if (e.isEmpty)
                      const Erklaerung('Für Sie ist keine Wohnung im Rosenweg erfasst, zu der ein Netz gehören könnte. Bitte bei der Verwaltung melden.')
                    else ...[
                      const Erklaerung('Ein eigenes Netz ist vom Hausnetz getrennt und nur für Ihre Geräte da, z. B. für Smart-Home-Geräte oder ein Büro. '
                          'Drei Angaben genügen, den Rest richtet die Technik ein.'),
                      const SizedBox(height: 16),
                      if (e.length > 1) ...[
                        Text('Für welche Wohnung?', style: t.titleSmall),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<int>(
                          key: const Key('weg-netz-wohnung'),
                          initialValue: _wohnung,
                          isExpanded: true,
                          decoration: const InputDecoration(border: rahmen),
                          items: [for (final x in e) DropdownMenuItem(value: x.wohnungId, child: Text(x.name, overflow: TextOverflow.ellipsis))],
                          onChanged: _arbeitet ? null : (v) => setState(() => _wohnung = v),
                        ),
                        const SizedBox(height: 16),
                      ] else
                        Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('Für: ${e.first.name}', style: t.titleSmall)),
                      Text('Wozu brauchen Sie das Netz?', style: t.titleSmall),
                      const SizedBox(height: 6),
                      TextField(
                        key: const Key('weg-netz-zweck'),
                        controller: _zweck,
                        maxLines: 2,
                        maxLength: 2000,
                        decoration: InputDecoration(hintText: 'z. B. Smart-Home-Geräte, Büro, Gäste', errorText: _zweckFehler, counterText: '', border: rahmen),
                      ),
                      const SizedBox(height: 16),
                      Text('Wie viele Geräte ungefähr?', style: t.titleSmall),
                      const SizedBox(height: 6),
                      TextField(
                        key: const Key('weg-netz-anzahl'),
                        controller: _anzahl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                        decoration: InputDecoration(hintText: 'z. B. 5', helperText: 'Leer lassen, wenn Sie es nicht wissen: dann wählt die Technik die Grösse.', helperMaxLines: 2, errorText: _anzahlFehler, border: rahmen),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile(
                        key: const Key('weg-netz-wlan'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Mit eigenem WLAN'),
                        subtitle: const Text('Das Netz bekommt ein eigenes Passwort im WLAN «Rosenweg». Ohne: nur am Kabel.'),
                        value: _wlan,
                        onChanged: _arbeitet ? null : (v) => setState(() => _wlan = v),
                      ),
                      if (_fehler != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_fehler!, style: TextStyle(color: f.error))),
                      const SizedBox(height: 16),
                      FilledButton(key: const Key('weg-netz-weiter'), onPressed: _arbeitet ? null : _senden, child: Text(_arbeitet ? 'Sende …' : 'Weiter')),
                      const SizedBox(height: 4),
                      TextButton(
                        key: const Key('weg-netz-alle-felder'),
                        onPressed: _arbeitet ? null : _alleFelder,
                        child: const Text('Alle Felder zeigen (Name, Art, Netz-Gruppe, Mitnutzer)'),
                      ),
                    ],
                  ]),
                ),
    );
  }
}

class _Zeile extends StatelessWidget {
  const _Zeile(this.name, this.wert);
  final String name;
  final String wert;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 110, child: Text(name, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
          Expanded(child: Text(wert)),
        ]),
      );
}
