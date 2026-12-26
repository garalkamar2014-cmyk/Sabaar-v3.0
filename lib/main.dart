import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'models.dart';
import 'account.dart';
import 'client_share.dart';
import 'notifier.dart';
import 'screens/splash_screen.dart';
import 'theme.dart';
import 'screen_watch.dart';
import 'bot_head.dart';
import 'mascot.dart';
import 'reminders.dart';
import 'device_extras.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarDividerColor: Colors.transparent,
    systemNavigationBarContrastEnforced: false,
    systemStatusBarContrastEnforced: false,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  await Notifier.init();
  final state = AppState();
  await state.load();
  Account.i.init().then((_) {
    ClientShare.i.attach(state);
    Account.i.autoBackup(state);
  });
  runApp(ChangeNotifierProvider.value(value: state, child: const SabaarApp()));
  Future.delayed(const Duration(seconds: 2), state.askNotifications);
}

class SabaarApp extends StatelessWidget {
  const SabaarApp({super.key});

  @override
  Widget build(BuildContext context) {
    final lang = context.select<AppState, String>((s) => s.lang);
    const neo = true;
    kNeo = true;
    final dark = context.select<AppState, bool>((s) => s.isDarkNow) && !neo;
    kDark = dark;
    kNeoLight = neo && !context.select<AppState, bool>((s) => s.isDarkNow);
    return MaterialApp(
        debugShowCheckedModeBanner: false,
        navigatorKey: navKey,
        navigatorObservers: [ScreenWatcher()],
        title: 'Sabaar',
        builder: (context, child) {
          Widget w = Directionality(
            textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (e) => BotBrain.i.touch(e.position),
              onPointerMove: (e) => BotBrain.i.touch(e.position),
              child: Stack(fit: StackFit.expand, children: [
                child ?? const SizedBox.shrink(),
                const Positioned.fill(child: FloatingMascot()),
                const Positioned.fill(child: ReminderOverlay()),
                const Positioned.fill(child: LockOverlay()),
              ]),
            ),
          );
          if (dark) w = ColorFiltered(colorFilter: kDarkFilter, child: w);
          final icons = (dark || (neo && !kNeoLight)) ? Brightness.light : Brightness.dark;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: icons,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarDividerColor: Colors.transparent,
              systemNavigationBarContrastEnforced: false,
              systemStatusBarContrastEnforced: false,
              systemNavigationBarIconBrightness: icons,
            ),
            child: w,
          );
        },
        theme: ThemeData(
          useMaterial3: true,
          // Arabic uses Baloo Bhaijaan 2
          fontFamily: lang == 'ar' ? 'BalooBhaijaan2' : 'Inter',
          fontFamilyFallback: const ['BalooBhaijaan2'],
          scaffoldBackgroundColor: C.bg,
          snackBarTheme: SnackBarThemeData(backgroundColor: C.popup, contentTextStyle: TextStyle(color: C.popupInk, fontSize: 13, fontWeight: FontWeight.w600), behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22))),
          colorScheme: ColorScheme.fromSeed(seedColor: C.navy),
        ),
        home: const SplashScreen(),
      );
  }
}
