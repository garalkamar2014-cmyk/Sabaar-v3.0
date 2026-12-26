import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart' hide Text;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'l10n.dart';
import 'models.dart';
import 'theme.dart';

String _e(String s) => const HtmlEscape().convert(s);

/// A single self-contained web page showing a project's progress and invoices.
/// The client opens it from WhatsApp or email, no server and no account needed.
String buildPortalHtml(AppState s, Project p, {required bool ar, bool live = false}) {
  final me = s.profile;
  final done = p.tasks.where((t) => t.done).length;
  final total = p.tasks.length;
  final pct = total == 0 ? 0 : (done * 100 / total).round();
  String d(DateTime x) => '${x.day}/${x.month}/${x.year}';
  final b = StringBuffer();
  b.write('<!DOCTYPE html><html lang="${ar ? 'ar' : 'en'}" dir="${ar ? 'rtl' : 'ltr'}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">${live ? '<meta http-equiv="refresh" content="60">' : ''}<title>${_e(p.name)}</title><style>');
  b.write('body{margin:0;background:#EDEDED;font-family:system-ui,-apple-system,"Segoe UI",Tahoma,sans-serif;color:#2B2B2B}.w{max-width:520px;margin:0 auto;padding:18px}.h{background:#1D2A4A;color:#fff;border-radius:26px;padding:22px}.h small{color:#D8E4A8;letter-spacing:.08em}.h h1{margin:6px 0 4px;font-size:24px}.bar{background:rgba(255,255,255,.18);border-radius:99px;height:10px;margin-top:16px;overflow:hidden}.bar i{display:block;height:100%;background:#A6C93B;width:$pct%}.c{background:#fff;border-radius:22px;padding:16px 18px;margin-top:14px}.c h2{margin:0 0 10px;font-size:12px;letter-spacing:.1em;color:#1D2A4A}.r{display:flex;justify-content:space-between;gap:10px;padding:8px 0;border-top:1px solid #eee;font-size:14px}.r:first-of-type{border-top:0}.p{font-size:10px;font-weight:700;border-radius:99px;padding:3px 10px;background:#E6EFC4}.p.o{background:#F7E3B0}.f{text-align:center;color:#7C8590;font-size:11px;margin:18px 0}');
  b.write('</style></head><body><div class="w"><div class="h"><small>${_e(ar ? 'صفحة العميل' : 'CLIENT PAGE')}${p.clientObj == null ? '' : ' · ${_e(p.clientObj!.name)}'}</small><h1>${_e(p.name)}</h1><div>${_e(ar ? 'التسليم' : 'Due')}: ${d(p.due)} · $pct%</div><div class="bar"><i></i></div></div>');
  b.write('<div class="c"><h2>${_e(ar ? 'المهام' : 'TASKS')} ($done/$total)</h2>');
  for (final t in p.tasks) {
    b.write('<div class="r"><span>${t.done ? '✓ ' : '○ '}${_e(t.name)}</span><span class="p${t.done ? '' : ' o'}">${t.done ? _e(ar ? 'تم' : 'DONE') : d(t.due)}</span></div>');
  }
  if (p.tasks.isEmpty) b.write('<div class="r">—</div>');
  b.write('</div>');
  final inv = s.invoicesOf(p.id).where((i) => !i.quote).toList();
  if (inv.isNotEmpty) {
    b.write('<div class="c"><h2>${_e(ar ? 'الفواتير' : 'INVOICES')}</h2>');
    for (final i in inv) {
      final st = i.paid ? (ar ? 'مدفوعة' : 'PAID') : (i.partial ? (ar ? 'جزئي' : 'PARTIAL') : (ar ? 'مستحقة' : 'DUE'));
      b.write('<div class="r"><span>${_e(i.code)} · ${money(i.total)} ${_e(i.cur)}<br><small style="color:#7C8590">${_e(ar ? 'المتبقي' : 'Balance')}: ${money(i.balance)} ${_e(i.cur)} · ${d(i.due)}</small></span><span class="p${i.paid ? '' : ' o'}">$st</span></div>');
    }
    b.write('</div>');
    if (me.payInfo.trim().isNotEmpty) b.write('<div class="c"><h2>${_e(ar ? 'بيانات الدفع' : 'PAYMENT DETAILS')}</h2><div style="white-space:pre-line;font-size:13px">${_e(me.payInfo)}</div></div>');
  }
  final qts = s.invoicesOf(p.id).where((i) => i.quote).toList();
  if (qts.isNotEmpty) {
    b.write('<div class="c"><h2>${_e(ar ? 'عروض الأسعار' : 'QUOTES')}</h2>');
    for (final i in qts) {
      b.write('<div class="r"><span>${_e(i.code)}<br><small style="color:#7C8590">${d(i.due)}</small></span><span class="p">${money(i.total)} ${_e(i.cur)}</span></div>');
    }
    b.write('</div>');
  }
  if (p.links.any((l) => !l.file)) {
    b.write('<div class="c"><h2>${_e(ar ? 'روابط' : 'LINKS')}</h2>');
    for (final l in p.links.where((l) => !l.file)) {
      final u = l.url.startsWith('http') ? l.url : 'https://${l.url}';
      b.write('<div class="r"><a href="${_e(u)}">${_e(l.name)}</a></div>');
    }
    b.write('</div>');
  }
  b.write('<div class="f">${_e([me.name, me.phone, me.email].where((x) => x.trim().isNotEmpty).join(' · '))}<br>${_e(ar ? 'آخر تحديث' : 'Updated')} ${d(DateTime.now())}${live ? ' · ${_e(ar ? 'تُحدَّث الصفحة تلقائياً' : 'This page updates by itself')}' : ''}</div></div></body></html>');
  return b.toString();
}

Future<void> shareClientPortal(BuildContext context, Project p) async {
  final s = context.read<AppState>();
  try {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/${p.name.replaceAll(RegExp(r'[^\w]+'), '_')}_status.html');
    await f.writeAsString(buildPortalHtml(s, p, ar: kLang == 'ar'));
    await Share.shareXFiles([XFile(f.path, mimeType: 'text/html')], subject: p.name);
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not create the page ($e)')));
  }
}
