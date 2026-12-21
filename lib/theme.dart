import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

class Palette {
  final String name;
  final Color navy, teal, tealSoft, tealDeep, lime, limeSoft, limeBright, limeText, cream;
  final Color hdr1, hdr2, hdr3, blobA, blobB, tabSel, tabUnsel;
  const Palette({
    required this.name,
    required this.navy,
    required this.teal,
    required this.tealSoft,
    required this.tealDeep,
    required this.lime,
    required this.limeSoft,
    required this.limeBright,
    required this.limeText,
    required this.cream,
    required this.hdr1,
    required this.hdr2,
    required this.hdr3,
    required this.blobA,
    required this.blobB,
    required this.tabSel,
    required this.tabUnsel,
  });

  factory Palette.derive(String name, Color navy, Color teal, Color lime) => Palette(
        name: name,
        navy: navy,
        teal: teal,
        tealSoft: _mix(teal, Colors.white, 0.30),
        tealDeep: _mix(teal, navy, 0.22),
        lime: lime,
        limeSoft: _mix(lime, Colors.white, 0.65),
        limeBright: _mix(lime, Colors.white, 0.50),
        limeText: _mix(lime, Colors.white, 0.20),
        cream: _mix(lime, Colors.white, 0.90),
        hdr1: _mix(teal, Colors.white, 0.78),
        hdr2: _mix(teal, Colors.white, 0.84),
        hdr3: _mix(lime, Colors.white, 0.92),
        blobA: _mix(teal, Colors.white, 0.55),
        blobB: _mix(lime, Colors.white, 0.62),
        tabSel: _mix(teal, const Color(0xFFD4D8DA), 0.30),
        tabUnsel: _mix(teal, const Color(0xFFE0E4E4), 0.22),
      );
}

/// Index 0 is the original Sabaar look, exactly as in the Figma design.
final List<Palette> kPalettes = [
  const Palette(
    name: 'MINT',
    navy: Color(0xFF1D2A4A),
    teal: Color(0xFF4AD3B0),
    tealSoft: Color(0xFF8DDCC6),
    tealDeep: Color(0xFF62AF9D),
    lime: Color(0xFFA6C93B),
    limeSoft: Color(0xFFDDF29A),
    limeBright: Color(0xFFE1FF78),
    limeText: Color(0xFFC4E54A),
    cream: Color(0xFFF3F1E4),
    hdr1: Color(0xFFCCE6DD),
    hdr2: Color(0xFFD7EBE4),
    hdr3: Color(0xFFEBEDEA),
    blobA: Color(0xFFAEE0CF),
    blobB: Color(0xFFDCE6B4),
    tabSel: Color(0xFFC3D6D5),
    tabUnsel: Color(0xFFD3E1DE),
  ),
  Palette.derive('OCEAN', const Color(0xFF12294D), const Color(0xFF4AA8E8), const Color(0xFF7FD3E6)),
  Palette.derive('SUNSET', const Color(0xFF3A2030), const Color(0xFFF28C6B), const Color(0xFFF2C14E)),
  Palette.derive('LAVENDER', const Color(0xFF2A2450), const Color(0xFF9B8CF0), const Color(0xFFD7A8F0)),
  Palette.derive('FOREST', const Color(0xFF1B3326), const Color(0xFF5CBF8A), const Color(0xFFC2D957)),
  Palette.derive('GRAPHITE', const Color(0xFF222831), const Color(0xFF7AA2B8), const Color(0xFFBFC7CF)),
];

