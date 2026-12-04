// "hide Order": Firestore má vlastní třídu Order, my chceme používat tu naši.
import 'package:cloud_firestore/cloud_firestore.dart' hide Order;

import '../models/cart_item.dart';
import '../models/order.dart';
import '../utils/streams.dart';

// Služba, která se stará o objednávky v databázi Firestore.
class OrderService {
  final FirebaseFirestore db;

  OrderService(this.db);

  // Kolekce "orders" v databázi.
  CollectionReference<Map<String, dynamic>> get _orders =>
      db.collection('orders');

  // Čísla objednávek – náhrada AUTO_INCREMENT z relačních databází.
  // Firestore čísla 1, 2, 3… sám nepřiděluje, proto si v dokumentu
  // orderNumbers/today pamatujeme poslední přidělené číslo ("last")
  // a den, ke kterému patří ("day").
  DocumentReference<Map<String, dynamic>> get _counter =>
      db.collection('orderNumbers').doc('today');

  // Dnešní den jako číslo, např. 16. 10. 2026 → 20261016.
  // Počítá se v čase UTC – stejně jako v pravidlech databáze, která
  // kontrolují den podle hodin serveru (čísla se tak nulují v 1:00 / 2:00).
  static int dayKey(DateTime time) {
    final utc = time.toUtc();
    return utc.year * 10000 + utc.month * 100 + utc.day;
  }

  // ID dokumentu objednávky: den a číslo, např. "20261203_15".
  static String orderIdFor(int day, int number) => '${day}_$number';

  // Další číslo objednávky: stejný den = o jedno víc, nový den = znovu 1.
  static int nextNumber(Map<String, dynamic>? counter, int today) {
    final lastDay = counter?['day'] as int?;
    final last = counter?['last'] as int? ?? 0;
    return lastDay == today ? last + 1 : 1;
  }

  // Uloží novou objednávku do databáze a vrátí její ID.
  Future<String> createOrder({
    required List<CartItem> items,
    required double totalPrice,
    required int tableNumber,
    required String tableCode,
    required String userId,
    required String customerName,
    // Odměna z razítkové karty (null = bez odměny).
    String? rewardProductId,
    double rewardDiscount = 0,
    int rewardStamps = 0,
  }) async {
    late DocumentReference<Map<String, dynamic>> newOrder;

    // Transakce: přečtení počítadla, jeho zvýšení a uložení objednávky
    // proběhne jako jeden celek. Když objednají dva zákazníci ve stejnou
    // chvíli, nedostanou stejné číslo objednávky.
    await db.runTransaction((transaction) async {
      final counter = await transaction.get(_counter);
      final today = dayKey(DateTime.now());
      final number = nextNumber(counter.data(), today);
      // ID objednávky = den a číslo (např. 20261203_15). Pravidla databáze
      // díky tomu ověří, že se počítadlo zvýšilo jen spolu s objednávkou.
      newOrder = _orders.doc(orderIdFor(today, number));

      transaction.set(_counter, {'last': number, 'day': today});
      transaction.set(newOrder, {
        'number': number,
        'items': items.map((item) => item.toMap()).toList(),
        'totalPrice': totalPrice,
        'tableNumber': tableNumber,
        // Tajný kód stolu – ověří ho bezpečnostní pravidla, uložený zůstane jen
        // jako důkaz, že zákazník u stolu opravdu byl.
        'tableCode': tableCode,
        'status': OrderStatus.prijata.name,
        'userId': userId,
        'customerName': customerName,
        'createdAt': FieldValue.serverTimestamp(),
        if (rewardProductId != null) ...{
          'rewardProductId': rewardProductId,
          'rewardDiscount': rewardDiscount,
          'rewardStamps': rewardStamps,
        },
      });
    });

    return newOrder.id;
  }

  // Seřadí objednávky podle času vytvoření (nejstarší první).
  // Podle čísla řadit nejde – čísla se každý den opakují.
  static List<Order> _sortByTime(List<Order> orders) {
    orders.sort((a, b) => a.time.compareTo(b.time));
    return orders;
  }

  static List<Order> _ordersFrom(QuerySnapshot<Map<String, dynamic>> snapshot) {
    return snapshot.docs
        .map((doc) => Order.fromMap(doc.id, doc.data()))
        .toList();
  }

  // Živý proud objednávek pro obsluhu: jen ty, které potřebuje vidět –
  // všechny nedokončené (i ze včerejška) a všechny dnešní.
  // Nestahuje celou historii, takže zůstane rychlý i po roce provozu.
  Stream<List<Order>> watchStaffOrders() {
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);

    final active = _orders.where('status', whereIn: [
      OrderStatus.prijata.name,
      OrderStatus.pripravujeSe.name,
      OrderStatus.pripravena.name,
    ]).snapshots();
    final today = _orders
        .where('createdAt',
            isGreaterThanOrEqualTo: Timestamp.fromDate(startOfToday))
        .snapshots();

    // Dnešní nedokončené objednávky jsou v obou seznamech – podle ID
    // je spojíme, aby tam nebyly dvakrát.
    return combineStreams(active, today, (activeSnap, todaySnap) {
      final byId = {
        for (final order in _ordersFrom(todaySnap)) order.id: order,
        for (final order in _ordersFrom(activeSnap)) order.id: order,
      };
      return _sortByTime(byId.values.toList());
    });
  }

  // Živý proud objednávek jednoho zákazníka, seřazených podle času.
  Stream<List<Order>> watchMyOrders(String userId) {
    return _orders
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map((snapshot) {
      final orders = snapshot.docs
          .map((doc) => Order.fromMap(doc.id, doc.data()))
          .toList();
      // Řadíme až v aplikaci: kombinace where + orderBy by ve Firestore
      // vyžadovala zvláštní index.
      return _sortByTime(orders);
    });
  }

  // Statistiky pro admina: živě všechny objednávky od zadaného času
  // (aktuální i předchozí období kvůli srovnání).
  Stream<List<Order>> watchOrdersSince(DateTime since) {
    return _orders
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
        .snapshots()
        .map(_ordersFrom);
  }

  // Jednorázově načte všechny objednávky zákazníka – obsluha podle nich
  // ověří, že má zákazník na odměnu opravdu plnou razítkovou kartu.
  Future<List<Order>> loadCustomerOrders(String userId) async {
    final snapshot = await _orders.where('userId', isEqualTo: userId).get();
    return _ordersFrom(snapshot);
  }

  // Živý proud jedné objednávky (pro detail). Když neexistuje, pošle null.
  Stream<Order?> watchOrder(String id) {
    return _orders.doc(id).snapshots().map((doc) {
      final data = doc.data();
      if (data == null) return null;
      return Order.fromMap(doc.id, data);
    });
  }

  // Posune objednávku na další stav (např. Přijata -> Připravuje se).
  Future<void> moveToNextStatus(Order order) {
    return _orders.doc(order.id).update({
      'status': nextOrderStatus(order.status).name,
    });
  }
}
