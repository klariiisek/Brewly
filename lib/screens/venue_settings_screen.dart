import 'dart:convert';

import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../models/menu_category.dart';
import '../models/reservation.dart';
import '../models/venue_settings.dart';
import '../services/app_services.dart';
import '../theme/app_theme.dart';
import '../config/palettes.dart';
import '../utils/format.dart';
import '../widgets/app_message.dart';
import '../widgets/venue_hero.dart';
import '../widgets/venue_pattern.dart';
import 'categories_screen.dart';

// Nastavení podniku pro admina: název, slogan, typ a barva.
// Nahoře je živý náhled – změny se projeví v aplikaci až po uložení.
class VenueSettingsScreen extends StatefulWidget {
  final AppServices services;

  const VenueSettingsScreen({super.key, required this.services});

  @override
  State<VenueSettingsScreen> createState() => _VenueSettingsScreenState();
}

class _VenueSettingsScreenState extends State<VenueSettingsScreen> {
  final formKey = GlobalKey<FormState>();
  final nameController = TextEditingController();
  final sloganController = TextEditingController();
  final announcementController = TextEditingController();
  final addressController = TextEditingController();
  final wifiNameController = TextEditingController();
  final wifiPasswordController = TextEditingController();
  late String colorKey;
  late VenueType type;

  // Razítková karta.
  late bool loyaltyEnabled;
  late String loyaltyCategoryId;
  late int loyaltyGoal;
  late final Stream<List<MenuCategory>> categoriesStream;

  // Otevírací doba po dnech (0 = pondělí; null = ten den zavřeno).
  late List<DayHours?> openingDays;

  // Heslo k Wi-Fi je v samostatném dokumentu – načte se zvlášť.
  // Dokud se nenačte, neukládáme ho (aby se omylem nesmazalo).
  bool isPasswordLoaded = false;
  String savedWifiPassword = '';

  @override
  void initState() {
    super.initState();
    categoriesStream = widget.services.products.categories.watchCategories();
    loadWifiPassword();
  }

  Future<void> loadWifiPassword() async {
    final settings = widget.services.settings;
    try {
      final password = await settings.loadWifiPassword();
      if (!mounted) return;
      // Jednorázový převod: heslo ze starého (veřejného) místa se ukáže
      // v poli a při uložení se přesune do soukromého dokumentu.
      final oldPassword = VenueScope.of(context).oldWifiPassword;
      setState(() {
        isPasswordLoaded = true;
        savedWifiPassword = password;
        if (wifiPasswordController.text.isEmpty) {
          wifiPasswordController.text =
              password.isNotEmpty ? password : oldPassword;
        }
      });
    } catch (error) {
      // Heslo se nenačetlo – pole zůstane prázdné a neuloží se
      // (isPasswordLoaded zůstane false), aby se heslo nesmazalo.
    }
  }

  bool isLoaded = false;
  bool isSaving = false;

