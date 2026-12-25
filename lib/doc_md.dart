import 'package:flutter/material.dart';
import 'extras.dart';
import 'theme.dart' show C, inter;

/// One line of a section body. Bodies are plain text with a light markup that is easy to type and survives backups:
/// "# " big heading, "## " small heading, "- " bullet, "1. " numbered item (numbers are renumbered when shown),
/// two leading spaces = one level deeper, **bold** inside a line.
class MdLine {
  final int type; // 0 paragraph, 1 heading, 2 sub-heading, 3 bullet, 4 numbered
  final int n;
  final int lvl;
  final String text;
  const MdLine(this.type, this.n, this.lvl, this.text);
}

class Md {
  static final _num = RegExp(r'^([0-9٠-٩]{1,3})[.)]\s+(.*)$');
  static final _listPre = RegExp(r'^(\s*(?:[-*•]|[0-9٠-٩]{1,3}[.)]) )(.*)$');

  static List<MdLine> parse(String body) {
    final out = <MdLine>[];
    var counter = 0;
    for (final raw in body.split('\n')) {
      if (raw.trim().isEmpty) continue;
      final lead = raw.length - raw.trimLeft().length;
      final l = raw.trim();
      final lvl = lead >= 2 ? 1 : 0;
      var type = 0;
      var text = l;
      var n = 0;
      if (l.startsWith('### ')) {
        type = 2;
        text = l.substring(4);
      } else if (l.startsWith('## ')) {
        type = 2;
        text = l.substring(3);
      } else if (l.startsWith('# ')) {
        type = 1;
        text = l.substring(2);
      } else if (l.startsWith('- ') || l.startsWith('* ') || l.startsWith('• ')) {
        type = 3;
        text = l.substring(2).trim();
      } else {
        final m = _num.firstMatch(l);
        if (m != null) {
          type = 4;
          text = m.group(2)!;
        }
      }
      if (type == 4) {
        counter++;
        n = counter;
      } else if (!(type == 3 && lvl == 1)) {
        counter = 0;
      }
      out.add(MdLine(type, n, lvl, text));
    }
    return out;
  }

  /// **bold** runs of a line as spans
  static List<InlineSpan> inline(String t, TextStyle base, TextStyle bold) {
    final parts = t.split('**');
    return [
      for (int i = 0; i < parts.length; i++)
        if (parts[i].isNotEmpty) TextSpan(text: parts[i], style: i.isOdd ? bold : base),
    ];
  }

  // ───────────── editor helpers (work on the text controller and its selection)

  static void bold(TextEditingController c) {
    final sel = c.selection;
    final t = c.text;
    if (!sel.isValid) return;
    final a = sel.start, b = sel.end;
    if (a == b) {
      c.value = TextEditingValue(text: t.replaceRange(a, a, '****'), selection: TextSelection.collapsed(offset: a + 2));
      return;
    }
    if (a >= 2 && b + 2 <= t.length && t.substring(a - 2, a) == '**' && t.substring(b, b + 2) == '**') {
      final nt = t.replaceRange(b, b + 2, '').replaceRange(a - 2, a, '');
      c.value = TextEditingValue(text: nt, selection: TextSelection(baseOffset: a - 2, extentOffset: b - 2));
      return;
    }
    final inner = t.substring(a, b);
    c.value = TextEditingValue(text: t.replaceRange(a, b, '**$inner**'), selection: TextSelection(baseOffset: a + 2, extentOffset: b + 2));
  }

  static void _lines(TextEditingController c, String Function(String line, int i) f) {
    final t = c.text;
    final sel = c.selection;
    final a = sel.isValid ? sel.start : t.length;
    final b = sel.isValid ? sel.end : a;
    final ls = a == 0 ? 0 : t.lastIndexOf('\n', a - 1) + 1;
    var le = t.indexOf('\n', b);
    if (le < 0) le = t.length;
    final seg = t.substring(ls, le).split('\n');
    final out = [for (int i = 0; i < seg.length; i++) f(seg[i], i)].join('\n');
    c.value = TextEditingValue(
      text: t.replaceRange(ls, le, out),
      selection: sel.isCollapsed ? TextSelection.collapsed(offset: ls + out.length) : TextSelection(baseOffset: ls, extentOffset: ls + out.length),
    );
  }

  static final _prefix = RegExp(r'^(#{1,3} |[-*•] |[0-9٠-٩]{1,3}[.)] )');

