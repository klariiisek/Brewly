import 'package:flutter/material.dart';

import '../models/loyalty.dart';
import '../models/order.dart';
import '../models/product.dart';
import '../models/service_request.dart';
import '../models/venue_settings.dart';
import '../services/app_services.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/app_message.dart';
import '../widgets/empty_state.dart';
import '../widgets/status_badge.dart';
import '../widgets/upcoming_reservations_banner.dart';
import '../l10n/language.dart';

// Text tlačítka podle toho, co obsluha s objednávkou udělá jako další.
String nextStatusAction(OrderStatus status) {
  switch (status) {
    case OrderStatus.prijata:
      return 'Začít připravovat';
    case OrderStatus.pripravujeSe:
      return 'Označit jako připravenou';
    case OrderStatus.pripravena:
      return 'Předáno zákazníkovi';
    case OrderStatus.dokoncena:
      return 'Dokončeno';
  }
}

// Kontrola ceny objednávky. Vrátí seznam upozornění (prázdný = v pořádku):
// - součet položek nesedí s celkovou cenou,
// - cena položky se liší od ceny v aktuálním menu.
// Pravidla databáze neumí projít všechny položky, proto kontroluje obsluha.
List<String> orderPriceWarnings(Order order, List<Product> menu) {
  final warnings = <String>[];
  // Od součtu položek se odečte odměna z razítkové karty.
  final expected = order.itemsTotal - order.rewardDiscount;
  if ((expected - order.totalPrice).abs() > 0.01) {
    warnings.add('Zkontrolujte cenu: položky dávají ${formatPrice(expected)}, '
        'objednávka je za ${formatPrice(order.totalPrice)}.');
  }
  // Odměna = přesně jeden kus produktu, který v objednávce opravdu je.
  final rewardItem = order.rewardItem;
  if (order.hasReward &&
      (rewardItem == null ||
          (rewardItem.product.price - order.rewardDiscount).abs() > 0.01)) {
    warnings.add('Odměna z razítkové karty nesedí s položkami objednávky.');
  }
  // U dokončených objednávek už porovnání s menu nemá smysl
  // (ceny v menu se mohly mezitím změnit).
  if (order.status == OrderStatus.dokoncena) return warnings;
  for (final item in order.items) {
    for (final product in menu) {
      if (item.product.id.isNotEmpty &&
          product.id == item.product.id &&
          (product.price - item.product.price).abs() > 0.01) {
        warnings.add('${item.product.name}: v menu ${formatPrice(product.price)}, '
            'v objednávce ${formatPrice(item.product.price)}.');
      }
    }
  }
  return warnings;
}

// Obrazovka pro obsluhu: požadavky zákazníků, aktivní a dokončené objednávky.
class StaffScreen extends StatefulWidget {
  final AppServices services;

  const StaffScreen({super.key, required this.services});

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  // Živé proudy z databáze (vytvoří se jen jednou).
  late final Stream<List<Order>> ordersStream;
  late final Stream<List<ServiceRequest>> requestsStream;

  // Aktuální menu – podle něj obsluha pozná, že cena objednávky nesedí.
  late final Stream<List<Product>> menuStream;
  List<Product> menu = [];

  @override
  void initState() {
    super.initState();
    ordersStream = widget.services.orders.watchStaffOrders();
    menuStream = widget.services.products.watchProducts();
    requestsStream = widget.services.requests.watchPendingRequests();
  }

  // Označí požadavek zákazníka jako vyřízený – zmizí ze seznamu.
  Future<void> markRequestDone(ServiceRequest request) async {
    try {
      await widget.services.requests.markDone(request.id);
      if (!mounted) return;
      showAppMessage(context, 'Stůl ${request.tableNumber}: vyřízeno');
    } catch (error) {
      if (!mounted) return;
      showAppMessage(context, 'Požadavek se nepodařilo vyřídit');
    }
  }

  // Ověření odměn: pro každou objednávku s odměnou jednou načteme všechny
  // objednávky zákazníka a spočítáme, jestli měl kartu opravdu plnou.
  // (Pravidla databáze to spočítat neumí – proto kontroluje obsluha.)
  final Map<String, Future<bool>> rewardChecks = {};

