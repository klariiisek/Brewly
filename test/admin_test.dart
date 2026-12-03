// Admin: správa menu, kategorie, nahrání z CSV, převod starých dat.
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:brewly/data/menu_data.dart';
import 'package:brewly/theme/app_theme.dart';
import 'package:brewly/config/palettes.dart';
import 'package:brewly/services/product_service.dart';
import 'package:brewly/utils/csv_import.dart';

import 'package:brewly/models/product.dart';
import 'package:brewly/widgets/drink_icon.dart';

import 'helpers.dart';

void main() {
  testWidgets('Admin přidá do menu nový produkt', (WidgetTester tester) async {
    // Formulář je dlouhý (výběr ikon) – testujeme na vyšší obrazovce.
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc(testUser.uid).set({'role': 'admin'});

    await pumpApp(tester, await buildTestApp(db: db));
    await tester.pumpAndSettle();
    // Admin má na úvodu dlaždice se všemi nástroji.
    expect(find.text('Objednávky'), findsOneWidget);
    expect(find.text('Statistiky'), findsOneWidget);
    await scrollAndTap(tester, find.text('Menu'));

    await tester.tap(find.text('Přidat produkt'));
    await tester.pumpAndSettle();

    // Prázdný formulář neprojde kontrolou.
    await tester.ensureVisible(find.text('Uložit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uložit'));
    await tester.pumpAndSettle();
    expect(find.text('Zadejte název'), findsOneWidget);

    await tester.enterText(
        find.widgetWithText(TextFormField, 'Název'), 'Flat white');
    await tester.enterText(find.widgetWithText(TextFormField, 'Cena'), '72,5');
    // Kategorie kliknutím na štítek.
    await tester.tap(find.widgetWithText(ChoiceChip, 'Káva'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Uložit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uložit'));
    await tester.pumpAndSettle();

    final saved = await db
        .collection('products')
        .where('name', isEqualTo: 'Flat white')
        .get();
    expect(saved.docs.single.data()['price'], 72.5);
    // Produkt odkazuje na kategorii přes její ID (cizí klíč).
    expect(saved.docs.single.data()['categoryId'],
        await categoryIdOf(db, 'Káva'));
    expect(saved.docs.single.data()['available'], true);
  });

  test('Hromadné nahrání: stejný název aktualizuje, nový přidá', () async {
    final db = FakeFirebaseFirestore();
    final productService = ProductService(db);
    await productService.uploadSampleMenu();
    // Latte je vyprodané – po nahrání má vyprodané zůstat.
    final latte = (await db
            .collection('products')
            .where('name', isEqualTo: 'Latte')
            .get())
        .docs
        .single
        .reference;
    await latte.update({'available': false});

    final counts = await productService.importProducts(
      parseProductsCsv('latte;75;Káva;Nový popis\nFlat white;72;Káva;').products,
    );

    expect(counts.added, 1);
    expect(counts.updated, 1);
    final updatedLatte = (await latte.get()).data()!;
    expect(updatedLatte['price'], 75);
    expect(updatedLatte['available'], false);
    final all = await db.collection('products').get();
    expect(all.docs.length, sampleMenu.length + 1);
  });

  testWidgets('Admin vyhledá produkt ve správě menu',
      (WidgetTester tester) async {
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc(testUser.uid).set({'role': 'admin'});

    await pumpApp(tester, await buildTestApp(db: db));
    await tester.pumpAndSettle();
    await scrollAndTap(tester, find.text('Menu'));

    // "tira" najde Tiramisu, nic jiného.
    await tester.enterText(find.byType(TextField), 'tira');
    await tester.pumpAndSettle();
    expect(find.text('Tiramisu'), findsOneWidget);
    expect(find.text('Espresso'), findsNothing);

    // "napoje" bez diakritiky najde kategorii Nápoje.
    await tester.enterText(find.byType(TextField), 'napoje');
    await tester.pumpAndSettle();
    expect(find.text('Domácí limonáda'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'pizza');
    await tester.pumpAndSettle();
    expect(find.text('Nic nenalezeno'), findsOneWidget);

    // Křížek hledání zruší.
    await tester.tap(find.byTooltip('Zrušit hledání'));
    await tester.pumpAndSettle();
    expect(find.text('Espresso'), findsOneWidget);
  });

  testWidgets('Admin změní název, typ a barvu podniku',
      (WidgetTester tester) async {
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc(testUser.uid).set({'role': 'admin'});

    await pumpApp(tester, await buildTestApp(db: db));
    await tester.pumpAndSettle();
    await scrollAndTap(tester, find.text('Podnik'));

    await tester.enterText(
        find.widgetWithText(TextFormField, 'Název podniku'), 'Bar U Lípy');
    await tester.pumpAndSettle();
    // Náhled ukazuje nový název ještě před uložením (+ text v poli).
    expect(find.text('Bar U Lípy'), findsNWidgets(2));

    // Posune obrazovku dolů, dokud není prvek vidět, a klikne na něj.
    Future<void> scrollToAndTap(Finder finder) async {
      await tester.scrollUntilVisible(finder, 200,
          scrollable: find.byType(Scrollable).first);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await scrollToAndTap(find.widgetWithText(ChoiceChip, 'Bar'));
    await scrollToAndTap(find.byTooltip('Bordó'));
    await scrollToAndTap(find.text('Uložit nastavení'));
    await tester.pumpAndSettle();

    final saved = (await db.collection('settings').doc('venue').get()).data()!;
    expect(saved['name'], 'Bar U Lípy');
    expect(saved['type'], 'bar');
    expect(saved['color'], 'bordo');

    // Zpět na úvod admina: nový název podniku v záhlaví a celá aplikace
    // v barvě bordó.
    await goBack(tester);
    expect(find.textContaining('Bar U Lípy'), findsOneWidget);
    final context = tester.element(find.textContaining('Bar U Lípy'));
    expect(context.colors.primary, paletteFor('bordo').colors.primary);
  });

  testWidgets('Admin spravuje kategorie: přidá, přejmenuje, smaže',
      (WidgetTester tester) async {
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc(testUser.uid).set({'role': 'admin'});

    await pumpApp(tester, await buildTestApp(db: db));
    await tester.pumpAndSettle();
    await scrollAndTap(tester, find.text('Menu'));
    await tester.tap(find.byTooltip('Kategorie'));
    await tester.pumpAndSettle();

    expect(find.text('3 produkty'), findsOneWidget); // Káva
    expect(find.text('2 produkty'), findsOneWidget); // Dezerty

    // Přidá prázdnou kategorii Snídaně. Stejný název podruhé nejde.
    await tester.tap(find.text('Přidat kategorii'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'káva');
    await tester.tap(find.text('Přidat'));
    await tester.pumpAndSettle();
    expect(find.text('Taková kategorie už je'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Snídaně');
    await tester.tap(find.text('Přidat'));
    await tester.pumpAndSettle();
    expect(find.text('0 produktů'), findsOneWidget);
    expect(await categoryNames(db), ['Káva', 'Dezerty', 'Nápoje', 'Snídaně']);

    // Přejmenuje Dezerty na Sladké. Změní se jen dokument kategorie –
    // produkty na ni dál odkazují stejným ID.
    final dessertsId = await categoryIdOf(db, 'Dezerty');
    await tester.tap(find.byTooltip('Přejmenovat').at(1));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Sladké');
    await tester.tap(find.widgetWithText(ElevatedButton, 'Přejmenovat'));
    await tester.pumpAndSettle();
    expect(await categoryIdOf(db, 'Sladké'), dessertsId);
    final sweets = await db
        .collection('products')
        .where('categoryId', isEqualTo: dessertsId)
        .get();
    expect(sweets.docs.length, 2);
    expect(await categoryNames(db), ['Káva', 'Sladké', 'Nápoje', 'Snídaně']);

    // Smazat jde jen prázdnou kategorii (Snídaně je poslední).
    await tester.tap(find.byTooltip('Smazat').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Smazat'));
    await tester.pumpAndSettle();
    expect(find.text('Snídaně'), findsNothing);
    expect(await categoryNames(db), ['Káva', 'Sladké', 'Nápoje']);
  });

  test('Převod starých produktů: kategorie z textu do kolekce', () async {
    final db = FakeFirebaseFirestore();
    // Starý formát: kategorie jako text, pořadí v nastavení podniku.
    await db.collection('settings').doc('venue').set({
      'categoryOrder': ['Dezerty', 'Káva'],
    });
    await db.collection('products').add(
        {'name': 'Latte', 'price': 70, 'category': 'Káva', 'description': ''});
    await db.collection('products').add(
        {'name': 'Dort', 'price': 80, 'category': 'Dezerty', 'description': ''});

    final productService = ProductService(db);
    expect(await productService.migrateCategories(), 2);

    expect(await categoryNames(db), ['Dezerty', 'Káva']);
    final latte = (await db
            .collection('products')
            .where('name', isEqualTo: 'Latte')
            .get())
        .docs
        .single
        .data();
    expect(latte['categoryId'], await categoryIdOf(db, 'Káva'));
    expect(latte.containsKey('category'), false);
    // Podruhé už není co převádět.
    expect(await productService.migrateCategories(), 0);

    // Menu spojí produkty s kategoriemi (jako JOIN) a seřadí je.
    final menu = await productService.watchProducts().first;
    expect(menu.map((p) => '${p.category}: ${p.name}'),
        ['Dezerty: Dort', 'Káva: Latte']);
  });

  test('Ikona nápoje se odhadne podle názvu', () {
    expect(guessDrinkIcon('Cappuccino', 'Káva'), DrinkIcon.cappuccino);
    expect(guessDrinkIcon('Ledové latte', 'Káva'), DrinkIcon.frappe);
    expect(guessDrinkIcon('Latte macchiato', 'Káva'), DrinkIcon.latte);
    expect(guessDrinkIcon('Domácí limonáda', 'Nápoje'), DrinkIcon.lemonade);
    expect(guessDrinkIcon('Tiramisu', 'Dezerty'), DrinkIcon.cake);
    expect(guessDrinkIcon('Zelený čaj', 'Nápoje'), DrinkIcon.tea);
    // Konkrétnější názvy mají přednost: matcha latte není káva,
    // espresso martini je koktejl.
    expect(guessDrinkIcon('Matcha latte', 'Čaj'), DrinkIcon.matcha);
    expect(guessDrinkIcon('Chai latte', 'Čaj'), DrinkIcon.chai);
    expect(guessDrinkIcon('Espresso martini', 'Drinky'), DrinkIcon.cocktail);
    expect(guessDrinkIcon('Aperol Spritz', 'Drinky'), DrinkIcon.spritz);
    expect(guessDrinkIcon('Prosecco', 'Víno'), DrinkIcon.sparkling);
    expect(guessDrinkIcon('Bílé víno', 'Víno'), DrinkIcon.wine);
    expect(guessDrinkIcon('Fresh pomerančový džus', 'Nealko'), DrinkIcon.juice);
    expect(guessDrinkIcon('Voda perlivá', 'Nealko'), DrinkIcon.water);
    expect(guessDrinkIcon('Máslový croissant', 'Dezerty'), DrinkIcon.croissant);
    expect(guessDrinkIcon('Avokádový toast', 'Snídaně'), DrinkIcon.toast);
    expect(guessDrinkIcon('Míchaná vajíčka', 'Snídaně'), DrinkIcon.egg);
    expect(guessDrinkIcon('Granola s jogurtem', 'Snídaně'), DrinkIcon.bowl);
    // Neznámý produkt v kávové kategorii = šálek kávy.
    expect(guessDrinkIcon('Specialita dne', 'Káva'), DrinkIcon.espresso);
    // Jídlo bez nakreslené ikony (použije se ikona kategorie).
    expect(guessDrinkIcon('Burger', 'Jídlo'), isNull);

    // Ikona vybraná adminem má přednost před odhadem.
    const product = Product(
        name: 'Cappuccino', price: 65, category: 'Káva', description: '',
        icon: 'takeaway');
    expect(drinkIconOf(product), DrinkIcon.takeaway);
  });

  testWidgets('Admin vybere produktu ikonu', (WidgetTester tester) async {
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc(testUser.uid).set({'role': 'admin'});

    await pumpApp(tester, await buildTestApp(db: db));
    await scrollAndTap(tester, find.text('Menu'));
    await tester.tap(find.text('Espresso'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('S sebou'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('S sebou'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Uložit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uložit'));
    await tester.pumpAndSettle();

    final espresso = (await db
            .collection('products')
            .where('name', isEqualTo: 'Espresso')
            .get())
        .docs
        .single
        .data();
    expect(espresso['icon'], 'takeaway');
  });

  testWidgets('Admin v náhledu pro zákazníka objednávat nemůže',
      (WidgetTester tester) async {
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc(testUser.uid).set({'role': 'admin'});

    await pumpApp(tester, await buildTestApp(db: db));
    await scrollAndTap(tester, find.text('Zobrazit jako zákazník'));

    // Menu i košík fungují…
    await tester.tap(find.byTooltip('Přidat do košíku').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Košík').last);
    await tester.pumpAndSettle();

    // …ale objednat nejde.
    expect(find.textContaining('Náhled pro obsluhu a admina'), findsOneWidget);
    final button =
        tester.widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Objednat'));
    expect(button.onPressed, isNull);

    // A v Objednávkách nejsou tlačítka Přivolat obsluhu / Chci zaplatit.
    await tester.tap(find.text('Objednávky').last);
    await tester.pumpAndSettle();
    expect(find.text('Přivolat obsluhu'), findsNothing);
  });

  testWidgets('Admin přidá zákazníka do obsluhy v Zaměstnancích',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc(testUser.uid).set(
        {'role': 'admin', 'name': 'Klára', 'email': 'klara@test.cz'});
    await db.collection('users').doc('tomas').set(
        {'role': 'obsluha', 'name': 'Tomáš', 'email': 'tomas@test.cz'});
    await db.collection('users').doc('petra').set(
        {'role': 'zakaznik', 'name': 'Petra', 'email': 'petra@test.cz'});
    await db.collection('users').doc('jan').set(
        {'role': 'zakaznik', 'name': 'Jan', 'email': 'jan@test.cz'});

    await pumpApp(tester, await buildTestApp(db: db));
    await scrollAndTap(tester, find.text('Zaměstnanci'));

    expect(find.text('Obsluha a admin (2)'), findsOneWidget);
    expect(find.text('Admin (vy)'), findsOneWidget);

    // Vyhledávání bez diakritiky najde Petru, Jana schová.
    await tester.enterText(find.byType(TextField), 'petra');
    await tester.pumpAndSettle();
    expect(find.text('Jan'), findsNothing);

    await tester.tap(find.text('Do obsluhy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Přidat'));
    await tester.pumpAndSettle();

    final petra = await db.collection('users').doc('petra').get();
    expect(petra.data()!['role'], 'obsluha');
    expect(find.text('Obsluha a admin (3)'), findsOneWidget);
  });
}
