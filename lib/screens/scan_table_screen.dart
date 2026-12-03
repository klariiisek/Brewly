import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../l10n/language.dart';
import '../services/table_service.dart';
import '../widgets/app_message.dart';

// Skener QR kódu stolu v aplikaci (balíček mobile_scanner). Na webu
// zákazník QR kód naskenuje fotoaparátem telefonu a otevře se odkaz,
// v nainstalované aplikaci ho načte tahle obrazovka.
// Vrátí naskenovaný stůl, nebo null, když zákazník skenování zavře.
class ScanTableScreen extends StatefulWidget {
  const ScanTableScreen({super.key});

  @override
  State<ScanTableScreen> createState() => _ScanTableScreenState();
}

class _ScanTableScreenState extends State<ScanTableScreen> {
  final controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  // Ať se obrazovka nezavře dvakrát, když kamera kód zachytí víckrát za sebou.
  bool done = false;
  // Naposledy hlášený cizí QR kód – hláška se neopakuje pořád dokola.
  String? lastWrongCode;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void onDetect(BarcodeCapture capture) {
    if (done) return;
    for (final barcode in capture.barcodes) {
      final text = barcode.rawValue;
      if (text == null) continue;
      final table = parseTableQr(text);
      if (table != null) {
        done = true;
        Navigator.pop(context, table);
        return;
      }
      if (text != lastWrongCode) {
        lastWrongCode = text;
        showAppMessage(context, context.t.scanNotTable);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(title: Text(context.t.scanTitle)),
      body: Stack(
        children: [
          MobileScanner(
            controller: controller,
            onDetect: onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  context.t.cameraError,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                ),
              ),
            ),
          ),
          // Rámeček uprostřed, kam má zákazník QR kód namířit.
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
