import 'package:flutter/widgets.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

/// Unified Phosphor icon glyph (`IconData` for Regular/Fill/Bold/Light/Thin,
/// or `PhosphorDuotoneIconData` for Duotone).
typedef AppIcon = Object;

/// Unified Phosphor icon helper enforcing the project design rule:
/// inactive states use `Regular`, active states use `Duotone` or `Fill`.
///
/// Kept lean: add additional module icons in the Sprint that uses them.
abstract final class AppIcons {
  // Primary 9 module destinations.
  static const IconData homeRegular = PhosphorIconsRegular.squaresFour;
  static const PhosphorDuotoneIconData homeActive =
      PhosphorIconsDuotone.squaresFour;

  static const IconData monitoringRegular = PhosphorIconsRegular.gameController;
  static const PhosphorDuotoneIconData monitoringActive =
      PhosphorIconsDuotone.gameController;

  static const IconData loungeRegular = PhosphorIconsRegular.coffee;
  static const PhosphorDuotoneIconData loungeActive =
      PhosphorIconsDuotone.coffee;

  static const IconData customersRegular = PhosphorIconsRegular.addressBook;
  static const PhosphorDuotoneIconData customersActive =
      PhosphorIconsDuotone.addressBook;

  static const IconData expensesRegular = PhosphorIconsRegular.receipt;
  static const PhosphorDuotoneIconData expensesActive =
      PhosphorIconsDuotone.receipt;

  static const IconData archiveRegular = PhosphorIconsRegular.archive;
  static const PhosphorDuotoneIconData archiveActive =
      PhosphorIconsDuotone.archive;

  static const IconData menuRegular = PhosphorIconsRegular.scroll;
  static const PhosphorDuotoneIconData menuActive = PhosphorIconsDuotone.scroll;

  static const IconData gamepadRegular = PhosphorIconsRegular.joystick;
  static const PhosphorDuotoneIconData gamepadActive =
      PhosphorIconsDuotone.joystick;

  static const IconData settingsRegular = PhosphorIconsRegular.gearSix;
  static const PhosphorDuotoneIconData settingsActive =
      PhosphorIconsDuotone.gearSix;

  // Shell & chrome icons.
  static const PhosphorDuotoneIconData sun = PhosphorIconsDuotone.sun;
  static const PhosphorDuotoneIconData moon = PhosphorIconsDuotone.moon;
  static const IconData refresh = PhosphorIconsRegular.arrowClockwise;
  static const IconData textScale = PhosphorIconsRegular.textAa;
  static const IconData fullscreenEnter = PhosphorIconsRegular.arrowsOut;
  static const IconData fullscreenExit = PhosphorIconsRegular.arrowsIn;
  static const IconData search = PhosphorIconsRegular.magnifyingGlass;
  static const IconData command = PhosphorIconsRegular.command;
  static const IconData more = PhosphorIconsRegular.dotsThree;
  static const IconData close = PhosphorIconsRegular.x;
  static const PhosphorDuotoneIconData desktop = PhosphorIconsDuotone.desktop;
  static const PhosphorDuotoneIconData mobile =
      PhosphorIconsDuotone.deviceMobile;
  static const PhosphorDuotoneIconData shield =
      PhosphorIconsDuotone.shieldCheck;
  static const IconData clock = PhosphorIconsRegular.clock;

  /// Trailing directional chevron (`matchTextDirection: true` mirrors in RTL).
  static const IconData caretEnd = PhosphorIconsRegular.caretRight;

  // Status & connectivity icons.
  static const PhosphorDuotoneIconData wifiHigh = PhosphorIconsDuotone.wifiHigh;
  static const PhosphorDuotoneIconData wifiSlash =
      PhosphorIconsDuotone.wifiSlash;
  static const PhosphorDuotoneIconData cloudWarning =
      PhosphorIconsDuotone.cloudWarning;
  static const IconData success = PhosphorIconsFill.checkCircle;
  static const IconData warning = PhosphorIconsFill.warning;
  static const IconData info = PhosphorIconsFill.info;

