// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// QR-Code auf weissem Grund (auch im dunklen Thema lesbar). [data] bleibt abfragbar, damit
/// Tests pruefen koennen, was im Code steht.
class QrBild extends StatelessWidget {
  const QrBild({super.key, required this.data, required this.groesse, required this.beschreibung});
  final String data;
  final double groesse;
  final String beschreibung;

  @override
  Widget build(BuildContext context) => Container(
        color: Colors.white,
        padding: const EdgeInsets.all(12),
        child: QrImageView(data: data, size: groesse, errorCorrectionLevel: QrErrorCorrectLevel.M, semanticsLabel: beschreibung),
      );
}
