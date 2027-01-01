import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../models.dart';
import '../theme.dart';
import '../native_alarm.dart';
import '../widgets.dart';
import 'sub_page.dart';
import '../l10n.dart';
import '../account.dart';
import '../config.dart';
import '../notifier.dart';
import '../device_extras.dart';
import '../nudges.dart';
import 'package:url_launcher/url_launcher.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<void> _pickCurrency(BuildContext context, AppState s) async {
    final r = await showPopup<String>(
      context,
      (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('CURRENCY', style: inter(24, w: FontWeight.w300)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c in kCurrencies)
              GestureDetector(
                onTap: () => Navigator.pop(ctx, c),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(color: c == s.currency ? C.teal : C.popupCell, borderRadius: BorderRadius.circular(14)),
                  child: Text(c, style: inter(12, w: FontWeight.w700, color: C.popupInk)),
                ),
              ),
          ]),
        ],
      ),
    );
    if (r != null) s.setCurrency(r);
  }

  Future<void> _pickTerms(BuildContext context, AppState s) async {
    const opts = [0, 7, 14, 30, 45, 60];
    final r = await showPopup<int>(
      context,
      (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('PAYMENT TERMS', style: inter(24, w: FontWeight.w300)),
          const SizedBox(height: 6),
          Text('Default due date of new invoices', style: inter(11, w: FontWeight.w300, color: C.popupInk)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final d in opts)
              GestureDetector(
                onTap: () => Navigator.pop(ctx, d),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  decoration: BoxDecoration(color: d == s.dueDays ? C.teal : C.popupCell, borderRadius: BorderRadius.circular(14)),
                  child: Text(d == 0 ? 'ON RECEIPT' : '$d DAYS', style: inter(12, w: FontWeight.w700, color: C.popupInk)),
                ),
              ),
          ]),
        ],
      ),
    );
    if (r != null) s.setDueDays(r);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return SubPage(
      title: 'SETTINGS',
      sub: s.space.name.toUpperCase(),
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(32, 0, 32, 10),
          child: Text('Currency, payment terms and alerts belong to this space only. Switch spaces to set them for another one.', style: inter(9.5, color: C.muted)),
        ),
        if (AppConfig.googleReady) ...[
          sectionLabel('ACCOUNT'),
          SettingRow(
            title: Account.i.signedIn ? Account.i.email : 'Google account',
            sub: Account.i.signedIn ? 'Signed in. Backups go to your Google Drive' : 'Sign in to use the assistant and back up to Google Drive',
            trailing: Pill(Account.i.signedIn ? 'SIGN OUT' : 'SIGN IN', bg: Account.i.signedIn ? C.tealSoft : C.limeBright, fg: C.ink),
            onTap: () async {
              if (Account.i.signedIn) {
                final ok = await confirmPopup(context, 'Sign out?', 'SIGN OUT', warn: 'Your data stays on this phone. The assistant and Drive backup stop until you sign in again.');
                if (ok) await Account.i.signOut();
              } else {
                final e = await Account.i.signIn();
                if (e != null && context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e)));
              }
              s.touch();
            },
          ),
        ],
        sectionLabel('THIS SPACE'),
        SettingRow(
          title: 'Currency',
          sub: 'Used on all projects and invoices',
          trailing: Pill(s.currency, bg: C.lime, fg: C.ink),
          onTap: () => _pickCurrency(context, s),
        ),
        SettingRow(
          title: 'Payment terms',
          sub: 'Default due date of new invoices',
          trailing: Pill(s.dueDays == 0 ? 'ON RECEIPT' : '${s.dueDays} DAYS', bg: C.tealSoft, fg: C.ink),
          onTap: () => _pickTerms(context, s),
        ),
        SettingRow(
          title: 'Overdue alerts',
          sub: 'Show a reminder on Today when something is overdue',
          trailing: MiniSwitch(value: s.alerts, onChanged: s.setAlerts),
        ),
        sectionLabel('ALL SPACES'),
        SettingRow(
          title: 'Language',
          sub: 'English / العربية',
          trailing: Pill(s.lang == 'ar' ? 'العربية' : 'English', bg: C.tealSoft, fg: C.ink),
          onTap: () {
            s.setLang(s.lang == 'ar' ? 'en' : 'ar');
            rebuildAll();
          },
        ),
        SettingRow(
          title: 'Reminders over other apps',
          sub: 'Allow "Appear on top" so reminders open the screen',
          trailing: Icon(Icons.open_in_new_rounded, size: 18, color: C.ink),
          onTap: () => NativeAlarm.openOverlaySettings(),
        ),
        SettingRow(
          title: 'Light or dark',
          sub: s.modeNow == 'auto' ? 'Dark mode follows day and night' : 'Choose the look of the app',
          trailing: Pill(s.modeNow == 'dark' ? 'DARK' : (s.modeNow == 'auto' ? 'AUTO' : 'LIGHT'), bg: C.tealSoft, fg: C.ink),
          onTap: () => _pickAppearance(context, s),
        ),
        SettingRow(
          title: 'Background',
          sub: 'A soft glow behind the app',
          trailing: Pill(s.wallpaper == 0 ? 'DEFAULT' : 'GLOW ${s.wallpaper}', bg: C.tealSoft, fg: C.ink),
          onTap: () => _pickBackground(context, s),
        ),
        if (s.modeNow == 'auto') ...[
          SettingRow(
            title: 'Dark mode starts',
            sub: 'Evening',
            trailing: Pill(fmtTime(s.darkFromMin), bg: C.tealSoft, fg: C.ink),
            onTap: () async {
              final r = await pickTime(context, s.darkFromMin, title: 'DARK MODE STARTS');
              if (r != null && r >= 0) s.setAppearance(from: r);
            },
          ),
          SettingRow(
            title: 'Light mode starts',
            sub: 'Morning',
            trailing: Pill(fmtTime(s.darkToMin), bg: C.tealSoft, fg: C.ink),
            onTap: () async {
              final r = await pickTime(context, s.darkToMin, title: 'LIGHT MODE STARTS');
              if (r != null && r >= 0) s.setAppearance(to: r);
            },
          ),
        ],
        SettingRow(
          title: 'Exchange rates',
          sub: 'Rates By Exchange Rate API · updated daily',
          trailing: Icon(Icons.open_in_new_rounded, size: 17, color: C.fg),
          onTap: () {
            s.refreshRates(force: true);
            launchUrl(Uri.parse('https://www.exchangerate-api.com'), mode: LaunchMode.externalApplication);
          },
        ),
        SettingRow(
          title: 'Haptic feedback',
          sub: 'Soft vibration on taps',
          trailing: MiniSwitch(value: s.haptics, onChanged: s.setHaptics),
        ),
        sectionLabel('PERSONAL ASSISTANT'),
        SettingRow(
          title: AppConfig.hosted ? 'Your own Groq key (optional)' : 'Groq key',
          sub: s.groqKey.isEmpty ? (AppConfig.hosted ? 'Not needed when you are signed in with Google' : 'Free key from console.groq.com · needed for the assistant') : 'Saved on this phone only',
          trailing: Pill(s.groqKey.isEmpty ? 'NOT SET' : 'SET', bg: s.groqKey.isEmpty ? C.tealSoft : C.limeBright, fg: C.ink),
          onTap: () async {
            final k = await promptText(context, title: 'GROQ KEY', initial: s.groqKey, hint: 'gsk_...');
            if (k != null) await s.setGroqKey(k);
          },
        ),
        SettingRow(
          title: 'Voice dialect',
          sub: 'Tap to change. Auto follows the app language',
          trailing: Pill(
            const {'auto': 'AUTO', 'ar-EG': 'EGYPTIAN', 'ar-SA': 'SAUDI', 'ar-AE': 'EMIRATI', 'en-US': 'ENGLISH'}[s.voiceLocale] ?? 'AUTO',
            bg: C.tealSoft,
            fg: C.ink,
          ),
          onTap: () {
            const keys = ['auto', 'ar-EG', 'ar-SA', 'ar-AE', 'en-US'];
            s.setVoiceLocale(keys[(keys.indexOf(s.voiceLocale) + 1) % keys.length]);
          },
        ),
        SettingRow(
          title: 'Send automatically after speaking',
          sub: 'Stops listening when you pause and runs your request (Groq Whisper)',
          trailing: MiniSwitch(value: s.voiceAuto, onChanged: s.setVoiceAuto),
        ),
        sectionLabel('NOTIFICATIONS'),
        SettingRow(
          title: 'Daily summary',
          sub: "One notification each morning: today's tasks, late tasks and overdue invoices",
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Pill(fmtTime(s.notifMorningMin), bg: C.tealSoft, fg: C.ink),
            const SizedBox(width: 8),
            MiniSwitch(value: s.notifMorning, onChanged: (v) => s.setNotif(morning: v)),
          ]),
          onTap: () async {
            final r = await pickTime(context, s.notifMorningMin, title: 'DAILY SUMMARY');
            if (r != null && r >= 0) s.setNotif(morningMin: r, morning: true);
          },
        ),
        SettingRow(
          title: 'Task reminders',
          sub: 'Notify at the time set on a task',
          trailing: MiniSwitch(value: s.notifTasks, onChanged: (v) => s.setNotif(tasks: v)),
        ),
        sectionLabel('PHONE & SECURITY'),
        SettingRow(
          title: 'Sync with phone calendar',
          sub: 'Task dates, deadlines and invoice due dates show in your calendar app',
          trailing: MiniSwitch(
            value: s.calSync,
            onChanged: (v) async {
              if (v) {
                final ok = await DeviceSync.askCalendar();
                if (!ok) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Allow the calendar permission for Sabaar first')));
                  return;
                }
                s.setCalSync(true);
                final n = await DeviceSync.syncCalendar(s);
                if (context.mounted && n < 0) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No calendar found on this phone. Open your calendar app once.')));
              } else {
                s.setCalSync(false);
                await DeviceSync.clearCalendar();
              }
            },
          ),
        ),
        SettingRow(
          title: 'App lock',
          sub: 'Ask for your phone PIN, pattern or fingerprint when opening Sabaar',
          trailing: MiniSwitch(
            value: s.appLock,
            onChanged: (v) async {
              if (v) {
                final r = await AppLock.authenticate();
                if (r == 'none') {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Set a screen lock on your phone first')));
                  return;
                }
                if (r != 'ok') return;
              }
              s.setAppLock(v);
            },
          ),
        ),
        if (s.appLock)
          SettingRow(
            title: 'Lock again after',
            sub: 'Time away from the app before it asks again',
            trailing: Pill(s.lockAfterSec == 0 ? 'ALWAYS' : (s.lockAfterSec < 60 ? '${s.lockAfterSec} SEC' : '${s.lockAfterSec ~/ 60} MIN'), bg: C.tealSoft, fg: C.ink),
            onTap: () {
              const opts = [0, 30, 60, 300];
              s.setLockAfter(opts[(opts.indexOf(s.lockAfterSec) + 1) % opts.length]);
            },
          ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(32, 4, 32, 0),
          child: Text('Home screen widget: long-press your home screen, tap Widgets and pick Sabaar.', style: inter(9.5, color: C.muted)),
        ),
        sectionLabel('DATA'),
        SettingRow(
          title: 'Empty this space',
          sub: 'Delete every project and invoice in "${s.space.name}"',
          danger: true,
          onTap: () async {
            final ok = await confirmPopup(context, 'Empty this space?', 'EMPTY', warn: 'All projects, tasks and invoices in "${s.space.name}" will be deleted for good.');
            if (ok) {
              s.wipeSpace();
              if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Space emptied')));
            }
          },
        ),
        SettingRow(
          title: 'Delete everything',
          sub: 'Spaces, projects, clients, invoices, backups and profile',
          danger: true,
          onTap: () async {
            final a = await confirmPopup(context, 'Delete everything?', 'CONTINUE', warn: 'This removes all your data from this phone.');
            if (!a || !context.mounted) return;
            final b = await confirmPopup(context, 'Are you sure?', 'DELETE ALL', warn: 'This cannot be undone.');
            if (!b || !context.mounted) return;
            s.wipeAll();
            Navigator.of(context).popUntil((r) => r.isFirst);
          },
        ),
        sectionLabel('ABOUT'),
        SettingRow(title: 'Sabaar', sub: 'Version 1.3.0', trailing: Icon(Icons.eco_rounded, size: 20, color: C.teal)),
      ],
    );
  }
}


