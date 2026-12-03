import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../models/cart.dart';
import '../screens/scan_table_screen.dart';
import '../services/table_service.dart';
import '../theme/app_theme.dart';
import '../l10n/language.dart';

// Zeptá se zákazníka na kód stolu (okno zespodu). Když ho zadá správně,
// uloží stůl do košíku a vrátí true.
// Normálně se stůl nastaví sám po naskenování QR kódu – ruční zadání
// je pro případ, že skenování nejde.
Future<bool> askForTableCode(BuildContext context, Cart cart) async {
  final result = await showModalBottomSheet<({int number, String code})>(
    context: context,
    // Aby okno vyjelo nad klávesnici.
    isScrollControlled: true,
    builder: (context) => const _TableCodeSheet(),
  );
  if (result == null) return false;
  cart.setTable(result.number, result.code);
  return true;
}

class _TableCodeSheet extends StatefulWidget {
  const _TableCodeSheet();

  @override
  State<_TableCodeSheet> createState() => _TableCodeSheetState();
}

class _TableCodeSheetState extends State<_TableCodeSheet> {
  final formKey = GlobalKey<FormState>();
  final codeController = TextEditingController();

  @override
  void dispose() {
    codeController.dispose();
    super.dispose();
  }

  void confirm() {
    if (!formKey.currentState!.validate()) return;
    Navigator.pop(context, parseShortTableCode(codeController.text));
  }

  // Otevře skener; naskenovaný stůl rovnou potvrdí.
  Future<void> scan() async {
    final table = await Navigator.push<({int number, String code})>(
      context,
      MaterialPageRoute(builder: (context) => const ScanTableScreen()),
    );
    if (table == null || !mounted) return;
    Navigator.pop(context, table);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      // Odsazení zespodu o výšku klávesnice, aby ji okno nepřekrylo.
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t.whichTable,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: context.colors.dark,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  context.t.tableCodeHint,
                  style: TextStyle(color: context.colors.muted),
                ),
                const SizedBox(height: 16),
                // Skener jen v aplikaci v telefonu – na webu zákazník
                // QR kód naskenuje fotoaparátem a otevře se odkaz.
                if (!kIsWeb) ...[
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.qr_code_scanner),
                      label: Text(context.t.scanTableQr),
                      onPressed: scan,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      context.t.orTypeCode,
                      style: TextStyle(color: context.colors.muted),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: codeController,
                  // V aplikaci je hlavní skener – klávesnice by ho zakryla.
                  autofocus: kIsWeb,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: context.t.tableCodeLabel,
                    prefixIcon: const Icon(Icons.qr_code_2),
                  ),
                  validator: (value) =>
                      parseShortTableCode(value ?? '') == null
                          ? context.t.tableCodeFormat
                          : null,
                  onFieldSubmitted: (_) => confirm(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: confirm,
                    child: Text(context.t.confirmTable),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