  static String kindOf(String l) {
    final s = l.trimLeft();
    if (s.startsWith('## ') || s.startsWith('### ')) return 'h2';
    if (s.startsWith('# ')) return 'h1';
    if (s.startsWith('- ') || s.startsWith('* ') || s.startsWith('• ')) return 'bullet';
    if (RegExp(r'^[0-9٠-٩]{1,3}[.)] ').hasMatch(s)) return 'num';
    return 'p';
  }

  /// toggles a heading / bullet / numbered prefix on the selected lines
  static void block(TextEditingController c, String kind) {
    _lines(c, (l, i) {
      final lead = l.substring(0, l.length - l.trimLeft().length);
      final body = l.trimLeft().replaceFirst(_prefix, '');
      if (kindOf(l) == kind) return body;
      switch (kind) {
        case 'h1':
          return '# $body';
        case 'h2':
          return '## $body';
        case 'bullet':
          return '$lead- $body';
        default:
          return '$lead${i + 1}. $body';
      }
    });
  }

  static void indent(TextEditingController c, bool more) {
    _lines(c, (l, i) {
      if (more) return '  $l';
      if (l.startsWith('  ')) return l.substring(2);
      return l.trimLeft();
    });
  }

  /// after Enter on a list line: continue the list (or end it when the line was empty)
  static void continueList(TextEditingController c, String prev) {
    final t = c.text;
    final sel = c.selection;
    if (!sel.isValid || !sel.isCollapsed || t.length != prev.length + 1 || sel.start < 1 || t[sel.start - 1] != '\n') return;
    final ls = sel.start - 2 < 0 ? 0 : t.lastIndexOf('\n', sel.start - 2) + 1;
    final line = t.substring(ls, sel.start - 1);
    final m = RegExp(r'^(\s*)(?:([-*•])|([0-9]{1,3})[.)]) (.*)$').firstMatch(line);
    if (m == null) return;
    final lead = m.group(1)!;
    if (m.group(4)!.trim().isEmpty) {
      c.value = TextEditingValue(text: t.replaceRange(ls, sel.start, ''), selection: TextSelection.collapsed(offset: ls));
      return;
    }
    final mark = m.group(2) != null ? '- ' : '${int.parse(m.group(3)!) + 1}. ';
    final ins = '$lead$mark';
    c.value = TextEditingValue(text: t.replaceRange(sel.start, sel.start, ins), selection: TextSelection.collapsed(offset: sel.start + ins.length));
  }
}

/// A text controller that shows the markup as it will look: headings larger, bold in bold, list marks coloured.
class MdController extends TextEditingController {
  MdController({super.text});

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final base = style ?? const TextStyle();
    final fs = base.fontSize ?? 14;
    final dim = (base.color ?? C.ink).withOpacity(0.32);
    final lines = text.split('\n');
    final spans = <InlineSpan>[];
    for (int i = 0; i < lines.length; i++) {
      final l = lines[i];
      var type = 0;
      var pre = '';
      var body = l;
      final h = RegExp(r'^(#{1,3} )(.*)$').firstMatch(l);
      if (h != null) {
        type = h.group(1)!.length == 2 ? 1 : 2;
        pre = h.group(1)!;
        body = h.group(2)!;
      } else {
        final b = RegExp(r'^(\s*(?:[-*•]|[0-9٠-٩]{1,3}[.)]) )(.*)$').firstMatch(l);
        if (b != null) {
          type = 3;
          pre = b.group(1)!;
          body = b.group(2)!;
        }
      }
      final ls = type == 1
          ? base.copyWith(fontSize: fs * 1.4, fontWeight: FontWeight.w800)
          : (type == 2 ? base.copyWith(fontSize: fs * 1.18, fontWeight: FontWeight.w700) : base);
      if (pre.isNotEmpty) spans.add(TextSpan(text: pre, style: ls.copyWith(color: type == 3 ? C.limeInk : dim, fontWeight: FontWeight.w800)));
      final parts = body.split('**');
      for (int j = 0; j < parts.length; j++) {
        if (j > 0) spans.add(TextSpan(text: '**', style: ls.copyWith(color: dim)));
        if (parts[j].isNotEmpty) spans.add(TextSpan(text: parts[j], style: j.isOdd ? ls.copyWith(fontWeight: FontWeight.w800) : ls));
      }
      if (i < lines.length - 1) spans.add(TextSpan(text: '\n', style: base));
    }
    return TextSpan(style: base, children: spans);
  }
}

/// A short read-only look at a section body (used in the section cards).
class MdPreview extends StatelessWidget {
  final String body;
  final bool rtl;
  final int maxLines;
  final TextStyle style;
  const MdPreview({super.key, required this.body, required this.rtl, required this.style, this.maxLines = 7});