  // Licensing & security icons.
  static const IconData copy = PhosphorIconsRegular.copy;
  static const PhosphorDuotoneIconData key = PhosphorIconsDuotone.key;
  static const PhosphorDuotoneIconData lock = PhosphorIconsDuotone.lockKey;
  static const IconData unlink = PhosphorIconsRegular.linkBreak;

  // Sync center icons.
  static const PhosphorDuotoneIconData syncCloud =
      PhosphorIconsDuotone.cloudArrowUp;
  static const IconData exportData = PhosphorIconsRegular.export;

  // Sprint 5 operational, POS, inventory, customer, print & auth icons.
  static const IconData add = PhosphorIconsRegular.plus;
  static const IconData remove = PhosphorIconsRegular.minus;
  static const IconData delete = PhosphorIconsRegular.trash;
  static const IconData edit = PhosphorIconsRegular.pencilSimple;
  static const IconData play = PhosphorIconsFill.play;
  static const IconData stop = PhosphorIconsFill.stop;
  static const IconData transfer = PhosphorIconsRegular.arrowsLeftRight;
  static const IconData print = PhosphorIconsRegular.printer;
  static const IconData check = PhosphorIconsRegular.check;
  static const IconData archiveBox = PhosphorIconsRegular.archiveBox;
  static const IconData user = PhosphorIconsRegular.user;
  static const PhosphorDuotoneIconData users = PhosphorIconsDuotone.users;
  static const IconData userPlus = PhosphorIconsRegular.userPlus;
  static const IconData signOut = PhosphorIconsRegular.signOut;
  static const IconData eye = PhosphorIconsRegular.eye;
  static const IconData eyeSlash = PhosphorIconsRegular.eyeSlash;
  static const IconData phone = PhosphorIconsRegular.phone;
  static const IconData whatsapp = PhosphorIconsRegular.whatsappLogo;
  static const PhosphorDuotoneIconData trophy = PhosphorIconsDuotone.trophy;
  static const IconData wallet = PhosphorIconsRegular.wallet;
  static const IconData money = PhosphorIconsRegular.money;
  static const IconData bank = PhosphorIconsRegular.bank;
  static const IconData creditCard = PhosphorIconsRegular.creditCard;
  static const IconData shoppingCart = PhosphorIconsRegular.shoppingCart;
  static const IconData listChecks = PhosphorIconsRegular.listChecks;
  static const IconData arrowCounterClockwise =
      PhosphorIconsRegular.arrowCounterClockwise;
  static const IconData scale = PhosphorIconsRegular.scales;
  static const IconData packageBox = PhosphorIconsRegular.package;
  static const IconData flask = PhosphorIconsRegular.flask;
  static const IconData history = PhosphorIconsRegular.clockCounterClockwise;
  static const IconData house = PhosphorIconsRegular.house;
  static const IconData tablePool = PhosphorIconsRegular.circle;
  static const IconData pingPong = PhosphorIconsRegular.pingPong;
  static const IconData lightning = PhosphorIconsRegular.lightning;
  static const IconData flame = PhosphorIconsRegular.flame;
  static const IconData drop = PhosphorIconsRegular.drop;
  static const IconData wrench = PhosphorIconsRegular.wrench;
  static const IconData nut = PhosphorIconsRegular.nut;
  static const IconData coins = PhosphorIconsRegular.coins;
  static const IconData dotsVertical = PhosphorIconsRegular.dotsThreeVertical;
  static const IconData share = PhosphorIconsRegular.shareNetwork;
  static const IconData keypad = PhosphorIconsRegular.numpad;
  static const IconData swapUser = PhosphorIconsRegular.userSwitch;
  static const IconData tag = PhosphorIconsRegular.tag;

