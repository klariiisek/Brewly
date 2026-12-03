import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/venue_settings.dart';

// Služba pro nastavení podniku.
// - settings/venue: vzhled a informace – číst ho může každý.
// - settings/private: heslo k Wi-Fi – číst ho smí jen přihlášený.
// Měnit oba smí jen admin (hlídají to pravidla databáze).
class SettingsService {
  final FirebaseFirestore db;

  SettingsService(this.db);

  DocumentReference<Map<String, dynamic>> get _venue =>
      db.collection('settings').doc('venue');

  // Živě sleduje nastavení. Dokud ho admin neuloží, vrací výchozí.
  Stream<VenueSettings> watchSettings() {
    return _venue
        .snapshots()
        .map((doc) => VenueSettings.fromMap(doc.data()));
  }

  DocumentReference<Map<String, dynamic>> get _private =>
      db.collection('settings').doc('private');

  // Heslo k Wi-Fi (prázdné = není nastavené). Jen pro přihlášené.
  Stream<String> watchWifiPassword() {
    return _private
        .snapshots()
        .map((doc) => doc.data()?['wifiPassword'] as String? ?? '');
  }

  // Jednorázové načtení hesla (pro formulář v nastavení podniku).
  Future<String> loadWifiPassword() async {
    final doc = await _private.get();
    return doc.data()?['wifiPassword'] as String? ?? '';
  }

  // Uloží nastavení. Heslo k Wi-Fi (když je zadané) se uloží zároveň
  // do soukromého dokumentu – dávka (batch) uloží obojí, nebo nic.
  Future<void> saveSettings(VenueSettings settings, {String? wifiPassword}) {
    final batch = db.batch();
    batch.set(_venue, settings.toMap());
    if (wifiPassword != null) {
      batch.set(_private, {'wifiPassword': wifiPassword});
    }
    return batch.commit();
  }

  // Otevřeno / zavřeno. Mění jen tento jeden údaj (merge = ostatní zůstane),
  // proto to smí i obsluha – pravidla jí dovolí změnit jen "isOpen".
  Future<void> setOpen(bool isOpen) {
    return _venue.set({'isOpen': isOpen}, SetOptions(merge: true));
  }
}