  Future<bool> checkReward(Order order) {
    return rewardChecks.putIfAbsent(order.id, () async {
      final venue = VenueScope.of(context);
      try {
        final orders =
            await widget.services.orders.loadCustomerOrders(order.userId);
        return isRewardValid(
          orders,
          order,
          categoryId: venue.loyaltyCategoryId,
          goal: venue.loyaltyGoal,
        );
      } catch (error) {
        // Načtení selhalo (např. výpadek sítě) – výsledek si nepamatujeme,
        // aby se ověření při dalším překreslení zkusilo znovu.
        rewardChecks.remove(order.id);
        rethrow;
      }
    });
  }

  // Uloží do databáze další stav objednávky. Obrazovka se pak překreslí
  // sama, protože databáze pošle změnu přes stream.
  Future<void> moveToNextStatus(Order order) async {
    try {
      await widget.services.orders.moveToNextStatus(order);
      if (!mounted) return;
      showAppMessage(
        context,
        'Objednávka #${order.number}: '
        '${orderStatusText(context.t, nextOrderStatus(order.status))}',
      );
    } catch (error) {
      if (!mounted) return;
      showAppMessage(context, 'Stav se nepodařilo změnit');
    }
  }

  @override
  Widget build(BuildContext context) {
    // Menu načítáme jen kvůli kontrole cen – když ještě nedorazilo,
    // kontroluje se jen součet položek.
    return StreamBuilder<List<Product>>(
      stream: menuStream,
      builder: (context, menuSnapshot) {
        menu = menuSnapshot.data ?? menu;
        return buildOrders();
      },
    );
  }

  Widget buildOrders() {
    return StreamBuilder<List<Order>>(
      stream: ordersStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Obsluha')),
            body: const EmptyState(
              icon: Icons.cloud_off,
              title: 'Objednávky se nepodařilo načíst',
              message: 'Zkontrolujte připojení k internetu.',
            ),
          );
        }
        if (!snapshot.hasData) {
          return Scaffold(
            appBar: AppBar(title: const Text('Obsluha')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final orders = snapshot.data!;

        // Druhý proud: požadavky zákazníků (než dorazí, bereme prázdný seznam).
        return StreamBuilder<List<ServiceRequest>>(
          stream: requestsStream,
          builder: (context, requestSnapshot) {
            return buildTabs(orders, requestSnapshot.data ?? []);
          },
        );
      },
    );
  }