/// The 'NEO' look: near-black surfaces, one electric lime, one electric blue.
const Palette kNeoPalette = Palette(
  name: 'NEO',
  navy: Color(0xFF0D0D0F),
  teal: Color(0xFF3D63FF),
  tealSoft: Color(0xFF6F8BFF),
  tealDeep: Color(0xFF2B47D1),
  lime: Color(0xFFB9E21B),
  limeSoft: Color(0xFF394416),
  limeBright: Color(0xFFD8FF2A),
  limeText: Color(0xFFD8FF2A),
  cream: Color(0xFF2E2E33),
  hdr1: Color(0xFF1A1A1D),
  hdr2: Color(0xFF17171A),
  hdr3: Color(0xFF131316),
  blobA: Color(0xFF3D63FF),
  blobB: Color(0xFFD8FF2A),
  tabSel: Color(0xFF2C2C31),
  tabUnsel: Color(0xFF232327),
);

/// The NEO look in daylight: warm white surfaces, the same lime and blue, dark ink.
const Palette kNeoLightPalette = Palette(
  name: 'NEO LIGHT',
  navy: Color(0xFF15161A),
  teal: Color(0xFF3D63FF),
  tealSoft: Color(0xFFC9D3FF),
  tealDeep: Color(0xFF2B47D1),
  lime: Color(0xFF8FB30E),
  limeSoft: Color(0xFFE9F5A6),
  limeBright: Color(0xFFD8FF2A),
  limeText: Color(0xFF5B6812),
  cream: Color(0xFFFFFFFF),
  hdr1: Color(0xFFF1F1ED),
  hdr2: Color(0xFFF4F4F0),
  hdr3: Color(0xFFF7F7F4),
  blobA: Color(0xFF9DB1FF),
  blobB: Color(0xFFD8FF2A),
  tabSel: Color(0xFFDEDED8),
  tabUnsel: Color(0xFFEAEAE5),
);

/// true while the NEO look is on (no wallpaper, no dark-mode filter)
bool kNeo = false;

/// true while the NEO look is showing its light palette
bool kNeoLight = false;

class C {
  static Palette _p = kPalettes[0];
  static Palette get p => kNeo ? (kNeoLight ? kNeoLightPalette : kNeoPalette) : _p;
  static bool get _nl => kNeo && kNeoLight;
  static void apply(Palette x) => _p = x;

  // themed colours (change per space)
  static Color get navy => p.navy;
  static Color get teal => p.teal;
  static Color get tealSoft => p.tealSoft;
  static Color get tealDeep => p.tealDeep;
  static Color get lime => p.lime;
  static Color get limeSoft => p.limeSoft;
  static Color get limeBright => p.limeBright;
  static Color get limeText => p.limeText;
  static Color get cream => p.cream;
  static Color get hdr1 => p.hdr1;
  static Color get hdr2 => p.hdr2;
  static Color get hdr3 => p.hdr3;
  static Color get blobA => p.blobA;
  static Color get blobB => p.blobB;
  static Color get tabSel => p.tabSel;
  static Color get tabUnsel => p.tabUnsel;