Future<void> _pickBackground(BuildContext context, AppState s) => showPopup<void>(
      context,
      (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('BACKGROUND', style: inter(24, w: FontWeight.w300)),
          const SizedBox(height: 14),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (int n = 0; n <= kBgCount; n++)
              GestureDetector(
                onTap: () {
                  s.setWallpaper(n);
                  Navigator.pop(ctx);
                },
                child: Container(
                  width: 72,
                  height: 128,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: C.bg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: s.wallpaper == n ? C.limeBright : C.popupInk.withOpacity(0.12), width: s.wallpaper == n ? 3 : 1),
                  ),
                  child: n == 0
                      ? Center(child: Text('DEFAULT', style: inter(9, w: FontWeight.w800, color: C.popupInk)))
                      : Image.asset(wallpaperAsset(n), fit: BoxFit.cover, cacheWidth: 200),
                ),
              ),
          ]),
        ],
      ),
    );

Future<void> _pickAppearance(BuildContext context, AppState s) => showPopup<void>(
      context,
      (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('APPEARANCE', style: inter(24, w: FontWeight.w300)),
          const SizedBox(height: 14),
          for (final e in const [('light', 'LIGHT', 'Always light'), ('dark', 'DARK', 'Always dark'), ('auto', 'AUTO', 'Dark at night, light by day')])
            GestureDetector(
              onTap: () {
                s.setAppearance(mode: e.$1);
                Navigator.pop(ctx);
              },
              child: Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                decoration: BoxDecoration(color: s.modeNow == e.$1 ? C.teal : C.popupCell, borderRadius: BorderRadius.circular(18)),
                child: Row(children: [
                  Text(e.$2, style: inter(12, w: FontWeight.w800, color: C.popupInk)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(e.$3, style: inter(11, color: C.popupInk))),
                ]),
              ),
            ),
        ],
      ),
    );
