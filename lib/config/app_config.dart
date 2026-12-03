// ============================================================================
//  KONFIGURACE APLIKACE
// ============================================================================
//
// Tady je všechno, co nastavuje PROGRAMÁTOR při nasazení aplikace pro
// konkrétní podnik. Za provozu se to nemění – změna znamená upravit tento
// soubor a aplikaci znovu sestavit a nahrát na web.
//
// Naopak to, co mění VEDOUCÍ PODNIKU (admin) přímo v aplikaci – název,
// barva, otevřeno/zavřeno, oznámení… – je v databázi (dokument
// settings/venue), aby se to změnilo hned všem zákazníkům.
//
// Barevné palety, ze kterých admin vybírá, jsou v souboru palettes.dart.
//
// ⚠️ Limity označené [pravidla] jsou zapsané i v souboru firestore.rules
//    (pravidla databáze neumí číst soubory aplikace). Při změně je potřeba
//    upravit obě místa.
class AppConfig {
  // ---------- Aplikace ----------

  // Adresa, na které aplikace běží. Je v QR kódech na stolech.
  static const String appUrl = 'https://brewly-9e944.web.app';

  // Přihlášení přes Google v aplikaci pro Android: ID „webového klienta“
  // z Firebase (google-services.json, client_type 3). Není tajné – Google
  // podle něj jen pozná, pro který projekt se přihlašuje.
  static const String googleWebClientId =
      '293355752303-jkcja05ti33f95o97u6e344ktjom2072.apps.googleusercontent.com';

  // ---------- Podnik ----------

  // Počet stolů. Každý stůl má QR kód s tajným kódem. [pravidla]
  static const int tableCount = 10;

  // Délka tajného kódu stolu (např. K7P2X9).
  static const int tableCodeLength = 6;

  // Výchozí vzhled podniku – platí, dokud admin v aplikaci nic nenastaví.
  static const String defaultVenueName = 'Brewly';
  static const String defaultSlogan = 'Vítejte v naší kavárně';
  static const String defaultColor = 'kava'; // klíč palety z palettes.dart
  static const String defaultVenueType = 'kavarna';

  // ---------- Menu a objednávky ----------

  // Nejvyšší cena jednoho produktu v Kč. [pravidla]
  static const double maxProductPrice = 10000;

  // Nejdelší název a popis produktu (počet znaků). [pravidla]
  static const int maxProductNameLength = 60;
  static const int maxProductDescriptionLength = 300;

  // Možnosti produktů (mléko, sirup…): délka názvu skupiny i volby,
  // nejvíc voleb ve skupině a skupin u jednoho produktu. [pravidla]
  static const int maxOptionNameLength = 40;
  static const int maxOptionChoices = 20;
  static const int maxOptionGroupsPerProduct = 10;
  static const double maxOptionPrice = 1000;

  // Nejvíc položek v jedné objednávce. [pravidla]
  static const int maxOrderItems = 50;

  // Nejvíc produktů v jednom nahrání z CSV (Firestore zvládne max. 500
  // zápisů najednou, kategorie potřebují pár zápisů navíc).
  static const int maxCsvProducts = 400;

  // ---------- Délky textů (počet znaků) ----------

  static const int maxVenueNameLength = 40; // [pravidla]
  static const int maxSloganLength = 80; // [pravidla]
  static const int maxAnnouncementLength = 120; // [pravidla]
  static const int maxAddressLength = 100; // [pravidla]
  static const int maxWifiLength = 50; // [pravidla]
  static const int maxCategoryNameLength = 40; // [pravidla]
  static const int maxUserNameLength = 40;

  // ---------- Razítková karta ----------

  // Kolikátý kus je zdarma, např. 10 = každá 10. káva zdarma
  // (zákazník nasbírá 9 razítek). Admin může změnit v nastavení.
  static const int defaultLoyaltyGoal = 10;
  static const int minLoyaltyGoal = 3; // [pravidla]
  static const int maxLoyaltyGoal = 20; // [pravidla]

  // ---------- Rezervace ----------

  // Na kolik dní dopředu jde rezervovat. [pravidla: o den víc, 31]
  static const int reservationDaysAhead = 30;

  // Výchozí otevírací doba pro každý den, dokud admin v Nastavení
  // podniku nenastaví vlastní. V minutách od půlnoci: 8:00 až 20:00.
  static const int defaultOpenFrom = 8 * 60;
  static const int defaultOpenTo = 20 * 60;

  // Poslední rezervace nejpozději tolik minut před zavřením
  // (zavírá se ve 20:00 → poslední rezervace v 19:00).
  static const int lastReservationBeforeClosingMinutes = 60;

  // Jak dlouho hosté s rezervací sedí u stolu. Podle toho aplikace pozná,
  // že je stůl v tu dobu obsazený jinou rezervací (18:00 a 19:00 se
  // překrývají, 18:00 a 20:00 už ne).
  static const int reservationDurationMinutes = 120;

  // Obsluze se ukáže upozornění „brzy přijdou hosté“ tolik minut
  // před rezervací.
  static const int reservationWarningMinutes = 60;

  // Dnešní rezervace nejdřív za tolik minut od teď.
  static const int reservationMinAdvanceMinutes = 30;

  static const int maxReservationPeople = 12; // [pravidla]

  // Kolik nadcházejících rezervací smí mít jeden zákazník najednou
  // (ochrana proti spamu – hlídá jen aplikace, pravidla počítat neumí).
  static const int maxActiveReservations = 3;
  static const int maxReservationNoteLength = 200; // [pravidla]

  // ---------- Docházka ----------

  // Po kolika hodinách v práci upozorníme admina na možná zapomenutý odchod.
  static const int forgottenShiftHours = 12;
}