  // fixed colours
  static Color get ink => kNeo ? (_nl ? const Color(0xFF15161A) : const Color(0xFFF2F2F0)) : const Color(0xFF2F3630);
  static Color get bg => kNeo ? (_nl ? const Color(0xFFF0F0EC) : const Color(0xFF0E0E10)) : const Color(0xFFEDEDED);
  static Color get muted => kNeo ? (_nl ? const Color(0xFF6C6C74) : const Color(0xFF8D8D95)) : const Color(0xFF7C8590);
  static Color get navInactive => kNeo ? (_nl ? const Color(0xFF85858D) : const Color(0xFF6E6E76)) : const Color(0xFF9AA3B0);
  static Color get popup => kNeo ? (_nl ? const Color(0xFFFFFFFF) : const Color(0xFF1E1E21)) : const Color(0xFFFFFFFF);
  static Color get popupCell => kNeo ? (_nl ? const Color(0xFFEFEFEA) : const Color(0xFF2C2C30)) : const Color(0xFFF0F1F2);
  static Color get popupInk => kNeo ? (_nl ? const Color(0xFF15161A) : const Color(0xFFF2F2F0)) : const Color(0xFF2F3630);
  /// text and icons that sit directly on a page or card (light in NEO, navy in classic)
  static Color get fg => kNeo ? (_nl ? const Color(0xFF15161A) : const Color(0xFFF2F2F0)) : p.navy;
  /// soft fill for note boxes, fields and inner cards
  static Color get soft => kNeo ? (_nl ? const Color(0xFFE8E8E3) : const Color(0xFF2A2A2E)) : const Color(0xD9D9D9D9);
  /// tinted fill for destructive buttons
  static Color get dangerFill => kNeo ? (_nl ? const Color(0xFFFFE2DD) : const Color(0xFF3B2022)) : const Color(0xFFFDECEA);
  /// coral text and icons on [dangerFill] or on the page
  static Color get coral => _nl ? const Color(0xFFD14A38) : const Color(0xFFFF8A7A);
  /// lime used as text or an icon directly on a surface (olive on the light NEO look)
  static Color get limeInk => _nl ? const Color(0xFF5B6812) : limeBright;
  /// big rounded cards of the NEO look (project sections, document sections)
  static Color get card => _nl ? const Color(0xFFFFFFFF) : const Color(0xFF151517);
  static Color get card2 => _nl ? const Color(0xFFFFFFFF) : const Color(0xFF1B1B1E);
  /// lime-tinted card
  static Color get olive => _nl ? const Color(0xFFEAF4B6) : const Color(0xFF2A3213);
  /// small chips, switch tracks and progress tracks
  static Color get chipDark => _nl ? const Color(0xFFDADAD4) : const Color(0xFF3A3A40);
  static Color get track => _nl ? const Color(0xFFDDDDD7) : const Color(0xFF2E2E33);
  /// faint lime for bars that are not highlighted
  static Color get barDim => _nl ? const Color(0xFFD5E58A) : const Color(0x38D8FF2A);
  /// selected chip fill and the text on it
  static Color get selFill => kNeo ? const Color(0xFFD8FF2A) : p.navy;
  static Color get onSel => kNeo ? const Color(0xFF15161A) : Colors.white;
  static const red = Color(0xFFE5534B);
  static const amber = Color(0xFFF2C14E);
  static const dark = Color(0xFF2B2B2B);

  /// shadow colour: black normally; white in dark mode (the dark filter flips it back to black)
  static Color sh(int alpha) => Color.fromARGB(alpha, kDark ? 255 : 0, kDark ? 255 : 0, kDark ? 255 : 0);
}

/// true while the app is shown in dark mode
bool kDark = false;
final GlobalKey<NavigatorState> navKey = GlobalKey<NavigatorState>();

/// 0 = the plain Sabaar background, 1..10 = a wallpaper from assets/wallpapers.
final ValueNotifier<int> kWallpaper = ValueNotifier<int>(0);
String wallpaperAsset(int n) => 'assets/wallpapers/wp${n.toString().padLeft(2, '0')}.jpg';

// Dark mode flips every colour's lightness but keeps its hue (invert + 180 degree hue turn),
// so all colour themes stay recognisable. A small lift keeps blacks soft.
const _hueRows = [
  [-0.574, 1.430, 0.144],
  [0.426, 0.430, 0.144],
  [0.426, 1.430, -0.856],
];
List<double> _darkMatrix(double k, double off) => [
      for (int r = 0; r < 3; r++) ...[-_hueRows[r][0] * k, -_hueRows[r][1] * k, -_hueRows[r][2] * k, 0, off * 255],
      0, 0, 0, 1, 0,
    ];
final ColorFilter kDarkFilter = ColorFilter.matrix(_darkMatrix(0.88, 0.93));
final ColorFilter kUndarkFilter = ColorFilter.matrix(_darkMatrix(1 / 0.88, 1 + 0.05 / 0.88));

/// keeps photos looking normal inside the dark filter
Widget undark(Widget w) => kDark ? ColorFiltered(colorFilter: kUndarkFilter, child: w) : w;

