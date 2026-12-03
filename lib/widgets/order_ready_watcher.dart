import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/language.dart';
import '../models/order.dart';
import '../screens/order_detail_screen.dart';
import '../services/app_services.dart';

// Hlídá objednávky přihlášeného zákazníka a když je některá právě
// připravená, ukáže okno „Vaše objednávka je připravená!“ – ať je
// zákazník v aplikaci kdekoli (úvod, menu, profil, detail…).
//
// Je obalený kolem celé aplikace (MaterialApp.builder v main.dart),
// proto potřebuje [navigatorKey], aby mohl otevřít okno a detail
// objednávky nad jakoukoli obrazovkou.
class OrderReadyWatcher extends StatefulWidget {
  final AppServices services;
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;

  const OrderReadyWatcher({
    super.key,
    required this.services,
    required this.navigatorKey,
    required this.child,
  });

  @override
  State<OrderReadyWatcher> createState() => _OrderReadyWatcherState();
}

class _OrderReadyWatcherState extends State<OrderReadyWatcher> {
  StreamSubscription<User?>? userSubscription;
  StreamSubscription<List<Order>>? ordersSubscription;
  String? watchedUserId;

  // Poslední známý stav každé objednávky (podle ID).
  Map<String, OrderStatus>? lastStatuses;

  @override
  void initState() {
    super.initState();
    final auth = widget.services.auth;
    watchOrdersOf(auth.currentUser);
    userSubscription = auth.userChanges().listen(watchOrdersOf);
  }

  @override
  void dispose() {
    userSubscription?.cancel();
    ordersSubscription?.cancel();
    super.dispose();
  }

  // Začne sledovat objednávky přihlášeného uživatele (po odhlášení přestane).
  void watchOrdersOf(User? user) {
    if (user?.uid == watchedUserId) return;
    watchedUserId = user?.uid;
    ordersSubscription?.cancel();
    lastStatuses = null;
    if (user == null) return;
    ordersSubscription = widget.services.orders
        .watchMyOrders(user.uid)
        .listen(checkForReadyOrders, onError: (Object error) {});
  }

  // Porovná nové stavy s předchozími. Když se objednávka právě teď
  // změnila na „Připravena“, ukáže upozornění.
  void checkForReadyOrders(List<Order> orders) {
    final previous = lastStatuses;
    lastStatuses = {for (final order in orders) order.id: order.status};
    // Při prvním načtení jen zapamatujeme stavy – staré objednávky,
    // které už připravené byly, neoznamujeme.
    if (previous == null || !mounted) return;

    for (final order in orders) {
      final wasReady = previous[order.id] == OrderStatus.pripravena;
      if (order.status == OrderStatus.pripravena && !wasReady) {
        showReady(order);
      }
    }
  }

  // Okno uprostřed obrazovky, které zůstane, dokud ho zákazník nezavře.
  void showReady(Order order) {
    final navigatorContext = widget.navigatorKey.currentContext;
    if (navigatorContext == null) return;
    // V telefonu ještě zavibruje (na webu se nic nestane).
    HapticFeedback.vibrate();
    showDialog<void>(
      context: navigatorContext,
      builder: (context) => AlertDialog(
        icon: const Text('🎉', style: TextStyle(fontSize: 40)),
        title: Text(
          context.t.orderReady(order.number),
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.t.ok),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              openOrder(order.id);
            },
            child: Text(context.t.show),
          ),
        ],
      ),
    );
  }

  // Otevře detail objednávky se sledováním průběhu.
  void openOrder(String orderId) {
    widget.navigatorKey.currentState?.push(
      MaterialPageRoute(
        builder: (context) => OrderDetailScreen(
          orderId: orderId,
          orderService: widget.services.orders,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
