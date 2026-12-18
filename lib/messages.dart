import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dialogs.dart';
import 'l10n.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

/// Ready-made messages for clients (payment reminders, follow-ups, thanks ...), in English or Arabic.
class Msg {
  static const kinds = ['reminder', 'followup', 'extension', 'thanks', 'delivery'];

  static String _digits(String s) => s.replaceAll(RegExp(r'[^0-9+]'), '');

  /// Phone number as wa.me wants it (digits only, with the country code).
  static String waNumber(String phone) {
    var d = _digits(phone);
    if (d.isEmpty) return '';
    if (d.startsWith('+')) return d.substring(1);
    if (d.startsWith('00')) return d.substring(2);
    if (d.startsWith('0') && d.length == 11) return '2$d'; // Egyptian mobile written locally
    return d;
  }

  /// [tone]: friendly | firm | final (reminders only).
  static String build({
    required String kind,
    required String lang,
    String tone = 'friendly',
    required String client,
    String code = '',
    String amount = '',
    String due = '',
    int daysLate = 0,
    String project = '',
    required String me,
    String payInfo = '',
  }) {
    final ar = lang == 'ar';
    final who = client.trim().isEmpty ? (ar ? 'عميلنا العزيز' : 'there') : client.trim();
    final pay = payInfo.trim().isEmpty ? '' : (ar ? '\n\nبيانات الدفع:\n${payInfo.trim()}' : '\n\nPayment details:\n${payInfo.trim()}');
    switch (kind) {
      case 'followup':
        return ar
            ? 'مرحباً $who،\n\nأتمنى أن تكون بخير. أردت المتابعة بخصوص عرض السعر $code${amount.isEmpty ? '' : ' بمبلغ $amount'}${project.isEmpty ? '' : ' لمشروع "$project"'}. هل لديك أي ملاحظات أو أسئلة؟ يسعدني تعديل أي شيء ليناسبك.\n\nشكراً لك،\n$me'
            : 'Hello $who,\n\nHope you are well. I wanted to follow up on quote $code${amount.isEmpty ? '' : ' for $amount'}${project.isEmpty ? '' : ' ("$project")'}. Do you have any feedback or questions? I am happy to adjust anything to suit you.\n\nThank you,\n$me';
      case 'extension':
        return ar
            ? 'مرحباً $who،\n\nبخصوص مشروع "$project"، أحتاج إلى تمديد بسيط للموعد النهائي ليكون التسليم بجودة أفضل. الموعد الجديد المقترح: $due. أقدّر تفهمك، وأخبرني إن كان ذلك مناسباً.\n\nشكراً،\n$me'
            : 'Hello $who,\n\nRegarding "$project": I need a short extension on the deadline so I can deliver it at the quality it deserves. The new date I suggest is $due. I appreciate your understanding, please let me know if that works.\n\nThank you,\n$me';
      case 'thanks':
        return ar
            ? 'مرحباً $who،\n\nوصلتني الدفعة${code.isEmpty ? '' : ' الخاصة بالفاتورة $code'}${amount.isEmpty ? '' : ' بمبلغ $amount'}. شكراً جزيلاً لك! سعدت بالعمل معك وأتطلع لمشاريع قادمة.\n\nمع التقدير،\n$me'
            : 'Hello $who,\n\nI received the payment${code.isEmpty ? '' : ' for invoice $code'}${amount.isEmpty ? '' : ' of $amount'}. Thank you very much! It was a pleasure working with you and I look forward to the next project.\n\nBest regards,\n$me';
      case 'delivery':
        return ar
            ? 'مرحباً $who،\n\nمرفق ملفات مشروع "$project" النهائية. أرجو مراجعتها وإبلاغي بأي ملاحظات.\n\nمع التقدير،\n$me'
            : 'Hello $who,\n\nPlease find the final files for "$project" attached. Kindly review them and let me know if you have any notes.\n\nBest regards,\n$me';
      default: // reminder
        final late = daysLate > 0;
        if (ar) {
          if (!late) {
            return 'مرحباً $who،\n\nتذكير لطيف بأن الفاتورة $code بمبلغ $amount يحين موعد سدادها في $due.$pay\n\nشكراً لك،\n$me';
          }
          switch (tone) {
            case 'firm':
              return 'مرحباً $who،\n\nالفاتورة $code بمبلغ $amount متأخرة $daysLate يوم (الاستحقاق $due). أرجو ترتيب الدفع هذا الأسبوع، أو إبلاغي إن كانت هناك أي مشكلة.$pay\n\nمع الشكر،\n$me';
            case 'final':
              return 'عزيزي $who،\n\nهذا تذكير أخير بخصوص الفاتورة $code بمبلغ $amount، وهي متأخرة $daysLate يوم. أرجو السداد خلال ٣ أيام، وإلا سأضطر لإيقاف العمل على المشاريع الجارية إلى حين السداد.$pay\n\nمع التقدير،\n$me';
            default:
              return 'مرحباً $who،\n\nأتمنى أن تكون بخير. تذكير بسيط بأن الفاتورة $code بمبلغ $amount كان موعد استحقاقها $due. هل يمكنك إخباري بموعد التحويل؟$pay\n\nشكراً لك،\n$me';
          }
        }
        if (!late) {
          return 'Hello $who,\n\nA friendly heads-up that invoice $code for $amount is due on $due.$pay\n\nThank you,\n$me';
        }
        switch (tone) {
          case 'firm':
            return 'Hello $who,\n\nInvoice $code for $amount is now $daysLate ${daysLate == 1 ? 'day' : 'days'} overdue (due $due). Please arrange the payment this week, or let me know if there is an issue.$pay\n\nRegards,\n$me';
          case 'final':
            return 'Dear $who,\n\nThis is a final reminder: invoice $code for $amount is $daysLate ${daysLate == 1 ? 'day' : 'days'} overdue. Please settle it within 3 days, otherwise I will have to pause work on current projects until it is paid.$pay\n\nSincerely,\n$me';
          default:
            return 'Hi $who,\n\nHope you are doing well! A quick reminder that invoice $code for $amount was due on $due. Could you let me know when I can expect the payment?$pay\n\nThank you!\n$me';
        }
    }
  }