TextStyle inter(
  double size, {
  FontWeight w = FontWeight.w400,
  Color? color,
  double? ls,
  double? h,
  TextDecoration? deco,
}) =>
    TextStyle(
      // Arabic uses Baloo Bhaijaan 2 (it also covers Latin letters and digits)
      fontFamily: kLang == 'ar' ? 'BalooBhaijaan2' : 'Inter',
      // Arabic letters inside English text use the same Arabic font
      fontFamilyFallback: const ['BalooBhaijaan2'],
      // Arabic letters inside the English UI use the same font as the Arabic UI
      fontFamilyFallback: kLang == 'ar' ? null : const ['BalooBhaijaan2'],
      // Arabic words inside English text use the same Arabic font
      fontFamilyFallback: const ['BalooBhaijaan2'],
      fontSize: size,
      fontWeight: w,
      color: color ?? C.fg,
      // letter spacing would break the joined Arabic letters
      letterSpacing: kLang == 'ar' ? null : ls,
      height: kLang == 'ar' ? (h ?? 1.25) : h,
      leadingDistribution: kLang == 'ar' ? TextLeadingDistribution.even : null,
      decoration: deco,
    );

const List<String> kCurrencies = ['EGP', 'USD', 'EUR', 'GBP', 'SAR', 'AED', 'KWD', 'QAR', 'CAD', 'AUD'];

/// 'en' or 'ar'. Set by AppState.
String kLang = 'en';

const _enShort = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
const _enFull = [
  'JANUARY', 'FEBRUARY', 'MARCH', 'APRIL', 'MAY', 'JUNE',
  'JULY', 'AUGUST', 'SEPTEMBER', 'OCTOBER', 'NOVEMBER', 'DECEMBER'
];
const _arMonths = [
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'
];
List<String> get monthShort => kLang == 'ar' ? _arMonths : _enShort;
List<String> get monthFull => kLang == 'ar' ? _arMonths : _enFull;

String dPill(DateTime d) => kLang == 'ar'
    ? '${d.day} ${_arMonths[d.month - 1]} ${d.year}'
    : '${_enShort[d.month - 1]} ${d.day.toString().padLeft(2, '0')}, ${d.year}';

String money(double v) {
  final s = v.round().toString();
  final b = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

// app-wide settings mirrored here so widgets can read them without a context
String kCurrency = 'EGP';
bool kHaptics = true;

void tick() {
  if (kHaptics) HapticFeedback.lightImpact();
}

void thud() {
  if (kHaptics) HapticFeedback.mediumImpact();
}

/// Invoice cards: tinted with the space theme so they stand apart from the grey project cards.
BoxDecoration invoiceDeco([double radius = 25]) => kNeo
    ? BoxDecoration(color: C.olive, borderRadius: BorderRadius.circular(radius + 7))
    : BoxDecoration(
        color: Color.alphaBlend(C.lime.withOpacity(0.30), const Color(0xFFFFFFFF)),
        borderRadius: BorderRadius.circular(radius),
      );

BoxDecoration cardDeco([double radius = 25]) => kNeo
    ? BoxDecoration(color: kNeoLight ? Colors.white : const Color(0xFF222225), borderRadius: BorderRadius.circular(radius + 7))
    : BoxDecoration(
        color: const Color(0xD6D6D9DB),
        borderRadius: BorderRadius.circular(radius),
      );

/// Text colour that reads on [bg]: dark on light fills, white on dark fills.
Color onFill(Color bg, [Color? dflt]) => bg.computeLuminance() > 0.42 ? const Color(0xFF15161A) : Colors.white;

/// 'h:mm AM/PM' (or ص/م in Arabic) from minutes since midnight.
String fmtTime(int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  final suffix = h < 12 ? (kLang == 'ar' ? 'ص' : 'AM') : (kLang == 'ar' ? 'م' : 'PM');
  return '$h12:${m.toString().padLeft(2, '0')} $suffix';
}