  // Současné nastavení načteme jen jednou, když je obrazovka poprvé
  // vložená do aplikace (v initState ještě VenueScope.of nejde použít).
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (isLoaded) return;
    isLoaded = true;
    final settings = VenueScope.of(context);
    nameController.text = settings.name;
    sloganController.text = settings.slogan;
    announcementController.text = settings.announcement;
    addressController.text = settings.address;
    wifiNameController.text = settings.wifiName;
    colorKey = settings.colorKey;
    type = settings.type;
    loyaltyEnabled = settings.loyaltyEnabled;
    loyaltyCategoryId = settings.loyaltyCategoryId;
    loyaltyGoal = settings.loyaltyGoal;
    openingDays = List.of(settings.openingDays);
  }

  @override
  void dispose() {
    nameController.dispose();
    sloganController.dispose();
    announcementController.dispose();
    addressController.dispose();
    wifiNameController.dispose();
    wifiPasswordController.dispose();
    super.dispose();
  }

  // Nastavení tak, jak je právě vyplněné na obrazovce. Vezmeme současné
  // nastavení a změníme jen to, co je na této obrazovce (otevřeno/zavřeno
  // zůstane, jak je).
  VenueSettings editedSettings() {
    return VenueScope.of(context).copyWith(
      name: nameController.text.trim(),
      slogan: sloganController.text.trim(),
      colorKey: colorKey,
      type: type,
      announcement: announcementController.text.trim(),
      address: addressController.text.trim(),
      wifiName: wifiNameController.text.trim(),
      loyaltyEnabled: loyaltyEnabled,
      loyaltyCategoryId: loyaltyCategoryId,
      loyaltyGoal: loyaltyGoal,
      openingDays: openingDays,
    );
  }

  // Liší se vyplněné nastavení od uloženého? (Porovnáme je jako text.)
  bool get hasChanges =>
      jsonEncode(editedSettings().toMap()) !=
          jsonEncode(VenueScope.of(context).toMap()) ||
      wifiPasswordController.text.trim() != savedWifiPassword;

  // Uloží nastavení. Vrátí true, když se to povedlo.
  Future<bool> save() async {
    if (!formKey.currentState!.validate()) return false;
    if (loyaltyEnabled && loyaltyCategoryId.isEmpty) {
      showAppMessage(context, 'Vyberte kategorii pro razítkovou kartu');
      return false;
    }

    final settings = editedSettings();
    setState(() => isSaving = true);
    try {
      final password = wifiPasswordController.text.trim();
      await widget.services.settings.saveSettings(
        settings,
        // Nenačtené heslo neukládáme – jen když ho admin sám vyplnil.
        wifiPassword:
            isPasswordLoaded || password.isNotEmpty ? password : null,
      );
      savedWifiPassword = password;
      if (!mounted) return false;
      showAppMessage(context, 'Nastavení uloženo');
      return true;
    } catch (error) {
      if (!mounted) return false;
      showAppMessage(context, 'Nastavení se nepodařilo uložit');
      return false;
    } finally {
      if (mounted) setState(() => isSaving = false);
    }
  }

  // Odchod z obrazovky (šipka zpět, gesto, tlačítko prohlížeče).
  // S neuloženými změnami se nejdřív zeptáme – jinak by se tiše zahodily.
  Future<void> leave() async {
    if (!hasChanges) {
      Navigator.pop(context);
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Máte neuložené změny'),
        content: const Text('Chcete změny v nastavení podniku uložit?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'zustat'),
            child: const Text('Zůstat'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'zahodit'),
            child: const Text('Zahodit'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, 'ulozit'),
            child: const Text('Uložit'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'zahodit' || (choice == 'ulozit' && await save())) {
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    // PopScope zachytí odchod z obrazovky, aby šlo upozornit na
    // neuložené změny (o odchodu rozhoduje leave()).
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) leave();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Nastavení podniku')),
        body: Form(
          key: formKey,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              buildPreview(),
              const SizedBox(height: 24),
              buildSectionTitle('Název a slogan'),
              TextFormField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Název podniku'),
                maxLength: AppConfig.maxVenueNameLength,
                textCapitalization: TextCapitalization.sentences,
                // Při psaní se hned překreslí náhled.
                onChanged: (_) => setState(() {}),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Zadejte název podniku'
                    : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: sloganController,
                decoration: const InputDecoration(
                  labelText: 'Slogan',
                  hintText: 'Např. Vítejte v naší kavárně',
                ),
                maxLength: AppConfig.maxSloganLength,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              buildSectionTitle('Typ podniku'),
              buildTypePicker(),
              const SizedBox(height: 24),
              buildSectionTitle('Barva aplikace'),
              buildPalettePicker(),
              const SizedBox(height: 24),
              buildSectionTitle('Oznámení v menu'),
              TextFormField(
                controller: announcementController,
              onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Oznámení (nepovinné)',
                  hintText: 'Např. Dnes −20 % na všechny dezerty',
                  prefixIcon: Icon(Icons.campaign_outlined),
                ),
                maxLength: AppConfig.maxAnnouncementLength,
                textCapitalization: TextCapitalization.sentences,
              ),
              Text(
                'Zobrazí se zákazníkům nahoře v menu. '
                'Když pole vymažete, oznámení zmizí.',
                style: TextStyle(color: context.colors.muted),
              ),
              const SizedBox(height: 24),
              buildSectionTitle('Informace pro zákazníky'),
              TextFormField(
                controller: addressController,
                decoration: const InputDecoration(
                  labelText: 'Adresa',
                  prefixIcon: Icon(Icons.place_outlined),
                ),
                maxLength: AppConfig.maxAddressLength,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: wifiNameController,
                decoration: const InputDecoration(
                  labelText: 'Název Wi-Fi',
                  prefixIcon: Icon(Icons.wifi),
                ),
                maxLength: AppConfig.maxWifiLength,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: wifiPasswordController,
                decoration: const InputDecoration(
                  labelText: 'Heslo k Wi-Fi',
                  prefixIcon: Icon(Icons.key_outlined),
                ),
                maxLength: AppConfig.maxWifiLength,
              ),
              const SizedBox(height: 24),
              buildSectionTitle('Otevírací doba'),
              buildOpeningDays(),
              const SizedBox(height: 24),
              buildSectionTitle('Razítková karta'),
              buildLoyaltySettings(),
              const SizedBox(height: 24),
              // Kategorie mají vlastní obrazovku (změny se tam ukládají hned).
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  leading: Icon(
                    Icons.category_outlined,
                    color: context.colors.primary,
                  ),
                  title: const Text('Kategorie a jejich pořadí'),
                  subtitle: const Text('Přidat, přejmenovat, seřadit'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          CategoriesScreen(services: widget.services),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: isSaving ? null : save,
                child: Text(isSaving ? 'Ukládám…' : 'Uložit nastavení'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.bold,
          color: context.colors.dark,
        ),
      ),
    );
  }

  // Náhled úvodu v právě vybrané barvě. Theme(...) = uvnitř náhledu platí
  // jiné téma než ve zbytku obrazovky.
  Widget buildPreview() {
    // Barvy vybrané palety – v tmavém režimu její tmavá varianta,
    // aby náhled vypadal přesně jako aplikace u zákazníka.
    final light = paletteFor(colorKey).colors;
    final colors = context.colors.isDark ? darkColors(light) : light;
    final name = nameController.text.trim();
    final slogan = sloganController.text.trim();
    final today = openingDays[DateTime.now().weekday - 1];

    return Theme(
      data: AppTheme.build(colors),
      child: Builder(
        builder: (context) => ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.large),
          child: Container(
            decoration: BoxDecoration(
              color: colors.background,
              borderRadius: BorderRadius.circular(AppRadius.large),
              border: Border.all(color: colors.muted.withValues(alpha: 0.25)),
            ),
            // Stejný vzor v pozadí jako v celé aplikaci (zrnka, posypky…).
            child: CustomPaint(
              painter: VenuePatternPainter(
                type: type,
                color: colors.primary.withValues(
                  alpha: colors.isDark ? 0.09 : 0.06,
                ),
                cutColor: colors.background,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                child: Column(
                  children: [
                    Text(
                      'NÁHLED ÚVODU',
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 2,
                        color: colors.muted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Ilustrace v kruhu jako na úvodní obrazovce.
                    Container(
                      width: 140,
                      height: 140,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          center: const Alignment(0, -0.2),
                          colors: [
                            colors.surface,
                            Color.alphaBlend(
                              colors.primary.withValues(alpha: 0.12),
                              colors.background,
                            ),
                          ],
                          stops: const [0.25, 1],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: VenueHero(type: type, size: 108),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      name.isEmpty ? 'Název podniku' : name,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                        color: colors.dark,
                      ),
                    ),
                    if (slogan.isNotEmpty)
                      Text(
                        slogan,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: colors.muted),
                      ),
                    const SizedBox(height: 8),
                    // Dnešní otevírací doba (jak ji uvidí zákazník).
                    Text(
                      today == null
                          ? 'Dnes zavřeno'
                          : 'Dnes ${hoursText(today)}',
                      style: TextStyle(fontSize: 13, color: colors.muted),
                    ),
                    if (announcementController.text.trim().isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: colors.accent.withValues(alpha: 0.16),
                          borderRadius:
                              BorderRadius.circular(AppRadius.medium),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.campaign_outlined,
                                color: colors.accent, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                announcementController.text.trim(),
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: colors.dark,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () {},
                        child: const Text('Prohlédnout menu'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {},
                        icon: const Icon(Icons.event_seat_outlined),
                        label: const Text('Rezervovat stůl'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }


  Widget buildTypePicker() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final venueType in VenueType.values)
          ChoiceChip(
            avatar: Icon(venueType.icon, size: 18),
            label: Text(venueType.label),
            selected: venueType == type,
            showCheckmark: false,
            onSelected: (_) => setState(() => type = venueType),
          ),
      ],
    );
  }

  // Kolečka s barvami palet. Vybraná má fajfku.
  Widget buildPalettePicker() {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (final palette in palettes)
          Tooltip(
            message: palette.label,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => setState(() => colorKey = palette.key),
              child: Column(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [palette.colors.primary, palette.colors.accent],
                      ),
                      border: Border.all(
                        color: palette.key == colorKey
                            ? context.colors.dark
                            : Colors.transparent,
                        width: 3,
                      ),
                    ),
                    child: palette.key == colorKey
                        ? const Icon(Icons.check, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: 76,
                    child: Text(
                      palette.label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        color: context.colors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // Razítková karta: zapnout, vybrat kategorii a počet razítek.
  Widget buildLoyaltySettings() {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Zapnout razítkovou kartu'),
              subtitle: Text(
                'Za každý kus z vybrané kategorie dostane zákazník razítko. '
                'Když kartu nasbírá, další kus má zdarma.',
                style: TextStyle(color: context.colors.muted),
              ),
              value: loyaltyEnabled,
              onChanged: (value) => setState(() => loyaltyEnabled = value),
            ),
            if (loyaltyEnabled) ...[
              const SizedBox(height: 8),
              Text('Razítka za kategorii',
                  style: TextStyle(color: context.colors.muted)),
              const SizedBox(height: 8),
              StreamBuilder<List<MenuCategory>>(
                stream: categoriesStream,
                builder: (context, snapshot) {
                  final categories = snapshot.data ?? [];
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final category in categories)
                        ChoiceChip(
                          label: Text(category.name),
                          selected: category.id == loyaltyCategoryId,
                          onSelected: (_) => setState(
                            () => loyaltyCategoryId = category.id,
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              Text('Kolikátý kus je zdarma',
                  style: TextStyle(color: context.colors.muted)),
              const SizedBox(height: 8),
              // Velké − a + kolem čísla (povoleno 3 až 20 razítek).
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filledTonal(
                    icon: const Icon(Icons.remove),
                    tooltip: 'Méně',
                    onPressed: loyaltyGoal > AppConfig.minLoyaltyGoal
                        ? () => setState(() => loyaltyGoal--)
                        : null,
                  ),
                  SizedBox(
                    width: 64,
                    child: Text(
                      '$loyaltyGoal',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: context.colors.dark,
                      ),
                    ),
                  ),
                  IconButton.filledTonal(
                    icon: const Icon(Icons.add),
                    tooltip: 'Více',
                    onPressed: loyaltyGoal < AppConfig.maxLoyaltyGoal
                        ? () => setState(() => loyaltyGoal++)
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Každý $loyaltyGoal. kus zdarma – zákazník nasbírá '
                '${formatStampCount(loyaltyGoal - 1)} '
                '(můžete nastavit ${AppConfig.minLoyaltyGoal}. až '
                '${AppConfig.maxLoyaltyGoal}. kus). '
                'Nezapomeňte nastavení uložit.',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.colors.muted, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Otevírací doba pro každý den v týdnu: přepínač (otevřeno?) a čas
  // od–do. Zákazník ji vidí v informacích o podniku a podle ní se mu
  // nabízejí časy rezervací – každý podnik má jinou otevírací dobu.
  Widget buildOpeningDays() {
    const dayNames = ['Po', 'Út', 'St', 'Čt', 'Pá', 'So', 'Ne'];
    // „… jako v pondělí“, „… jako v úterý“ (český 6. pád).
    const dayNamesLong = [
      'v pondělí', 'v úterý', 've středu', 've čtvrtek',
      'v pátek', 'v sobotu', 'v neděli',
    ];
    final firstOpenIndex = openingDays.indexWhere((day) => day != null);
    final int? firstOpenDay = firstOpenIndex == -1 ? null : firstOpenIndex;
    final colors = context.colors;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Kdy má podnik otevřeno. Vypnutý den = zavřeno. Rezervovat stůl '
              'jde nejpozději ${AppConfig.lastReservationBeforeClosingMinutes} '
              'minut před zavřením.',
              style: TextStyle(color: colors.muted),
            ),
            const SizedBox(height: 8),
            for (var day = 0; day < 7; day++)
              Row(
                children: [
                  SizedBox(
                    width: 32,
                    child: Text(
                      dayNames[day],
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: colors.dark,
                      ),
                    ),
                  ),
                  Switch(
                    value: openingDays[day] != null,
                    onChanged: (isOn) => setState(() {
                      openingDays[day] = isOn
                          ? VenueSettings.defaultOpeningDays[day]
                          : null;
                    }),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: buildDayHours(day)),
                ],
              ),
            // Rychlé nastavení: časy prvního otevřeného dne zkopíruje
            // do ostatních otevřených dnů. Zavřené dny nechá zavřené.
            if (firstOpenDay != null) ...[
              const SizedBox(height: 4),
              TextButton.icon(
                icon: const Icon(Icons.copy_all_outlined, size: 18),
                label: Text(
                  'Otevřeným dnům nastavit časy jako '
                  '${dayNamesLong[firstOpenDay]}',
                ),
                onPressed: () => setState(() {
                  final hours = openingDays[firstOpenDay];
                  openingDays = [
                    for (final day in openingDays) day == null ? null : hours,
                  ];
                }),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Výběr „od – do“ pro jeden den (nebo text, že je ten den zavřeno).
  Widget buildDayHours(int day) {
    final hours = openingDays[day];
    if (hours == null) {
      return Text(
        'zavřeno',
        style: TextStyle(color: context.colors.muted),
      );
    }
    // Celý den po půl hodinách: 00:00, 00:30 … 24:00 (půlnoc).
    final times = [for (var minute = 0; minute <= 24 * 60; minute += 30) minute];
    DropdownButton<int> picker(int value, ValueChanged<int> onChanged) {
      return DropdownButton<int>(
        value: value,
        isDense: true,
        underline: const SizedBox.shrink(),
        menuMaxHeight: 320,
        items: [
          for (final minute in times)
            DropdownMenuItem(value: minute, child: Text(minutesText(minute))),
        ],
        onChanged: (minute) {
          if (minute != null) setState(() => onChanged(minute));
        },
      );
    }

    // Když by začátek byl po konci, posune se i druhý čas.
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: [
        picker(
          hours.from,
          (from) => openingDays[day] =
              DayHours(from, from > hours.to ? from : hours.to),
        ),
        const Text('–'),
        picker(
          hours.to,
          (to) => openingDays[day] =
              DayHours(to < hours.from ? to : hours.from, to),
        ),
      ],
    );
  }
}