  /// A reminder text for an unpaid invoice.
  static String forInvoice(AppState s, Invoice inv, {String tone = 'friendly', String? lang}) {
    final p = s.project(inv.projectId);
    final late = s.today.difference(dayOf(inv.due)).inDays;
    return build(
      kind: 'reminder',
      lang: lang ?? kLang,
      tone: tone,
      client: p?.client ?? '',
      code: inv.code,
      amount: '${money(inv.balance > 0 ? inv.balance : inv.total)} ${inv.cur}',
      due: dPill(inv.due),
      daysLate: late > 0 ? late : 0,
      project: p?.name ?? '',
      me: s.profile.name,
      payInfo: s.profile.payInfo,
    );
  }

  static Future<bool> whatsapp(String text, String phone) async {
    final n = waNumber(phone);
    final uri = Uri.parse('https://wa.me/$n?text=${Uri.encodeComponent(text)}');
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> email(String text, String to, String subject) async {
    final uri = Uri.parse('mailto:$to?subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(text)}');
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

/// Shows a message that can be edited, then sent by WhatsApp, email, copied or shared.
Future<void> showMessageSheet(
  BuildContext context, {
  required String title,
  required String text,
  String phone = '',
  String email = '',
  String subject = '',
  List<String> tones = const [],
  String initialTone = '',
  String Function(String tone, String lang)? rebuild,
}) {
  final c = TextEditingController(text: text);
  var tone = tones.isEmpty ? '' : (tones.contains(initialTone) ? initialTone : tones.first);
  var lang = kLang;
  return showPopup<void>(
    context,
    (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        Widget chip(String label, bool on, VoidCallback onTap) => GestureDetector(
              onTap: onTap,
              child: Container(
                margin: const EdgeInsetsDirectional.only(end: 6),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(color: on ? C.navy : C.popupCell, borderRadius: BorderRadius.circular(14)),
                child: Text(label, style: inter(10, w: FontWeight.w700, color: on ? Colors.white : C.popupInk)),
              ),
            );
        void regen() {
          if (rebuild != null) c.text = rebuild(tone, lang);
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: inter(22, w: FontWeight.w300)),
            const SizedBox(height: 12),
            if (rebuild != null)
              Wrap(runSpacing: 6, children: [
                for (final t in tones)
                  chip(t == 'friendly' ? 'FRIENDLY' : (t == 'firm' ? 'FIRM' : 'FINAL'), tone == t, () {
                    set(() => tone = t);
                    regen();
                  }),
                chip('ENGLISH', lang == 'en', () {
                  set(() => lang = 'en');
                  regen();
                }),
                chip('عربي', lang == 'ar', () {
                  set(() => lang = 'ar');
                  regen();
                }),
              ]),
            if (rebuild != null) const SizedBox(height: 10),
            TField(controller: c, hint: 'Message', maxLines: 9, clearOnFocus: false),
            const SizedBox(height: 12),
            Row(children: [
              ActionTile(
                label: 'WHATSAPP',
                icon: Icons.chat_rounded,
                bg: C.limeBright,
                onTap: () async {
                  final ok = await Msg.whatsapp(c.text, phone);
                  if (!ok && ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('WhatsApp is not installed')));
                },
              ),
              const SizedBox(width: 8),
              ActionTile(
                label: 'EMAIL',
                icon: Icons.mail_rounded,
                bg: C.popupCell,
                onTap: () async {
                  final ok = await Msg.email(c.text, email, subject);
                  if (!ok && ctx.mounted) ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('No email app found on this phone')));
                },
              ),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              ActionTile(
                label: 'COPY',
                icon: Icons.copy_rounded,
                bg: C.popupCell,
                onTap: () {
                  Clipboard.setData(ClipboardData(text: c.text));
                  ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Copied')));
                },
              ),
              const SizedBox(width: 8),
              ActionTile(
                label: 'SHARE',
                icon: Icons.ios_share_rounded,
                bg: C.popupCell,
                onTap: () => Share.share(c.text, subject: subject),
              ),
            ]),
            const SizedBox(height: 10),
            PBtn('CLOSE', () => Navigator.pop(ctx)),
          ],
        );
      },
    ),
  );
}

/// Payment reminder for an invoice: pick the tone, edit, send.
Future<void> showRemindDialog(BuildContext context, Invoice inv) {
  final s = context.read<AppState>();
  final p = s.project(inv.projectId);
  final late = s.today.difference(dayOf(inv.due)).inDays;
  return showMessageSheet(
    context,
    title: 'PAYMENT REMINDER',
    text: Msg.forInvoice(s, inv, tone: late > 14 ? 'firm' : 'friendly'),
    phone: p?.phone ?? '',
    email: p?.email ?? '',
    subject: '${kLang == 'ar' ? 'تذكير بالدفع' : 'Payment reminder'} ${inv.code}',
    tones: const ['friendly', 'firm', 'final'],
    initialTone: late > 14 ? 'firm' : 'friendly',
    rebuild: (tone, lang) => Msg.forInvoice(s, inv, tone: tone, lang: lang),
  );
}
