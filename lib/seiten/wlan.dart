// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../daten.dart';
import '../dienste.dart';
import '../qr_bild.dart';
import '../texte.dart';

/// WLAN: das Haus-WLAN der Person (QR nur zum Scannen mit dem eigenen zweiten Geraet,
/// Passwort erst nach "Zeigen", nichts zum Teilen) und das Gast-WLAN (QR gross, teilbar).
/// Entscheid Stefan 28.11.2026.
class WlanSeite extends StatefulWidget {
  const WlanSeite({super.key, required this.api, required this.dienste});
  final IspApi api;
  final Dienste dienste;

  @override
  State<WlanSeite> createState() => _WlanSeiteState();
}

class _WlanSeiteState extends State<WlanSeite> {
  WlanDaten? _daten;
  Object? _fehler;

  @override
  void initState() {
    super.initState();
    _laden();
  }

  Future<void> _laden() async {
    setState(() => _fehler = null);
    try {
      final d = await widget.api.wlan();
      if (mounted) setState(() => _daten = d);
    } catch (e) {
      if (mounted) setState(() => _fehler = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_fehler != null) return FehlerAnzeige(text: fehlerText(_fehler!), nochmals: _laden);
    final d = _daten;
    if (d == null) return const LadeAnzeige();
    return RefreshIndicator(
      onRefresh: _laden,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (d.karten.isEmpty)
            const Erklaerung('Für Sie ist kein Haus-WLAN hinterlegt. Das gibt es für Bewohner ab dem Einzug. '
                'Besuch und alle anderen nehmen das Gast-WLAN unten.'),
          for (final k in d.karten) ...[
            _HausKarte(karte: k, schutz: widget.dienste.schutz),
            const SizedBox(height: 8),
          ],
          _GastKarte(ssid: d.gastSsid),
        ],
      ),
    );
  }
}

class _HausKarte extends StatefulWidget {
  const _HausKarte({required this.karte, required this.schutz});
  final WlanKarte karte;
  final SchirmSchutz schutz;

  @override
  State<_HausKarte> createState() => _HausKarteState();
}

class _HausKarteState extends State<_HausKarte> {
  bool _passwort = false;
  bool _qr = false;

  @override
  Widget build(BuildContext context) {
    final k = widget.karte;
    final f = Theme.of(context).colorScheme;
    return Abschnitt(
      titel: k.titel,
      symbol: Icons.wifi,
      erklaerung: k.hinweis,
      kind: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _Feld('WLAN', k.ssid),
        if (k.vlanZeile != null) _Feld('Netz', k.vlanZeile!) else if (k.netz.isNotEmpty) _Feld('Netz', k.netz),
        _PasswortZeile(
          passwort: k.passwort,
          sichtbar: _passwort,
          umschalten: () => setState(() => _passwort = !_passwort),
          schutz: widget.schutz,
        ),
        const SizedBox(height: 8),
        if (_qr)
          Geheim(
            schutz: widget.schutz,
            kind: Center(
              child: Column(children: [
                QrBild(data: wlanQrText(k.ssid, k.passwort), groesse: 220, beschreibung: 'QR-Code zum Verbinden mit ${k.ssid}'),
                const SizedBox(height: 4),
                Text('Zum Scannen mit Ihrem anderen Gerät. Nicht weitergeben.', style: TextStyle(color: f.onSurfaceVariant)),
              ]),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _qr = !_qr),
            icon: Icon(_qr ? Icons.visibility_off_outlined : Icons.qr_code_2),
            label: Text(_qr ? 'QR-Code verbergen' : 'QR-Code zeigen'),
          ),
        ),
      ]),
    );
  }
}

class _PasswortZeile extends StatelessWidget {
  const _PasswortZeile({required this.passwort, required this.sichtbar, required this.umschalten, required this.schutz});
  final String passwort;
  final bool sichtbar;
  final VoidCallback umschalten;
  final SchirmSchutz schutz;

  @override
  Widget build(BuildContext context) => Row(children: [
        SizedBox(width: 90, child: Text('Passwort', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
        Expanded(
          child: sichtbar
              ? Geheim(schutz: schutz, kind: SelectableText(passwort, style: const TextStyle(fontFamily: 'monospace')))
              : const Text('••••••••••'),
        ),
        TextButton(onPressed: umschalten, child: Text(sichtbar ? 'Verbergen' : 'Zeigen')),
        // Wie im Web (Entscheid Stefan 23.12.2026); das Passwort bleibt dabei verdeckt.
        IconButton(
          tooltip: 'Passwort kopieren',
          icon: const Icon(Icons.copy_outlined),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: passwort));
            if (context.mounted) zeigeMeldung(context, 'Passwort kopiert.');
          },
        ),
      ]);
}

class _Feld extends StatelessWidget {
  const _Feld(this.name, this.wert);
  final String name;
  final String wert;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          SizedBox(width: 90, child: Text(name, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
          Expanded(child: SelectableText(wert)),
        ]),
      );
}

class _GastKarte extends StatelessWidget {
  const _GastKarte({required this.ssid});
  final String ssid;

  Future<void> _teilen(BuildContext context) async {
    try {
      final maler = QrPainter(data: wlanQrText(ssid, null), version: QrVersions.auto, gapless: false, eyeStyle: const QrEyeStyle(color: Color(0xFF000000)),
          dataModuleStyle: const QrDataModuleStyle(color: Color(0xFF000000)));
      final bytes = await maler.toImageData(800, format: ui.ImageByteFormat.png);
      if (bytes == null || !context.mounted) return;
      await dateiTeilen(context, DateiDaten(name: 'Rosenweg-Gast-WLAN.png', bytes: bytes.buffer.asUint8List(), typ: 'image/png'),
          text: 'Gast-WLAN im Rosenweg: Kamera auf den QR-Code halten. Das Netz heisst $ssid und hat kein Passwort.');
    } catch (e) {
      if (context.mounted) zeigeMeldung(context, 'Teilen ging nicht: ${fehlerText(e)}', fehler: true);
    }
  }

  @override
  Widget build(BuildContext context) => Abschnitt(
        titel: 'Gast-WLAN',
        symbol: Icons.people_outline,
        erklaerung: 'Für Besuch: offen, ohne Passwort. Das Passwort des Haus-WLAN geben Sie bitte nicht weiter.',
        kind: Column(children: [
          QrBild(data: wlanQrText(ssid, null), groesse: 240, beschreibung: 'QR-Code zum Verbinden mit dem Gast-WLAN'),
          const SizedBox(height: 8),
          Text('Das Netz heisst $ssid', style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(onPressed: () => _teilen(context), icon: const Icon(Icons.ios_share), label: const Text('QR-Code teilen')),
        ]),
      );
}