  // Smart 15 menu category icons.
  static const IconData catWaffle = PhosphorIconsRegular.gridFour;
  static const IconData catPancake = PhosphorIconsRegular.stack;
  static const IconData catSandwich = PhosphorIconsRegular.hamburger;
  static const IconData catDrink = PhosphorIconsRegular.brandy;
  static const IconData catCan = PhosphorIconsRegular.beerBottle;
  static const IconData catNoodles = PhosphorIconsRegular.bowlFood;
  static const IconData catMilk = PhosphorIconsRegular.iceCream;
  static const IconData catIce = PhosphorIconsRegular.snowflake;
  static const IconData catJuice = PhosphorIconsRegular.orangeSlice;
  static const IconData catCoffee = PhosphorIconsRegular.coffee;
  static const IconData catTea = PhosphorIconsRegular.leaf;
  static const IconData catWater = PhosphorIconsRegular.dropHalf;
  static const IconData catShisha = PhosphorIconsRegular.cloud;
  static const IconData catGaming = PhosphorIconsRegular.gameController;

  // Sprint 6 Settings (9 tabs), Reports, BI Analytics & Archive (7 tabs) icons.
  static const IconData chartBar = PhosphorIconsRegular.chartBar;
  static const IconData chartLine = PhosphorIconsRegular.chartLineUp;
  static const IconData chartPie = PhosphorIconsRegular.chartPieSlice;
  static const IconData filePdf = PhosphorIconsRegular.filePdf;
  static const IconData fileXls = PhosphorIconsRegular.fileXls;
  static const IconData broom = PhosphorIconsRegular.broom;
  static const IconData database = PhosphorIconsRegular.database;
  static const IconData cloudArrowUp = PhosphorIconsRegular.cloudArrowUp;
  static const IconData cloudArrowDown = PhosphorIconsRegular.cloudArrowDown;
  static const IconData hardDrive = PhosphorIconsRegular.hardDrive;
  static const IconData sliders = PhosphorIconsRegular.slidersHorizontal;
  static const IconData palette = PhosphorIconsRegular.palette;
  static const IconData buildings = PhosphorIconsRegular.buildings;
  static const IconData funnel = PhosphorIconsRegular.funnel;
  static const IconData calendar = PhosphorIconsRegular.calendar;
  static const IconData warningCircle = PhosphorIconsFill.warningCircle;
  static const IconData imageIcon = PhosphorIconsRegular.image;
  static const IconData upload = PhosphorIconsRegular.uploadSimple;
  static const IconData download = PhosphorIconsRegular.downloadSimple;
  static const IconData notebook = PhosphorIconsRegular.notebook;
  static const IconData linkIcon = PhosphorIconsRegular.link;
  static const PhosphorDuotoneIconData shieldWarning =
      PhosphorIconsDuotone.shieldWarning;
  static const IconData arrowDown = PhosphorIconsRegular.arrowDown;
  static const IconData arrowUp = PhosphorIconsRegular.arrowUp;
  static const IconData devices = PhosphorIconsRegular.devices;
  static const IconData lockSimple = PhosphorIconsRegular.lockSimple;

  /// Builds a [PhosphorIcon] using consistent sizing and duotone contrast.
  ///
  /// Wraps non-directional glyphs (`play`, `check`, `checkCircle`, etc.) in
  /// `TextDirection.ltr` because `phosphoricons_flutter` erroneously marks
  /// them `matchTextDirection: true`, which mirrors them backwards in Arabic
  /// RTL. Only [caretEnd] is mirrored in RTL.
  static Widget build(
    AppIcon icon, {
    double size = 20,
    Color? color,
    Color? duotoneSecondaryColor,
    double duotoneSecondaryOpacity = 0.24,
    String? semanticLabel,
  }) {
    final Widget glyph = PhosphorIcon(
      icon,
      size: size,
      color: color,
      duotoneSecondaryColor: duotoneSecondaryColor ?? color,
      duotoneSecondaryOpacity: duotoneSecondaryOpacity,
      semanticLabel: semanticLabel,
    );
    if (identical(icon, caretEnd)) {
      return glyph;
    }
    return Directionality(textDirection: TextDirection.ltr, child: glyph);
  }
}
