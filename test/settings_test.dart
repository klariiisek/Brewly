// Nastavení a provoz podniku: vzhled, otevřeno/zavřeno, informace.
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:brewly/models/venue_settings.dart';
import 'package:brewly/services/settings_service.dart';
import 'package:brewly/config/palettes.dart';

import 'helpers.dart';

void main() {
  test('Nastavení podniku: výchozí hodnoty', () {
    final settings = VenueSettings.fromMap({
      'name': 'Bar U Lípy',
      'type': 'bar',
    });
    expect(settings.name, 'Bar U Lípy');
    expect(settings.type, VenueType.bar);
    // Co v databázi chybí, doplní se z výchozího nastavení.
    expect(settings.colorKey, 'kava');
    // Neznámá paleta = kávová.
    expect(paletteFor('neexistuje').key, 'kava');
  });

  testWidgets('Zavřeno: menu to ukáže a objednat nejde',
      (WidgetTester tester) async {
    final db = FakeFirebaseFirestore();
    await db.collection('settings').doc('venue').set({
      'isOpen': false,
      'announcement': 'Dnes −20 % na dezerty',
    });

    await pumpApp(tester, await buildTestApp(db: db));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Prohlédnout menu'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Teď máme zavřeno'), findsOneWidget);
    expect(find.text('Dnes −20 % na dezerty'), findsOneWidget);

    // Do košíku přidat jde, ale tlačítko Objednat je neaktivní.
    await tester.tap(find.byTooltip('Přidat do košíku').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Košík').last);
    await tester.pumpAndSettle();
    expect(find.text('Teď máme zavřeno, objednat zatím nejde.'), findsOneWidget);
    final orderButton = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Objednat'));
    expect(orderButton.onPressed, isNull);
  });

  test('Otevřeno platí jen s přepínačem a zároveň v otevírací době', () {
    final venue = VenueSettings.defaults; // 8–20 každý den
    expect(venue.isWithinOpeningHours(DateTime(2026, 11, 18, 10)), isTrue);
    expect(venue.isWithinOpeningHours(DateTime(2026, 11, 18, 7, 59)), isFalse);
    expect(venue.isWithinOpeningHours(DateTime(2026, 11, 18, 20)), isFalse);
    final closedSunday = venue.copyWith(
      openingDays: [...venue.openingDays.take(6), null],
    );
    // Neděle 22. 11. 2026 v 10:00 – přepínač zapnutý, ale je zavřeno.
    venueClock = () => DateTime(2026, 11, 22, 10);
    expect(closedSunday.isOpen, isTrue);
    expect(closedSunday.isOpenNow, isFalse);
    expect(venue.isOpenNow, isTrue);
    expect(venue.copyWith(isOpen: false).isOpenNow, isFalse);
  });

  testWidgets('Zapomenuté Otevřeno v neděli: zákazník vidí Zavřeno',
      (WidgetTester tester) async {
    final db = FakeFirebaseFirestore();
    final closedSunday = [...List.filled(6, '08:00-20:00'), ''];
    await db.collection('settings').doc('venue').set({
      'isOpen': true,
      'openingDays': closedSunday,
    });

    final app = await buildTestApp(db: db);
    venueClock = () => DateTime(2026, 11, 22, 10); // neděle
    await pumpApp(tester, app);
    await tester.tap(find.text('Prohlédnout menu'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Teď máme zavřeno'), findsOneWidget);
  });

  testWidgets('Zapomenuté Otevřeno v neděli: obsluha vidí upozornění',
      (WidgetTester tester) async {
    final db = FakeFirebaseFirestore();
    await db.collection('settings').doc('venue').set({
      'isOpen': true,
      'openingDays': [...List.filled(6, '08:00-20:00'), ''],
    });
    await db.collection('users').doc(testUser.uid).set({'role': 'obsluha'});

    final app = await buildTestApp(db: db);
    venueClock = () => DateTime(2026, 11, 22, 10); // neděle
    await pumpApp(tester, app);
    await tester.pumpAndSettle();
    expect(find.text('Otevřeno'), findsOneWidget);
    expect(find.textContaining('Podle otevírací doby je teď zavřeno'),
        findsOneWidget);
  });

  testWidgets('Zákazník uvidí informace o podniku a heslo k Wi-Fi',
      (WidgetTester tester) async {
    final db = FakeFirebaseFirestore();
    await db.collection('settings').doc('venue').set({
      'address': 'Lipová 12, Praha',
      'wifiName': 'Brewly-host',
    });
    // Heslo je v soukromém dokumentu (čte jen přihlášený).
    await db.collection('settings').doc('private').set({
      'wifiPassword': 'kafe1234',
    });

    await pumpApp(tester, await buildTestApp(db: db));
    await tester.pumpAndSettle();
    await scrollAndTap(tester, find.text('Informace o podniku'));

    expect(find.text('Lipová 12, Praha'), findsOneWidget);
    expect(find.text('Brewly-host'), findsOneWidget);
    expect(find.text('Heslo: kafe1234'), findsOneWidget);
    expect(find.text('● Teď máme otevřeno'), findsOneWidget);
  });

  testWidgets('Nepřihlášený vidí název Wi-Fi, ale heslo až po přihlášení',
      (WidgetTester tester) async {
    final db = FakeFirebaseFirestore();
    await db.collection('settings').doc('venue').set({'wifiName': 'Brewly-host'});
    await db.collection('settings').doc('private').set({
      'wifiPassword': 'kafe1234',
    });

    await pumpApp(tester, await buildTestApp(db: db, signedIn: false));
    await tester.pumpAndSettle();
    await scrollAndTap(tester, find.text('Informace o podniku'));

    expect(find.text('Brewly-host'), findsOneWidget);
    expect(find.text('Heslo uvidíte po přihlášení'), findsOneWidget);
    expect(find.textContaining('kafe1234'), findsNothing);
  });

  test('Heslo k Wi-Fi se ukládá zvlášť, ne do veřejného nastavení', () async {
    final db = FakeFirebaseFirestore();
    final service = SettingsService(db);
    await service.saveSettings(
      VenueSettings.defaults.copyWith(wifiName: 'Brewly-host'),
      wifiPassword: 'kafe1234',
    );
    final venue = (await db.collection('settings').doc('venue').get()).data()!;
    expect(venue['wifiName'], 'Brewly-host');
    expect(venue.containsKey('wifiPassword'), isFalse);
    expect(await service.watchWifiPassword().first, 'kafe1234');
  });

  test('Uložení nastavení nesmaže otevřeno ani informace', () {
    const settings = VenueSettings(
      name: 'Bistro',
      slogan: '',
      colorKey: 'kava',
      type: VenueType.restaurace,
      isOpen: false,
      wifiName: 'Bistro',
    );
    final changed = settings.copyWith(name: 'Bistro Na Rohu');
    expect(changed.isOpen, false);
    expect(changed.wifiName, 'Bistro');
    expect(VenueSettings.fromMap(changed.toMap()).name, 'Bistro Na Rohu');
  });
}