  @override
  Widget build(BuildContext context) {
    final bold = style.copyWith(fontWeight: FontWeight.w800);
    final spans = <InlineSpan>[];
    final ls = Md.parse(body);
    for (int i = 0; i < ls.length; i++) {
      final l = ls[i];
      final ind = l.lvl == 1 ? '      ' : '';
      if (l.type == 3) spans.add(TextSpan(text: '$ind•  ', style: bold));
      if (l.type == 4) spans.add(TextSpan(text: rtl ? '$ind\u2066${l.n}.\u2069  ' : '$ind${l.n}.  ', style: bold));
      if (l.type == 1 || l.type == 2) {
        spans.add(TextSpan(text: l.text.replaceAll('**', ''), style: style.copyWith(fontWeight: FontWeight.w800, fontSize: (style.fontSize ?? 12.5) * (l.type == 1 ? 1.12 : 1.04))));
      } else {
        spans.addAll(Md.inline(l.text, style, bold));
      }
      if (i < ls.length - 1) spans.add(TextSpan(text: '\n', style: style));
    }
    return RichText(
      text: TextSpan(style: style, children: spans),
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
    );
  }
}

/// Turns a whole proposal or contract pasted as plain text into a title and sections:
/// numbered headings become sections, short labels become sub-headings, lists and numbering are kept,
/// "label: value" lines get a bold label. The wording itself is never changed.
class DocImport {
  static bool looksArabic(String t) {
    final a = RegExp(r'[\u0600-\u06FF]').allMatches(t).length;
    final l = RegExp(r'[A-Za-z]').allMatches(t).length;
    return a >= l;
  }

