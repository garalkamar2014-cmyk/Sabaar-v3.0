import 'package:flutter/cupertino.dart';
import 'bot_head.dart';
import 'theme.dart';
import 'screens/project_screen.dart';
import 'screens/settings_page.dart';
import 'screens/profile_page.dart';
import 'screens/reports_page.dart';
import 'screens/spaces_screen.dart';
import 'screens/search_page.dart';

/// Tells the mascot which screen just opened so it can comment on it.
class ScreenWatcher extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null || route is! CupertinoPageRoute) return;
    String name = 'page';
    try {
      final ctx = navKey.currentContext;
      if (ctx != null) {
        final w = route.builder(ctx);
        if (w is ProjectScreen) {
          name = 'project';
        } else if (w is SettingsPage) {
          name = 'settings';
        } else if (w is ProfilePage) {
          name = 'profile';
        } else if (w is ReportsPage) {
          name = 'reports';
        } else if (w is SpacesScreen) {
          name = 'spaces';
        } else if (w is SearchPage) {
          name = 'search';
        } else {
          final t = w.runtimeType.toString().toLowerCase();
          if (t.contains('backup')) {
            name = 'backup';
          } else if (t.contains('trash')) {
            name = 'trash';
          } else if (t.contains('client')) {
            name = 'clients';
          }
        }
      }
    } catch (_) {}
    BotBrain.i.screenEvent(name);
  }
}
