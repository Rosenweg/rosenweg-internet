// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:url_launcher/url_launcher.dart';

import 'speedtest.dart';

/// Wo der private WireGuard-Schluessel bleibt: nur auf diesem Geraet (Entscheid
/// Stefan 28.11.2026). Abgelegt wird die fertige Konfiguration je VPN-Konto.
abstract class VpnSpeicher {
  Future<String?> konfiguration(int id);
  Future<void> merken(int id, String konfiguration);
  Future<void> vergessen(int id);
}

/// Im Schluesselbund des Systems (Android Keystore, Keychain, Secret Service,
/// Windows-Anmeldeinformationen). Ohne Schluesselbund (Linux ohne Secret
/// Service) bleibt die Konfiguration nur im Speicher, bis die App endet.
class SchluesselbundVpnSpeicher implements VpnSpeicher {
  SchluesselbundVpnSpeicher([Schluesselbund? bund]) : _bund = bund ?? Schluesselbund('rosenweg-internet-vpn');
  final Schluesselbund _bund;

  @override
  Future<String?> konfiguration(int id) => _bund.lesen('vpn.$id');

  @override
  Future<void> merken(int id, String konfiguration) => _bund.setzen({'vpn.$id': konfiguration});

  @override
  Future<void> vergessen(int id) => _bund.setzen({'vpn.$id': null});
}

/// Fuer Tests.
class SpeicherVpnSpeicher implements VpnSpeicher {
  final daten = <int, String>{};

  @override
  Future<String?> konfiguration(int id) async => daten[id];

  @override
  Future<void> merken(int id, String konfiguration) async => daten[id] = konfiguration;

  @override
  Future<void> vergessen(int id) async => daten.remove(id);
}

/// Sperrt auf Android Bildschirmfotos und die Vorschau der App, solange
/// Geheimes zu sehen ist (FLAG_SECURE, MainActivity.kt). Anderswo ohne Wirkung.
/// Mehrere Anzeigen gleichzeitig: erst wenn die letzte weg ist, wird entsperrt.
class SchirmSchutz {
  static const _kanal = MethodChannel('ch.rosenweg4303.internet/schutz');
  int _offen = 0;

  /// Fuer Tests: wie oft ist gerade gesperrt?
  @visibleForTesting
  int get offen => _offen;

  Future<void> an() async {
    if (_offen++ == 0) await _senden('an');
  }

  Future<void> aus() async {
    if (_offen > 0 && --_offen == 0) await _senden('aus');
  }

  Future<void> _senden(String was) async {
    try {
      await _kanal.invokeMethod<void>(was);
    } on MissingPluginException {
      // Desktop, iOS: es gibt nichts zu sperren
    } on PlatformException catch (e) {
      Protokoll.schreiben('Schirmschutz', e);
    }
  }
}

/// Haelt den Schutz, solange das Kind im Baum steht.
class Geheim extends StatefulWidget {
  const Geheim({super.key, required this.schutz, required this.kind});
  final SchirmSchutz schutz;
  final Widget kind;

  @override
  State<Geheim> createState() => _GeheimState();
}

class _GeheimState extends State<Geheim> {
  late final SchirmSchutz _schutz = widget.schutz;

  @override
  void initState() {
    super.initState();
    unawaited(_schutz.an());
  }

  @override
  void dispose() {
    unawaited(_schutz.aus());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.kind;
}

/// Alles, was die Seiten von aussen brauchen und Tests ersetzen koennen.
class Dienste {
  Dienste({VpnSpeicher? vpn, Speedtest? speedtest, Future<bool> Function(Uri)? oeffnen, SchirmSchutz? schutz})
      : vpn = vpn ?? SchluesselbundVpnSpeicher(),
        speedtest = speedtest ?? Speedtest(),
        oeffnen = oeffnen ?? _imBrowser,
        schutz = schutz ?? SchirmSchutz();

  final VpnSpeicher vpn;
  final Speedtest speedtest;

  /// Link oeffnen (Browser bzw. die App, die den Link nimmt, z. B. Rosenweg Reparatur).
  final Future<bool> Function(Uri) oeffnen;
  final SchirmSchutz schutz;

  /// Letzte Messung dieser Sitzung; die Stoerungsmeldung haengt sie an.
  final letzteMessung = ValueNotifier<Messung?>(null);

  static Future<bool> _imBrowser(Uri u) async {
    try {
      return await launchUrl(u, mode: LaunchMode.externalApplication);
    } catch (e) {
      Protokoll.schreiben('Link', e);
      return false;
    }
  }
}