  static String _digits(String s) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    final b = StringBuffer();
    for (final r in s.runes) {
      final ch = String.fromCharCode(r);
      final i = ar.indexOf(ch);
      b.write(i >= 0 ? '$i' : ch);
    }
    return b.toString();
  }

  static final _sep = RegExp(r'^[-_*=–—]{3,}$');
  static final _numHead = RegExp(r'^([0-9٠-٩]{1,2})\s*[.)\-–]\s+(.{2,})$');
  static final _listItem = RegExp(r'^\s*(?:[-*•–]|[0-9٠-٩]{1,3}[.)])\s+');
  static final _ord = RegExp(r'^(المرحلة|مرحلة|اولا|ثانيا|ثالثا|رابعا|خامسا|سادسا|سابعا|Phase|Step|Stage|Part)(?=[\s:|\-–.]|$)');
  static String _norm(String s) => s.replaceAll(RegExp(r'[\u064B-\u0652]'), '').replaceAll(RegExp(r'[أإآ]'), 'ا');
  static final _endPunct = RegExp(r'[.،,؟?!؛;]$');

  static bool _isSep(String s) => _sep.hasMatch(s);

  static ({String title, List<DocSection> sections}) parse(String raw, {required bool ar}) {
    final lines = raw.replaceAll('\r', '').split('\n').map((e) => e.trimRight()).toList();
    final n = lines.length;
    final t = [for (final l in lines) l.trim()];
    bool blankAt(int i) => i < 0 || i >= n || t[i].isEmpty || _isSep(t[i]);

    // 1) section headings: "1. Title" alone on a line, numbers running 1, 2, 3…
    final heads = <int, String>{};
    var expected = 1;
    for (int i = 0; i < n; i++) {
      final m = _numHead.firstMatch(t[i]);
      if (m == null) continue;
      if (!(blankAt(i - 1) && blankAt(i + 1))) continue;
      final txt = m.group(2)!;
      if (txt.length > 80) continue;
      final no = int.tryParse(_digits(m.group(1)!)) ?? -1;
      if (no != expected) continue;
      expected = no + 1;
      heads[i] = txt.replaceAll(RegExp(r'[:：]\s*$'), '').trim();
    }
    // 2) otherwise "# Title" lines, then short stand-alone lines
    if (heads.length < 2) {
      heads.clear();
      for (int i = 0; i < n; i++) {
        final m = RegExp(r'^#{1,2}\s+(.+)$').firstMatch(t[i]);
        if (m != null) heads[i] = m.group(1)!.trim();
      }
    }
    if (heads.length < 2) {
      heads.clear();
      var first = true;
      for (int i = 0; i < n; i++) {
        if (t[i].isEmpty || _isSep(t[i])) continue;
        if (first) {
          first = false;
          continue;
        }
        if (t[i].length <= 45 && !_endPunct.hasMatch(t[i]) && !_listItem.hasMatch(t[i]) && blankAt(i - 1) && !blankAt(i + 1)) heads[i] = t[i].replaceAll(RegExp(r'[:：]\s*$'), '');
      }
    }

    // title = first line (unless that is itself a heading)
    var f = 0;
    while (f < n && (t[f].isEmpty || _isSep(t[f]))) {
      f++;
    }
    var title = '';
    var start = 0;
    if (f < n && !heads.containsKey(f)) {
      title = t[f].replaceFirst(RegExp(r'^#+\s*'), '');
      start = f + 1;
    }

    final order = heads.keys.toList()..sort();
    final sections = <DocSection>[];

    void addPieces(String? head, List<int> idx) {
      // split a block at "---" when a short title line follows it and more text comes after
      var curTitle = head;
      var cur = <int>[];
      void flush() {
        final body = _body(cur, lines, t, ar);
        if (body.trim().isNotEmpty || (curTitle ?? '').isNotEmpty) {
          sections.add(DocSection(curTitle ?? (ar ? 'بيانات المستند' : 'Document details'), body));
        }
      }

      for (int k = 0; k < idx.length; k++) {
        final i = idx[k];
        if (_isSep(t[i])) {
          var j = k + 1;
          while (j < idx.length && t[idx[j]].isEmpty) {
            j++;
          }
          if (j < idx.length - 1 && t[idx[j]].length <= 40 && !_endPunct.hasMatch(t[idx[j]]) && !_listItem.hasMatch(t[idx[j]])) {
            flush();
            curTitle = t[idx[j]].replaceAll(RegExp(r'[:：]\s*$'), '');
            cur = [];
            k = j;
            continue;
          }
          continue;
        }
        cur.add(i);
      }
      flush();
    }

    final firstHead = order.isEmpty ? n : order.first;
    addPieces(null, [for (int i = start; i < firstHead; i++) i]);
    for (int h = 0; h < order.length; h++) {
      final end = h + 1 < order.length ? order[h + 1] : n;
      addPieces(heads[order[h]], [for (int i = order[h] + 1; i < end; i++) i]);
    }
    if (title.isEmpty) title = sections.isNotEmpty ? sections.first.title : (ar ? 'مستند' : 'Document');
    return (title: title, sections: sections);
  }

  static String _body(List<int> idx, List<String> raw, List<String> t, bool ar) {
    final ls = [for (final i in idx) raw[i]];
    final tt = [for (final i in idx) t[i]];
    String? nextText(int k) {
      for (int j = k + 1; j < tt.length; j++) {
        if (tt[j].isNotEmpty && !_isSep(tt[j])) return tt[j];
      }
      return null;
    }

    final out = <String>[];
    for (int k = 0; k < tt.length; k++) {
      final s = tt[k];
      if (s.isEmpty || _isSep(s)) continue;
      final lead = ls[k].length - ls[k].trimLeft().length;
      final nx = nextText(k);
      final bulletNext = nx != null && _listItem.hasMatch(nx);
      final blankBefore = k == 0 || tt[k - 1].isEmpty;
      final sub = lead >= 2 ? '  ' : '';
      if (RegExp(r'^[-*•–]\s+').hasMatch(s)) {
        out.add('$sub- ${s.replaceFirst(RegExp(r'^[-*•–]\s+'), '')}');
        continue;
      }
      final nm = RegExp(r'^([0-9٠-٩]{1,3})[.)]\s+(.*)$').firstMatch(s);
      if (nm != null) {
        out.add('$sub${_digits(nm.group(1)!)}. ${nm.group(2)}');
        continue;
      }
      if (s.startsWith('#')) {
        out.add(s);
        continue;
      }
      final colon = s.endsWith(':') || s.endsWith('：');
      if (_ord.hasMatch(_norm(s)) && s.length <= 70 && !_endPunct.hasMatch(s)) {
        out.add('## ${s.replaceAll(RegExp(r'[:：]\s*$'), '')}');
      } else if (colon && s.length <= 50 && bulletNext) {
        out.add('**$s**');
      } else if (s.length <= 45 && !_endPunct.hasMatch(s) && !colon && blankBefore && bulletNext) {
        out.add('## $s');
      } else {
        final m = RegExp(r'^([^:：\n]{2,28})[:：]\s*(\S.*)$').firstMatch(s);
        if (m != null && m.group(1)!.trim().split(RegExp(r'\s+')).length <= 4 && !m.group(2)!.startsWith('//') && !s.contains('**')) {
          out.add('**${m.group(1)!.trim()}:** ${m.group(2)}');
        } else {
          out.add(s);
        }
      }
    }
    return out.join('\n');
  }
}
