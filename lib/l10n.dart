// English / Arabic support.
//
// `Text` here shadows Flutter's Text: every string shown in the app goes through tr(),
// which looks it up in the Arabic table when the app language is Arabic.
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/material.dart' as m show Text;
import 'theme.dart';

bool get isAr => kLang == 'ar';

/// Marks every widget dirty so const widgets pick up a language change too.
void rebuildAll() {
  void visit(Element e) {
    e.markNeedsBuild();
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.addPostFrameCallback((_) {
    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  });
}

/// Translates [s] when the app is in Arabic. Unknown strings (names, numbers...) pass through.
String tr(String s) {
  if (kLang != 'ar' || s.isEmpty) return s;
  final hit = _ar[s];
  if (hit != null) return hit;
  final t = s.trim();
  if (t.isEmpty) return s;
  final lead = s.substring(0, s.indexOf(t));
  final trail = s.substring(s.indexOf(t) + t.length);
  final h2 = _ar[t];
  if (h2 != null) return '$lead$h2$trail';
  for (final p in _patterns) {
    final m = p.re.firstMatch(t);
    if (m != null) {
      var out = p.ar;
      for (int i = 1; i <= m.groupCount; i++) {
        out = out.replaceFirst('{}', tr(m.group(i) ?? ''));
      }
      return '$lead$out$trail';
    }
  }
  return s;
}

class _Pat {
  final RegExp re;
  final String ar;
  _Pat(this.re, this.ar);
}

final List<_Pat> _patterns = [
  for (final e in (_arTemplates.entries.toList()..sort((a, b) => b.key.length.compareTo(a.key.length))))
    _Pat(RegExp('^${RegExp.escape(e.key).replaceAll(RegExp.escape('{}'), '(.+?)')}\$', dotAll: true), e.value),
];

InlineSpan _trSpan(InlineSpan s) {
  if (s is TextSpan) {
    return TextSpan(
      text: s.text == null ? null : tr(s.text!),
      children: s.children?.map(_trSpan).toList(),
      style: s.style,
      recognizer: s.recognizer,
      semanticsLabel: s.semanticsLabel,
    );
  }
  return s;
}

class Text extends StatelessWidget {
  final String? data;
  final InlineSpan? span;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextDirection? textDirection;
  final bool? softWrap;

  const Text(String this.data, {super.key, this.style, this.textAlign, this.maxLines, this.overflow, this.textDirection, this.softWrap}) : span = null;

  const Text.rich(InlineSpan this.span, {super.key, this.style, this.textAlign, this.maxLines, this.overflow, this.textDirection, this.softWrap}) : data = null;

  @override
  Widget build(BuildContext context) {
    if (span != null) {
      return m.Text.rich(_trSpan(span!), style: style, textAlign: textAlign, maxLines: maxLines, overflow: overflow, textDirection: textDirection, softWrap: softWrap);
    }
    return m.Text(tr(data!), style: style, textAlign: textAlign, maxLines: maxLines, overflow: overflow, textDirection: textDirection, softWrap: softWrap);
  }
}

// ───────────────────────── Arabic table ─────────────────────────
const Map<String, String> _ar = {
  // navigation / pages
  'TODAY': 'اليوم',
  'UPCOMING': 'قادمة',
  'OVERDUE': 'متأخرة',
  'INVOICES': 'الفواتير',
  'INVOICE': 'فاتورة',
  'PROJECTS': 'المشاريع',
  'TASKS': 'المهام',
  'SPACES': 'المساحات',
  'CLIENTS': 'العملاء',
  'PROFILE': 'الملف الشخصي',
  'SETTINGS': 'الإعدادات',
  'TRASH': 'المحذوفات',
  'BACKUP': 'النسخ الاحتياطي',
  'SWITCH SPACES': 'تبديل المساحات',
  'CALENDAR': 'التقويم',
  'SELECT DATE': 'اختر التاريخ',
  'NOTES': 'الملاحظات',
  // dashboard
  'TASKS PROGRESS': 'تقدم المهام',
  'DONE': 'منجزة',
  'PENDING': 'معلّقة',
  'UNPAID INVOICES': 'فواتير غير مدفوعة',
  'PENDING INVOICES': 'فواتير معلّقة',
  'PENDING\nINVOICES': 'فواتير\nمعلّقة',
  'Nothing due today.': 'لا شيء مستحق اليوم.',
  'No upcoming tasks.': 'لا توجد مهام قادمة.',
  'Nothing overdue. Nice.': 'لا شيء متأخر. أحسنت.',
  'No invoices yet.': 'لا توجد فواتير بعد.',
  'NOTHING HERE': 'لا شيء هنا',
  // statuses
  'ACTIVE': 'نشط',
  'ON HOLD': 'متوقف',
  'COMPLETED': 'مكتمل',
  'UNPAID': 'غير مدفوعة',
  'PAID': 'مدفوعة',
  'DUE TODAY': 'مستحقة اليوم',
  'OVERDUE ': 'متأخرة ',
  'DAY': 'يوم',
  'DAYS': 'أيام',
  'INVOICED': 'مفوتَرة',
  'NOT INVOICED': 'غير مفوتَرة',
  'LOW': 'منخفضة',
  'NORMAL': 'عادية',
  'URGENT': 'عاجلة',
  'CLIENT NAME': 'اسم العميل',
  'NO CLIENT': 'بدون عميل',
  'CLIENT': 'العميل',
  // plus menu / actions
  'PERSONAL\nASSISTANT': 'المساعد\nالشخصي',
  'NEW\nINVOICE': 'فاتورة\nجديدة',
  'NEW\nPROJECT': 'مشروع\nجديد',
  'NEW\nSPACE': 'مساحة\nجديدة',
  'NEW SPACE': 'مساحة جديدة',
  'ADD\nTASK': 'إضافة\nمهمة',
  'CREATE\nINVOICE': 'إنشاء\nفاتورة',
  'CANCEL\nPROJECT': 'إلغاء\nالمشروع',
  'VIEW\nPROJECT': 'عرض\nالمشروع',
  'RESCHEDULE\nTASK': 'تغيير\nالموعد',
  'MARK AS\nDONE': 'تحديد\nكمنجزة',
  'MARK AS\nPENDING': 'تحديد\nكمعلّقة',
  'MARK AS\nPAID': 'تحديد\nكمدفوعة',
  'MARK AS\nUNPAID': 'تحديد\nكغير مدفوعة',
  'DELETE\nTASK': 'حذف\nالمهمة',
  'DELETE\nINVOICE': 'حذف\nالفاتورة',
  'EDIT\nINVOICE': 'تعديل\nالفاتورة',
  'SAVE\nINVOICE': 'حفظ\nالفاتورة',
  'SEND\nINVOICE': 'إرسال\nالفاتورة',
  'DOWNLOAD\nAS PDF': 'تحميل\nPDF',
  'CANCEL PROJECT': 'إلغاء المشروع',
  '+ ADD TASK': '+ إضافة مهمة',
  '+ ADD NOTES': '+ إضافة ملاحظات',
  '+ NEW CLIENT': '+ عميل جديد',
  'ADD TASK': 'إضافة مهمة',
  // buttons
  'SAVE': 'حفظ',
  'CANCEL': 'إلغاء',
  'CLOSE': 'إغلاق',
  'DELETE': 'حذف',
  'CREATE': 'إنشاء',
  'KEEP IT': 'إبقاء',
  'CONTINUE': 'متابعة',
  'EMPTY': 'إفراغ',
  'DELETE ALL': 'حذف الكل',
  'DELETE FOREVER': 'حذف نهائي',
  'RESTORE': 'استعادة',
  'REMOVE PHOTO': 'إزالة الصورة',
  'BACK UP NOW': 'إنشاء نسخة الآن',
  'PICK A PROJECT': 'اختر مشروعاً',
  // project / task popups
  'PROJECT NAME': 'اسم المشروع',
  'TASK NAME': 'اسم المهمة',
  'NEW NOTE': 'ملاحظة جديدة',
  'EDIT NOTE': 'تعديل الملاحظة',
  'Leave empty to delete this note': 'اتركها فارغة لحذف الملاحظة',
  'Write some notes': 'اكتب بعض الملاحظات',
  'Write a description ...': 'اكتب وصفاً ...',
  'New Project': 'مشروع جديد',
  'New Task': 'مهمة جديدة',
  'Status': 'الحالة',
  'Priority': 'الأولوية',
  'Due': 'الاستحقاق',
  'Price': 'السعر',
  'Description': 'الوصف',
  'PRICE': 'السعر',
  'Cancel this project?': 'إلغاء هذا المشروع؟',
  'Delete this task?': 'حذف هذه المهمة؟',
  'Delete this invoice?': 'حذف هذه الفاتورة؟',
  'Delete this client?': 'حذف هذا العميل؟',
  'Delete this space?': 'حذف هذه المساحة؟',
  'Delete this backup?': 'حذف هذه النسخة؟',
  'Move to trash?': 'نقل إلى المحذوفات؟',
  'Delete for good?': 'حذف نهائي؟',
  'Empty the trash?': 'إفراغ المحذوفات؟',
  'Empty this space?': 'إفراغ هذه المساحة؟',
  'Delete everything?': 'حذف كل شيء؟',
  'Are you sure?': 'هل أنت متأكد؟',
  'Restore this backup?': 'استعادة هذه النسخة؟',
  'This cannot be undone.': 'لا يمكن التراجع عن هذا.',
  'This removes all your data from this phone.': 'سيؤدي هذا إلى حذف كل بياناتك من هذا الهاتف.',
  'You need at least one space.': 'تحتاج إلى مساحة واحدة على الأقل.',
  'Finish some tasks first. Only finished tasks are invoiced.': 'أنهِ بعض المهام أولاً. تُفوتَر المهام المنتهية فقط.',
  'Create a project first in this space': 'أنشئ مشروعاً أولاً في هذه المساحة',
  'AI mode is coming soon': 'المساعد الشخصي قادم قريباً',
  // invoice
  'INVOICE NUMBER:': 'رقم الفاتورة:',
  'No.': 'م',
  'COUNT': 'العدد',
  'UNIT\nPRICE': 'سعر\nالوحدة',
  'TOTAL\nPRICE': 'السعر\nالإجمالي',
  'City, Country': 'المدينة، الدولة',
  'City, country': 'المدينة، الدولة',
  '+XXX XX XXX XXXX': '+XXX XX XXX XXXX',
  'No email app found on this phone': 'لا يوجد تطبيق بريد على هذا الهاتف',
  'CLIENT EMAIL': 'بريد العميل',
  // clients
  'NEW CLIENT': 'عميل جديد',
  'EDIT CLIENT': 'تعديل العميل',
  'Client name': 'اسم العميل',
  'Email': 'البريد الإلكتروني',
  'EMAIL': 'البريد الإلكتروني',
  'PHONE': 'الهاتف',
  'Phone': 'الهاتف',
  'CITY, COUNTRY': 'المدينة، الدولة',
  'Tap to add': 'اضغط للإضافة',
  // profile
  'FULL NAME': 'الاسم الكامل',
  'Full name': 'الاسم الكامل',
  'JOB TITLE': 'المسمى الوظيفي',
  'Job title': 'المسمى الوظيفي',
  'These details appear on the invoices you send.': 'تظهر هذه البيانات على الفواتير التي ترسلها.',
  'Could not open the gallery': 'تعذّر فتح المعرض',
  // spaces
  'Space name': 'اسم المساحة',
  'MY WORKSPACE': 'مساحة عملي',
  'THEME': 'السمة',
  'MINT': 'نعناعي',
  'OCEAN': 'محيطي',
  'SUNSET': 'غروب',
  'LAVENDER': 'لافندر',
  'FOREST': 'غابة',
  'GRAPHITE': 'جرافيت',
  // settings
  'THIS SPACE': 'هذه المساحة',
  'ALL SPACES': 'كل المساحات',
  'DATA': 'البيانات',
  'ABOUT': 'حول',
  'LANGUAGE': 'اللغة',
  'Language': 'اللغة',
  'English': 'English',
  'العربية': 'العربية',
  'Currency': 'العملة',
  'CURRENCY': 'العملة',
  'Used on all projects and invoices': 'تُستخدم في كل المشاريع والفواتير',
  'Payment terms': 'شروط الدفع',
  'PAYMENT TERMS': 'شروط الدفع',
  'Default due date of new invoices': 'موعد استحقاق الفواتير الجديدة',
  'ON RECEIPT': 'عند الاستلام',
  'Overdue alerts': 'تنبيهات التأخير',
  'Show a reminder on Today when something is overdue': 'عرض تذكير في صفحة اليوم عند وجود متأخرات',
  'Haptic feedback': 'الاهتزاز عند اللمس',
  'Exchange rates': 'أسعار الصرف',
  'Every task is already on an invoice.': 'كل المهام موجودة في فواتير بالفعل.',
  'No other tasks to add': 'لا توجد مهام أخرى للإضافة',
  'NOT DONE': 'غير مكتملة',
  'Appearance': 'المظهر',
  'NONE': 'بدون',
  'Shown in light mode': 'تظهر في الوضع الفاتح',
  'WALLPAPER': 'الخلفية',
  'Pick a landscape for the app background': 'اختر منظراً طبيعياً لخلفية التطبيق',
  'Wallpaper': 'الخلفية',
  'APPEARANCE': 'المظهر',
  'Dark mode follows day and night': 'يتبع الوضع الداكن الليل والنهار',
  'Light or dark look': 'فاتح أو داكن',
  'LIGHT': 'فاتح',
  'DARK': 'داكن',
  'AUTO': 'تلقائي',
  'Always light': 'فاتح دائماً',
  'Always dark': 'داكن دائماً',
  'Dark at night, light by day': 'داكن ليلاً وفاتح نهاراً',
  'Dark mode starts': 'يبدأ الوضع الداكن',
  'Light mode starts': 'يبدأ الوضع الفاتح',
  'DARK MODE STARTS': 'يبدأ الوضع الداكن',
  'LIGHT MODE STARTS': 'يبدأ الوضع الفاتح',
  'Evening': 'المساء',
  'Morning': 'الصباح',
  'Test notification': 'إشعار تجريبي',
  'Sends one now and one in a minute': 'يرسل إشعارًا الآن وآخر بعد دقيقة',
  'NOTIFICATIONS': 'الإشعارات',
  'Morning summary': 'ملخص الصباح',
  'Tasks due today': 'مهام اليوم',
  'Evening summary': 'ملخص المساء',
  'What you got done today': 'ما أنجزته اليوم',
  'Task reminders': 'تذكيرات المهام',
  'Notify at the time set on a task': 'تنبيه في الوقت المحدد لكل مهمة',
  'MORNING SUMMARY': 'ملخص الصباح',
  'EVENING SUMMARY': 'ملخص المساء',
  'REMINDER TIME': 'وقت التذكير',
  'Reminder': 'التذكير',
  'NO REMINDER': 'بدون تذكير',
  'SET': 'تعيين',
  'CLEAR': 'مسح',
  '+ ADD PAID TASK': '+ إضافة مهمة مدفوعة',
  'IN RETAINER': 'ضمن الاتفاق الشهري',
  'Nothing left to invoice.': 'لا يوجد ما يُفوتَر.',
  'The whole project is billed at the monthly price. Tasks have no price; add a paid task for extra work.': 'يُفوتَر المشروع كله بالسعر الشهري. المهام بلا سعر؛ أضف مهمة مدفوعة للعمل الإضافي.',
  'MONTHLY RETAINER': 'اتفاق شهري',
  'Retainer': 'الاتفاق الشهري',
  'ON': 'مفعّل',
  'OFF': 'معطّل',
  'Amount per month': 'المبلغ الشهري',
  'AMOUNT PER MONTH': 'المبلغ الشهري',
  'Billing day': 'يوم الفوترة',
  'Starts': 'يبدأ',
  'Ends': 'ينتهي',
  'NO END': 'بدون نهاية',
  'A task is added to the project on the billing day each month.': 'تُضاف مهمة إلى المشروع في يوم الفوترة من كل شهر.',
  'Delete this note?': 'حذف هذه الملاحظة؟',
  'This note will be permanently deleted.': 'ستُحذف هذه الملاحظة نهائياً.',
  '+ ADD LINE': '+ إضافة سطر',
  'Rates By Exchange Rate API · updated daily': 'الأسعار من Exchange Rate API · تُحدَّث يومياً',
  'ACTIVE\nPROJECTS': 'المشاريع\nالنشطة',
  'ON HOLD\nPROJECTS': 'المشاريع\nالمتوقفة',
  'COMPLETED\nPROJECTS': 'المشاريع\nالمكتملة',
  'UNPAID\nINVOICES': 'فواتير\nغير مدفوعة',
  'PAID\nINVOICES': 'فواتير\nمدفوعة',
  'Soft vibration on taps': 'اهتزاز خفيف عند الضغط',
  'Currency, payment terms and alerts belong to this space only. Switch spaces to set them for another one.': 'العملة وشروط الدفع والتنبيهات خاصة بهذه المساحة فقط. بدّل المساحة لضبطها لمساحة أخرى.',
  'Empty this space': 'إفراغ هذه المساحة',
  'Delete everything': 'حذف كل شيء',
  'Spaces, projects, clients, invoices, backups and profile': 'المساحات والمشاريع والعملاء والفواتير والنسخ الاحتياطية والملف الشخصي',
  'Space emptied': 'تم إفراغ المساحة',
  'Sabaar': 'صبار',
  'Version 1.3.0': 'الإصدار 1.3.0',
  // trash / backup
  'Weekly automatic backup': 'نسخ احتياطي تلقائي أسبوعياً',
  'Keeps your last 5 automatic backups': 'يحتفظ بآخر 5 نسخ تلقائية',
  'Backup saved on this phone': 'تم حفظ النسخة على هذا الهاتف',
  'Backup restored': 'تمت استعادة النسخة',
  'Backups are stored on this phone. Swipe a backup to delete it.': 'النسخ محفوظة على هذا الهاتف. اسحب النسخة لحذفها.',
  'Your current data will be replaced by this backup. Back up first if you want to keep it.': 'ستُستبدل بياناتك الحالية بهذه النسخة. أنشئ نسخة احتياطية أولاً إن أردت الاحتفاظ بها.',
  'MANUAL': 'يدوية',
  'AM': 'ص',
  'PM': 'م',
  // v3 features
  'QUOTE': 'عرض سعر',
  'OPEN\nQUOTES': 'عروض\nالأسعار',
  'PARTIAL': 'جزئي',
  'DISCOUNT': 'خصم',
  'TAX': 'ضريبة',
  'SUBTOTAL': 'المجموع الفرعي',
  'TOTAL': 'الإجمالي',
  'BALANCE DUE': 'المتبقي',
  'PAYMENT DETAILS': 'بيانات الدفع',
  'QUOTE NUMBER:': 'رقم العرض:',
  'SEND\nQUOTE': 'إرسال\nالعرض',
  'DELETE\nQUOTE': 'حذف\nالعرض',
  'RECORD\nPAYMENT': 'تسجيل\nدفعة',
  'MAKE AN\nINVOICE': 'تحويل\nلفاتورة',
  'PAYMENTS': 'الدفعات',
  'Remove this payment?': 'حذف هذه الدفعة؟',
  'REMOVE': 'حذف',
  'RECORD PAYMENT': 'تسجيل دفعة',
  'Turn this quote into an invoice?': 'تحويل العرض إلى فاتورة؟',
  'CREATE INVOICE': 'إنشاء فاتورة',
  'It gets the next invoice number and a new due date. Its tasks are marked as invoiced.': 'ستحصل على رقم الفاتورة التالي وتاريخ استحقاق جديد، وتُعلَّم مهامها كمفوتَرة.',
  'Delete this quote?': 'حذف عرض السعر؟',
  '+ NEW QUOTE': '+ عرض سعر جديد',
  'TAX / VAT %': 'الضريبة %',
  'e.g. 14': 'مثال: 14',
  'NOTES ✓': 'ملاحظات ✓',
  'NOTES: —': 'ملاحظات: —',
  'Notes or terms shown on the invoice': 'ملاحظات أو شروط تظهر على الفاتورة',
  'REPORTS': 'التقارير',
  'SEARCH': 'بحث',
  'Search projects, tasks, invoices, clients': 'ابحث في المشاريع والمهام والفواتير والعملاء',
  'Type a name, a client, a task or an invoice number.': 'اكتب اسماً أو عميلاً أو مهمة أو رقم فاتورة.',
  'INVOICES AND QUOTES': 'الفواتير وعروض الأسعار',
  'Repeat': 'التكرار',
  'NO REPEAT': 'بدون تكرار',
  'DAILY': 'يومياً',
  'WEEKLY': 'أسبوعياً',
  'MONTHLY': 'شهرياً',
  'INVOICE DETAILS': 'بيانات الفاتورة',
  'Logo': 'الشعار',
  'Shown at the top of your invoices': 'يظهر أعلى فواتيرك',
  'Tap to change': 'اضغط للتغيير',
  'Remove logo': 'حذف الشعار',
  'Payment details': 'بيانات الدفع',
  'Bank account, IBAN, wallet ... (shown on invoices)': 'حساب بنكي، IBAN، محفظة ... (تظهر على الفواتير)',
  'Bank, account number, IBAN ...': 'البنك، رقم الحساب، IBAN ...',
  'Default notes': 'الملاحظات الافتراضية',
  'DEFAULT NOTES': 'الملاحظات الافتراضية',
  'Terms or a thank-you line for new invoices': 'شروط أو عبارة شكر للفواتير الجديدة',
  'Payment terms, thank you ...': 'شروط الدفع، شكراً ...',
  'Overdue invoices': 'فواتير متأخرة',
  'Every morning while an invoice is past its due date': 'كل صباح طالما هناك فاتورة متأخرة',
  'Late tasks': 'مهام متأخرة',
  'Every morning while a task is past its due date': 'كل صباح طالما هناك مهمة متأخرة',
  'INCOME': 'الدخل',
  'OUTSTANDING': 'المستحق',
  'INCOME BY MONTH': 'الدخل حسب الشهر',
  'INCOME BY CLIENT': 'الدخل حسب العميل',
  'BY CURRENCY': 'حسب العملة',
  'Nothing yet.': 'لا شيء بعد.',
  'Income counts the payments you record on invoices, converted at the current rate.': 'يُحسب الدخل من الدفعات المسجلة على الفواتير، محوَّلة بالسعر الحالي.',
  // ai assistant
  'PERSONAL ASSISTANT': 'المساعد الشخصي',
  'Say or type a project and its tasks. Include dates and prices if you like.': 'قل أو اكتب مشروعاً ومهامه. يمكنك ذكر المواعيد والأسعار.',
  'e.g. New project Nile Cafe branding for Mona: logo by Sunday 3000 EGP, menu design next week': 'مثال: مشروع جديد هوية مقهى النيل للعميلة منى: تصميم الشعار يوم الأحد ٣٠٠٠ جنيه، تصميم المنيو الأسبوع الجاي',
  'Listening ... tap to stop': 'أستمع ... اضغط للإيقاف',
  'Tap the microphone and speak': 'اضغط على الميكروفون وتحدث',
  'EGYPTIAN': 'مصري',
  'SAUDI': 'سعودي',
  'EMIRATI': 'إماراتي',
  'ENGLISH': 'إنجليزي',
  'REVIEW': 'مراجعة',
  'NEW PROJECT': 'مشروع جديد',
  'ADD TO EXISTING': 'إضافة لمشروع قائم',
  'No tasks': 'لا توجد مهام',
  'BACK': 'رجوع',
  'UNDERSTAND': 'تحليل',
  'THINKING ...': 'أفكر ...',
  'The assistant needs a free Groq key. Create one at console.groq.com (no card needed) and paste it here once.': 'يحتاج المساعد إلى مفتاح Groq مجاني. أنشئه من console.groq.com (بدون بطاقة) والصقه هنا مرة واحدة.',
  'ADD KEY': 'إضافة المفتاح',
  'GROQ KEY': 'مفتاح Groq',
  'Groq key': 'مفتاح Groq',
  'Free key from console.groq.com · needed for the assistant': 'مفتاح مجاني من console.groq.com · مطلوب للمساعد',
  'Saved on this phone only': 'محفوظ على هذا الهاتف فقط',
  'NOT SET': 'غير مضبوط',
  'Voice dialect': 'لهجة الصوت',
  'Tap to change. Auto follows the app language': 'اضغط للتغيير. التلقائي يتبع لغة التطبيق',
  'Add your Groq key in Settings first.': 'أضف مفتاح Groq من الإعدادات أولاً.',
  'The Groq key was rejected. Check it in Settings.': 'تم رفض مفتاح Groq. تحقق منه في الإعدادات.',
  'Too many requests. Wait a minute and try again.': 'طلبات كثيرة. انتظر دقيقة وحاول مجدداً.',
  'I could not understand that. Try saying it again.': 'لم أفهم ذلك. حاول قولها مرة أخرى.',
  'I did not hear a project or a task. Try again.': 'لم أسمع مشروعاً أو مهمة. حاول مجدداً.',
  'Something went wrong. Check your internet and try again.': 'حدث خطأ. تحقق من الإنترنت وحاول مجدداً.',
  'Voice input is not available. Allow the microphone and make sure the Google app is installed.': 'الإدخال الصوتي غير متاح. اسمح بالميكروفون وتأكد من تثبيت تطبيق Google.',
  'The request timed out.': 'انتهت مهلة الطلب.',
  'Could not read the answer.': 'تعذرت قراءة الرد.',
  'Something went wrong.': 'حدث خطأ.',
  // voice engine
  'Writing it down ...': 'أكتب ما قلته ...',
  'Allow the microphone for Sabaar in the phone settings.': 'اسمح بالميكروفون لتطبيق صبار من إعدادات الهاتف.',
  'No audio was recorded.': 'لم يتم تسجيل أي صوت.',
  'I did not hear anything. Try again, a little closer to the microphone.': 'لم أسمع شيئاً. حاول مجدداً وبالقرب من الميكروفون.',
  'I did not hear anything. Try again, or switch the voice engine in Settings.': 'لم أسمع شيئاً. حاول مجدداً أو غيّر محرك الصوت من الإعدادات.',
  'Voice engine': 'محرك الصوت',
  'Phone recognizer (free, no key)': 'مُتعرّف الهاتف (مجاني، بدون مفتاح)',
  'Whisper on Groq (best for dialects, needs the key)': 'Whisper عبر Groq (الأفضل للهجات، يحتاج المفتاح)',
  'WHISPER': 'Whisper',
  // ai page
  'Hello': 'أهلاً',
  'How can I help you today?': 'كيف أساعدك اليوم؟',
  'Ask anything...': 'اسأل أي شيء...',
  'Thinking ...': 'أفكر ...',
  'Say or type a project and its tasks. Dates and prices are welcome.': 'قل أو اكتب مشروعاً ومهامه. المواعيد والأسعار مرحب بها.',
  'Tap to add your free Groq key (console.groq.com). The assistant needs it.': 'اضغط لإضافة مفتاح Groq المجاني (console.groq.com). المساعد يحتاجه.',
  // hourly
  'HOURLY RATE': 'السعر بالساعة',
  'Hourly billing': 'الفوترة بالساعة',
  'Rate per hour': 'السعر في الساعة',
  'RATE PER HOUR': 'السعر في الساعة',
  'Start and finish a timer on each task. Its price becomes the hours worked times your hourly rate.': 'ابدأ مؤقتاً وأنهِه على كل مهمة. يصبح سعر المهمة عدد الساعات مضروباً في سعر الساعة.',
  'COUNTING TIME': 'جارٍ احتساب الوقت',
  'TIME SPENT': 'الوقت المستغرق',
  'START': 'ابدأ',
  'FINISH': 'إنهاء',
  'RESUME': 'استئناف',
  // reports
  'EARNINGS': 'الأرباح',
  'MONTH': 'الشهر',
  'PROJECT': 'المشروع',
  'TYPE': 'النوع',
  'BARS': 'أعمدة',
  'LINE': 'خط',
  'FIXED PRICE': 'سعر ثابت',
  'RETAINER': 'اتفاق شهري',
  'HOURLY': 'بالساعة',
  'OTHER': 'أخرى',
  'NO PROJECT': 'بدون مشروع',
  // v3.7
  'Ask me anything: create projects and tasks, edit invoices, record payments, start timers ...': 'اطلب أي شيء: إنشاء مشاريع ومهام، تعديل الفواتير، تسجيل الدفعات، تشغيل المؤقت ...',
  'APPLY': 'تنفيذ',
  'ASK MORE': 'اطلب المزيد',
  'TASK REMINDER': 'تذكير بمهمة',
  'SNOOZE FOR': 'غفوة لمدة',
  'SNOOZE': 'غفوة',
  'DISMISS': 'تجاهل',
  'OPEN PROJECT': 'فتح المشروع',
  '5 M': '٥ د',
  '10 M': '١٠ د',
  '30 M': '٣٠ د',
  '1 H': 'ساعة',
  'CV & PORTFOLIO': 'السيرة الذاتية وملف الأعمال',
  'CV / Resume': 'السيرة الذاتية',
  'Portfolio': 'ملف الأعمال',
  'Upload a PDF or a document': 'ارفع ملف PDF أو مستنداً',
  'SEND': 'إرسال',
  'SHARE': 'مشاركة',
  'Send them to a client, or attach them to a price offer.': 'أرسلها إلى عميل أو أرفقها بعرض سعر.',
  'ATTACH CV': 'إرفاق السيرة الذاتية',
  'ATTACH PORTFOLIO': 'إرفاق ملف الأعمال',
  'Upload your CV in Profile first': 'ارفع سيرتك الذاتية في الملف الشخصي أولاً',
  'Upload your portfolio in Profile first': 'ارفع ملف أعمالك في الملف الشخصي أولاً',
  'Colors': 'الألوان',
  'OPEN SABAAR': 'فتح صبار',
  'Reminders over other apps': 'التذكيرات فوق التطبيقات',
  'Allow "Appear on top" so reminders open the screen': 'فعّل «الظهور في الأعلى» لتفتح التذكيرات الشاشة',
  'Color theme of the whole app': 'نمط ألوان التطبيق كله',
  'Colors apply to the whole app': 'تُطبَّق الألوان على التطبيق كله',
  // mascot
  'Welcome back!': 'أهلاً بعودتك!',
  'Removed': 'تم الحذف',
  'Tap me to talk': 'اضغط عليّ لنتحدث',
  'Drag me anywhere': 'اسحبني إلى أي مكان',
  'Long-press to see me dance': 'اضغط مطولاً لأرقص',
  'Throw me across the screen!': 'ارمِني عبر الشاشة!',
  'Nice work!': 'عمل رائع!',
  'Payment received!': 'تم استلام الدفعة!',
  'New project!': 'مشروع جديد!',
  'New task added': 'تمت إضافة مهمة',
  'Whoa, I am dizzy!': 'آه، أنا أدور!',
  'Let us dance!': 'هيا نرقص!',
  'Good morning': 'صباح الخير',
  'Good afternoon': 'مساء الخير',
  'Good evening': 'مساء الخير',
  'Timer is running': 'المؤقت يعمل',
  'Some work is late': 'هناك أعمال متأخرة',
  'All done today!': 'أنجزت كل شيء اليوم!',
  'Time to rest': 'حان وقت الراحة',
  // weekdays
  'SAT': 'س',
  'SUN': 'ح',
  'MON': 'ن',
  'TUE': 'ث',
  'WED': 'ر',
  'THU': 'خ',
  'FRI': 'ج',
};

const Map<String, String> _arTemplates = {
  'APPLY ALL ({})': 'تنفيذ الكل ({})',
  'Late tasks: {}': 'مهام متأخرة: {}',
  'Tasks due today: {}': 'مهام اليوم: {}',
  'Late invoices: {}': 'فواتير متأخرة: {}',
  'Good morning {}': 'صباح الخير {}',
  'Good afternoon {}': 'مساء الخير {}',
  'Good evening {}': 'مساء الخير {}',
  '{} CLIENT': '{} عميل',
  'Hello {}': 'أهلاً {}',
  '{} / H': '{} / ساعة',
  'Transcription failed (HTTP {}).': 'فشل التحويل إلى نص (HTTP {}).',
  'Could not start the microphone ({}).': 'تعذر تشغيل الميكروفون ({}).',

  'Voice error: {}': 'خطأ صوتي: {}',
  'The assistant is not available right now ({}).': 'المساعد غير متاح الآن ({}).',

  'DISCOUNT: {}': 'خصم: {}',
  'TAX: {}': 'ضريبة: {}',
  'PAID: {}': 'المدفوع: {}',
  'BALANCE: {}': 'المتبقي: {}',
  'TAX {}%': 'ضريبة {}%',
  'No payments recorded in {}': 'لا توجد دفعات مسجلة في {}',
  'Received in {}  ·  Outstanding now': 'المستلم في {}  ·  المستحق الآن',
  '{} payments could not be converted yet (no exchange rates). Connect to the internet once.': 'تعذر تحويل {} دفعة بعد (لا توجد أسعار صرف). اتصل بالإنترنت مرة واحدة.',
  'The payment of {} will be removed from the invoice.': 'ستُحذف الدفعة بمبلغ {} من الفاتورة.',
  '{}  ·  balance {}': '{}  ·  المتبقي {}',
  'Amount in {}': 'المبلغ بـ {}',

  '{} CLIENTS': '{} عملاء',
  '{} BACKUP ON THIS PHONE': '{} نسخة على هذا الهاتف',
  '{} BACKUPS ON THIS PHONE': '{} نسخ على هذا الهاتف',
  '{} DAYS': '{} يوم',
  'KEPT FOR {} DAYS': 'تُحفظ {} يوماً',
  '{}  ·  {} DAYS LEFT': '{}  ·  متبقي {} يوم',
  '+ {} MORE': '+ {} أخرى',
  '{} OVERDUE TASK': '{} مهمة متأخرة',
  '{} OVERDUE TASKS': '{} مهام متأخرة',
  '{} OVERDUE INVOICE': '{} فاتورة متأخرة',
  '{} OVERDUE INVOICES': '{} فواتير متأخرة',
  'DUE {}': 'مستحقة {}',
  'TOTAL: {}': 'الإجمالي: {}',
  '{} / MONTH': '{} / شهرياً',
  'TOTAL\n{}': 'إجمالي\n{}',
  'TEL: {}': 'هاتف: {}',
  'Theme: {}': 'السمة: {}',
  '{}  ·  {} PROJECTS  ·  {} INVOICES  ·  {} KB': '{}  ·  {} مشاريع  ·  {} فواتير  ·  {} ك.ب',
  'Delete every project and invoice in "{}"': 'حذف كل المشاريع والفواتير في "{}"',
  'All projects, tasks and invoices in "{}" will be deleted for good.': 'سيتم حذف كل المشاريع والمهام والفواتير في "{}" نهائياً.',
  'All {} projects in the trash will be deleted for good.': 'سيتم حذف كل المشاريع ({}) الموجودة في المحذوفات نهائياً.',
  '"{}" moves to the Trash and is deleted for good after {} days.': 'سيُنقل "{}" إلى المحذوفات ويُحذف نهائياً بعد {} يوماً.',
  '"{}" with its tasks and invoices will be gone for good.': 'سيُحذف "{}" مع مهامه وفواتيره نهائياً.',
  'The project moves to the Trash and is deleted for good after {} days.': 'سيُنقل المشروع إلى المحذوفات ويُحذف نهائياً بعد {} يوماً.',
  'Deleted projects stay here for {} days, then they are removed automatically.': 'تبقى المشاريع المحذوفة هنا {} يوماً ثم تُزال تلقائياً.',
  'Invoice {} will be permanently deleted. This cannot be undone.': 'سيتم حذف الفاتورة {} نهائياً. لا يمكن التراجع عن هذا.',
  'Invoice {} will be permanently deleted. Its tasks go back to "not invoiced".': 'سيتم حذف الفاتورة {} نهائياً. ستعود مهامها إلى "غير مفوتَرة".',
  'This will permanently delete "{}" with all of its projects, tasks, notes and invoices. This cannot be undone.': 'سيتم حذف "{}" نهائياً مع كل مشاريعه ومهامه وملاحظاته وفواتيره. لا يمكن التراجع عن هذا.',
  'This will permanently remove "{}" from the project.': 'سيتم حذف "{}" نهائياً من المشروع.',
  'Projects of "{}" will stay but lose their client details.': 'ستبقى مشاريع "{}" لكنها ستفقد بيانات العميل.',
  'The backup from {} will be deleted.': 'سيتم حذف النسخة بتاريخ {}.',
};

/// Arabic number agreement: 1, 2, 3-10, 11+ take different forms.
String arCount(int n, String one, String two, String few, String many) {
  if (n == 1) return one;
  if (n == 2) return two;
  return n <= 10 ? '$n $few' : '$n $many';
}

/// Keeps a phone number left-to-right even inside Arabic (right-to-left) text.
String ltr(String s) => s.isEmpty ? s : '\u2066$s\u2069';
