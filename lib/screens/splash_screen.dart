import 'package:flutter/material.dart' hide Text;
import '../theme.dart';
import '../widgets.dart';
import 'shell.dart';
import '../l10n.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..forward();

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 500),
        pageBuilder: (_, __, ___) => const Shell(),
        transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
      ));
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AppBackground(
        child: Center(
          child: FadeTransition(
            opacity: CurvedAnimation(parent: _c, curve: Curves.easeOut),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.82, end: 1).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutBack)),
              child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Cactus(
                  size: 123,
                  dot: C.bg,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1F2E4D), Color(0xFF2F3F4B)],
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 62,
                  child: Stack(
                    alignment: Alignment.topCenter,
                    clipBehavior: Clip.none,
                    children: [
                      Text('SABAAR', style: inter(29, w: FontWeight.w900, color: const Color(0xFF3B3E33), ls: -0.5)),
                      Positioned(
                        top: 20,
                        child: Text(
                          'صبار',
                          textDirection: TextDirection.rtl,
                          style: const TextStyle(fontFamily: 'ArefRuqaa', fontSize: 34, color: Color(0xFF5BD3AE), height: 1.1),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ),
          ),
        ),
      ),
    );
  }
}
