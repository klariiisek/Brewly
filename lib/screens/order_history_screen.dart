import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/cart.dart';
import '../models/order.dart';
import '../services/app_services.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/app_message.dart';
import '../widgets/empty_state.dart';
import '../widgets/status_badge.dart';
import '../widgets/table_service_card.dart';
import 'login_screen.dart';
import 'order_detail_screen.dart';
import '../l10n/language.dart';

class OrderHistoryScreen extends StatefulWidget {
  final AppServices services;
  final Cart cart;

  // Volitelné: tlačítko "Přejít do menu" u prázdného seznamu.
  final VoidCallback? onGoToMenu;

  // Náhled pro obsluhu/admina: bez tlačítek Přivolat obsluhu a Chci zaplatit.
  final bool isPreview;

  const OrderHistoryScreen({
    super.key,
    required this.services,
    required this.cart,
    this.onGoToMenu,
    this.isPreview = false,
  });

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  // Proud přihlášeného uživatele.
  late final Stream<User?> userStream;

  // Proud objednávek pro aktuálního uživatele. Vytvoří se znovu jen tehdy,
  // když se přihlásí někdo jiný (aby se databáze nedotazovala zbytečně často).
  String? streamUserId;
  Stream<List<Order>>? ordersStream;

  @override
  void initState() {
    super.initState();
    userStream = widget.services.auth.userChanges();
  }

  Stream<List<Order>> ordersFor(String userId) {
    if (userId != streamUserId || ordersStream == null) {
      streamUserId = userId;
      ordersStream = widget.services.orders.watchMyOrders(userId);
    }
    return ordersStream!;
  }

  void openLogin() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => LoginScreen(authService: widget.services.auth),
      ),
    );
  }

  Future<void> signOut() async {
    try {
      await widget.services.auth.signOut();
      if (!mounted) return;
      showAppMessage(context, context.t.signedOut);
    } catch (error) {
      if (!mounted) return;
      showAppMessage(context, context.t.signOutFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: userStream,
      // Než proud pošle první hodnotu, použije se aktuálně přihlášený uživatel.
      initialData: widget.services.auth.currentUser,
      builder: (context, userSnapshot) {
        final user = userSnapshot.data;

        return Scaffold(
          appBar: AppBar(
            title: Text(context.t.myOrders),
            actions: [
              if (user != null)
                IconButton(
                  icon: const Icon(Icons.logout),
                  tooltip: context.t.signOut,
                  onPressed: signOut,
                ),
            ],
          ),
          body: user == null
              ? EmptyState(
                  icon: Icons.person_outline,
                  title: context.t.signInTitle,
                  message: context.t.signInForOrders,
                  buttonText: context.t.signIn,
                  onPressed: openLogin,
                )
              : Column(
                  children: [
                    // Karta Přivolat obsluhu / Chci zaplatit.
                    // key: když se přihlásí jiný uživatel, karta se vytvoří znovu.
                    if (!widget.isPreview)
                      TableServiceCard(
                        key: ValueKey(user.uid),
                        services: widget.services,
                        cart: widget.cart,
                        user: user,
                      ),
                    Expanded(child: buildOrders(user)),
                  ],
                ),
        );
      },
    );
  }

  Widget buildOrders(User user) {
    return StreamBuilder<List<Order>>(
      stream: ordersFor(user.uid),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return EmptyState(
            icon: Icons.cloud_off,
            title: context.t.ordersLoadFailed,
            message: context.t.checkConnection,
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        // Nejnovější objednávka nahoře.
        final orders = snapshot.data!.reversed.toList();

        if (orders.isEmpty) {
          return EmptyState(
            icon: Icons.receipt_long_outlined,
            title: context.t.noOrdersYet,
            message: context.t.ordersAppearHere,
            buttonText: context.t.goToMenu,
            onPressed: widget.onGoToMenu,
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.only(top: 4, bottom: 16),
          itemCount: orders.length,
          itemBuilder: (context, index) => buildOrderCard(orders[index]),
        );
      },
    );
  }

  Widget buildOrderCard(Order order) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => OrderDetailScreen(
                orderId: order.id,
                orderService: widget.services.orders,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.t.orderNumber(order.number),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: context.colors.dark,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      // Kdy (dnes / datum), stůl a počet položek.
                      context.t.orderSummary(
                        orderDate(context.t, order.time),
                        order.tableNumber,
                        context.t.itemCount(order.items.length),
                      ),
                      style: TextStyle(color: context.colors.muted),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  StatusBadge(status: order.status),
                  const SizedBox(height: 8),
                  Text(
                    formatPrice(order.totalPrice),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: context.colors.primary,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