  Widget buildTabs(List<Order> orders, List<ServiceRequest> requests) {
    // Rozdělení objednávek na aktivní a dokončené.
    // Aktivní: nejstarší nahoře, aby obsluha vyřizovala objednávky popořadě.
    final activeOrders =
        orders.where((order) => order.status != OrderStatus.dokoncena).toList();
    // Dokončené: jen dnešní, nejnovější nahoře (starší jsou v historii).
    final doneOrders = orders
        .where((order) =>
            order.status == OrderStatus.dokoncena && isToday(order.time))
        .toList()
        .reversed
        .toList();

    // DefaultTabController řídí přepínání mezi záložkami nahoře.
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Obsluha'),
          bottom: TabBar(
            // Tři záložky se nemusí vejít – dají se posouvat do stran.
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Požadavky (${requests.length})'),
              Tab(text: 'Aktivní (${activeOrders.length})'),
              Tab(text: 'Dokončené (${doneOrders.length})'),
            ],
          ),
        ),
        body: Column(
          children: [
            // Upozornění na hosty s rezervací v nejbližší hodině.
            UpcomingReservationsBanner(
              reservationService: widget.services.reservations,
            ),
            Expanded(
              child: TabBarView(
                children: [
                  buildRequestList(requests),
                  buildOrderList(
                    activeOrders,
                    emptyState: const EmptyState(
                      icon: Icons.coffee_maker_outlined,
                      title: 'Žádné aktivní objednávky',
                      message: 'Nové objednávky od zákazníků se objeví tady.',
                    ),
                  ),
                  buildOrderList(
                    doneOrders,
                    emptyState: const EmptyState(
                      icon: Icons.task_alt,
                      title: 'Dnes zatím nic dokončeného',
                      message: 'Dnešní vyřízené objednávky se přesunou sem.',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildRequestList(List<ServiceRequest> requests) {
    if (requests.isEmpty) {
      return const EmptyState(
        icon: Icons.notifications_none,
        title: 'Žádné požadavky',
        message: 'Když zákazník přivolá obsluhu nebo chce zaplatit, '
            'objeví se to tady.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: requests.length,
      itemBuilder: (context, index) => buildRequestCard(requests[index]),
    );
  }

  // Karta požadavku: stůl, co zákazník chce, kdo a kdy, tlačítko Vyřízeno.
  Widget buildRequestCard(ServiceRequest request) {
    final isPayment = request.type == RequestType.platba;
    // Platba karamelově, přivolání hnědě.
    final color = isPayment ? context.colors.accent : context.colors.primary;
    final time = request.createdAt;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(AppRadius.medium),
              ),
              child: Icon(
                isPayment
                    ? Icons.payments_outlined
                    : Icons.notifications_active_outlined,
                color: color,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Stůl ${request.tableNumber} • ${requestTypeText(request.type)}',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: context.colors.dark,
                    ),
                  ),
                  Text(
                    time == null
                        ? request.customerName
                        : '${request.customerName} • ${formatTime(time)}',
                    style: TextStyle(color: context.colors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () => markRequestDone(request),
              child: const Text('Vyřízeno'),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildOrderList(List<Order> orders, {required Widget emptyState}) {
    if (orders.isEmpty) {
      return emptyState;
    }
    return ListView.builder(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: orders.length,
      itemBuilder: (context, index) => buildOrderCard(orders[index]),
    );
  }

  // Karta jedné objednávky pro obsluhu.
  Widget buildOrderCard(Order order) {
    final orderNumber = order.number;
    final isDone = order.status == OrderStatus.dokoncena;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Stůl, číslo objednávky a stav.
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: context.colors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.medium),
                  ),
                  child: Center(
                    child: Text(
                      '${order.tableNumber}',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: context.colors.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Stůl ${order.tableNumber}',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: context.colors.dark,
                        ),
                      ),
                      Text(
                        // Starší objednávky jméno zákazníka nemají.
                        order.customerName.isEmpty
                            ? '#$orderNumber • ${formatOrderDate(order.time)} • '
                                '${formatPrice(order.totalPrice)}'
                            : '#$orderNumber • ${formatOrderDate(order.time)} • '
                                '${order.customerName} • '
                                '${formatPrice(order.totalPrice)}',
                        style: TextStyle(color: context.colors.muted),
                      ),
                    ],
                  ),
                ),
                StatusBadge(status: order.status),
              ],
            ),
            const Divider(height: 24),

            // Položky objednávky.
            // Upozornění, když cena objednávky nesedí (např. kdyby někdo
            // obešel aplikaci a poslal objednávku s vymyšlenou cenou).
            for (final warning in orderPriceWarnings(order, menu))
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .error
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.small),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      size: 18,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(warning)),
                  ],
                ),
              ),
            for (final item in order.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${item.quantity}× ${item.product.name}',
                      style: const TextStyle(fontSize: 15),
                    ),
                    // Možnosti zvýrazněné – podle nich obsluha nápoj
                    // připravuje (např. „Mléko: Ovesné“).
                    if (item.options.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 22),
                        child: Text(
                          item.optionsText,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: context.colors.accent,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            if (order.hasReward) buildRewardNote(order),

            // Tlačítko pro posun na další stav (u dokončených se nezobrazí).
            if (!isDone) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => moveToNextStatus(order),
                  child: Text(nextStatusAction(order.status)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Pod položkami: který kus je zdarma a jestli má zákazník kartu plnou.
  Widget buildRewardNote(Order order) {
    final name = order.rewardItem?.product.name ?? 'produkt';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: FutureBuilder<bool>(
        future: checkReward(order),
        builder: (context, snapshot) {
          // Ověření se nepovedlo – obsluha zkontroluje kartu sama
          // (dřív tu zůstalo navždy „ověřuji kartu…“).
          if (snapshot.hasError) {
            return Row(
              children: [
                Icon(Icons.wifi_off, size: 18, color: context.colors.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '1× $name zdarma – kartu se nepodařilo ověřit, '
                    'zkontrolujte ji ručně',
                    style: TextStyle(
                      color: context.colors.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            );
          }
          final isValid = snapshot.data;
          final color = isValid == false
              ? Theme.of(context).colorScheme.error
              : AppColors.success;
          return Row(
            children: [
              Icon(
                isValid == false
                    ? Icons.warning_amber_rounded
                    : Icons.card_giftcard,
                size: 18,
                color: color,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isValid == null
                      ? '1× $name zdarma – ověřuji kartu…'
                      : isValid
                          ? '1× $name zdarma – karta ověřena ✓'
                          : '1× $name zdarma – zákazník NEMÁ plnou kartu!',
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
