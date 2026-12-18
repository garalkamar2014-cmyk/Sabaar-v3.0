import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../dialogs.dart';
import '../models.dart';
import '../theme.dart';
import '../native_alarm.dart';
import '../widgets.dart';
import 'sub_page.dart';
import '../l10n.dart';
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
        sectionLabel('APPEARANCE'),
        SettingRow(
          title: 'Look',
          sub: 'Try the NEO look: dark cards, lime and blue, big numbers',
          trailing: Pill(s.look == 'neo' ? 'NEO' : 'CLASSIC', bg: s.look == 'neo' ? C.limeBright : C.tealSoft, fg: C.ink),
          onTap: () => s.setLook(s.look == 'neo' ? 'classic' : 'neo'),
        ),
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
          title: 'Colors',
          sub: 'Color theme of the whole app',
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            for (final col in [C.navy, C.teal, C.lime])
              Container(width: 14, height: 14, margin: const EdgeInsetsDirectional.only(start: 4), decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(5))),
          ]),
          onTap: () => showThemePicker(context),
        ),
        SettingRow(
          title: 'Wallpaper',
          sub: 'Pick a landscape for the app background',
          trailing: Pill(s.wallpaper == 0 ? 'NONE' : '${s.wallpaper} / 10', bg: C.tealSoft, fg: C.ink),
          onTap: () => _pickWallpaper(context, s),
        ),
        SettingRow(
          title: 'Appearance',
          sub: s.themeMode == 'auto' ? 'Dark mode follows day and night' : 'Light or dark look',
          trailing: Pill(s.themeMode == 'dark' ? 'DARK' : (s.themeMode == 'auto' ? 'AUTO' : 'LIGHT'), bg: C.tealSoft, fg: C.ink),
          onTap: () => _pickAppearance(context, s),
        ),
        if (s.themeMode == 'auto') ...[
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
          trailing: Icon(Icons.open_in_new_rounded, size: 17, color: C.navy),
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
          title: 'Groq key',
          sub: s.groqKey.isEmpty ? 'Free key from console.groq.com · needed for the assistant' : 'Saved on this phone only',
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
          title: 'Morning summary',
          sub: 'Tasks due today',
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Pill(fmtTime(s.notifMorningMin), bg: C.tealSoft, fg: C.ink),
            const SizedBox(width: 8),
            MiniSwitch(value: s.notifMorning, onChanged: (v) => s.setNotif(morning: v)),
          ]),
          onTap: () async {
            final r = await pickTime(context, s.notifMorningMin, title: 'MORNING SUMMARY');
            if (r != null && r >= 0) s.setNotif(morningMin: r, morning: true);
          },
        ),
        SettingRow(
          title: 'Evening summary',
          sub: 'What you got done today',
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Pill(fmtTime(s.notifEveningMin), bg: C.tealSoft, fg: C.ink),
            const SizedBox(width: 8),
            MiniSwitch(value: s.notifEvening, onChanged: (v) => s.setNotif(evening: v)),
          ]),
          onTap: () async {
            final r = await pickTime(context, s.notifEveningMin, title: 'EVENING SUMMARY');
            if (r != null && r >= 0) s.setNotif(eveningMin: r, evening: true);
          },
        ),
        SettingRow(
          title: 'Task reminders',
          sub: 'Notify at the time set on a task',
          trailing: MiniSwitch(value: s.notifTasks, onChanged: (v) => s.setNotif(tasks: v)),
        ),
        SettingRow(
          title: 'Late tasks',
          sub: 'Every morning while a task is past its due date',
          trailing: MiniSwitch(value: s.notifLate, onChanged: (v) => s.setNotif(late: v)),
        ),
        SettingRow(
          title: 'Overdue invoices',
          sub: 'Every morning while an invoice is past its due date',
          trailing: MiniSwitch(value: s.notifInvoices, onChanged: (v) => s.setNotif(invoices: v)),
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
        SettingRow(
          title: 'Hear today\'s briefing',
          sub: 'Tasks, late invoices and hints, read out loud',
          trailing: Pill('PLAY', bg: C.limeBright, fg: C.ink),
          onTap: () => Briefing.speak(s),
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


Future<void> _pickWallpaper(BuildContext context, AppState s) => showPopup<void>(
      context,
      (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('WALLPAPER', style: inter(24, w: FontWeight.w300)),
          const SizedBox(height: 4),
          Text('Shown in light mode', style: inter(11, color: C.popupInk)),
          const SizedBox(height: 12),
          SizedBox(
            height: 400,
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int n = 0; n <= 10; n++)
                    GestureDetector(
                      onTap: () {
                        s.setWallpaper(n);
                        Navigator.pop(ctx);
                      },
                      child: Container(
                        width: 78,
                        height: 150,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: C.popupCell,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: s.wallpaper == n ? C.teal : Colors.transparent, width: 3),
                        ),
                        child: n == 0
                            ? Center(child: Text('NONE', style: inter(10, w: FontWeight.w800, color: C.popupInk)))
                            : Image.asset(wallpaperAsset(n), fit: BoxFit.cover, alignment: Alignment.bottomCenter, cacheWidth: 240),
                      ),
                    ),
                ],
              ),
            ),
          ),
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
                decoration: BoxDecoration(color: s.themeMode == e.$1 ? C.teal : C.popupCell, borderRadius: BorderRadius.circular(18)),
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
