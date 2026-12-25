import 'dart:async';
import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import '../doc_md.dart';
import '../extras.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../l10n.dart';

/// Full-screen editor of one section: a title, a formatting bar (bold, headings, bullets, numbering, indent)
/// and a body that shows its formatting while you type.
class SectionEditorPage extends StatefulWidget {
  final DocItem doc;
  final DocSection sec;
  const SectionEditorPage({super.key, required this.doc, required this.sec});
  @override
  State<SectionEditorPage> createState() => _SectionEditorPageState();
}

class _SectionEditorPageState extends State<SectionEditorPage> {
  late final AppState s;
  late final TextEditingController title = TextEditingController(text: widget.sec.title);
  late final MdController body = MdController(text: widget.sec.body);
  final focus = FocusNode();
  String _prev = '';
  Timer? _t;
  bool _deleted = false;
  // undo / redo: the last 5 states before the current one, saved when you pause typing or use the bar
  final List<TextEditingValue> _hist = [];
  int _hi = 0;
  bool _restoring = false;
  Timer? _snapT;

  void _snap() {
    _snapT?.cancel();
    final v = body.value;
    if (_hist.isNotEmpty && _hist[_hi].text == v.text) return;
    if (_hist.length > _hi + 1) _hist.removeRange(_hi + 1, _hist.length);
    _hist.add(v);
    if (_hist.length > 6) _hist.removeAt(0);
    _hi = _hist.length - 1;
    if (mounted) setState(() {});
  }

  void _go(int to) {
    _snap();
    if (to < 0 || to >= _hist.length) return;
    _hi = to;
    _restoring = true;
    final v = _hist[to];
    body.value = TextEditingValue(text: v.text, selection: TextSelection.collapsed(offset: v.text.length));
    _prev = body.text;
    _restoring = false;
    _sync();
    setState(() {});
  }

  @override
  void initState() {
    super.initState();
    s = context.read<AppState>();
    _prev = body.text;
    _hist.add(body.value);
    body.addListener(_onBody);
    title.addListener(_sync);
  }

  void _onBody() {
    if (_restoring) return;
    if (body.text != _prev) {
      _snapT?.cancel();
      _snapT = Timer(const Duration(milliseconds: 600), _snap);
      final before = _prev;
      _prev = body.text;
      Md.continueList(body, before);
      _prev = body.text;
      _sync();
    }
  }

  void _sync() {
    widget.sec.title = title.text.trim();
    widget.sec.body = body.text.trim();
    _t?.cancel();
    _t = Timer(const Duration(milliseconds: 700), () => s.touch());
  }

  @override
  void dispose() {
    _t?.cancel();
    _snapT?.cancel();
    body.removeListener(_onBody);
    title.removeListener(_sync);
    if (!_deleted) {
      widget.sec.title = title.text.trim();
      widget.sec.body = body.text.trim();
    }
    title.dispose();
    body.dispose();
    focus.dispose();
    WidgetsBinding.instance.addPostFrameCallback((_) => s.touch());
    super.dispose();
  }

  void _delete() {
    _deleted = true;
    widget.doc.sections.remove(widget.sec);
    Navigator.of(context).pop();
  }

  Widget _tb(Widget child, VoidCallback f, {String? tip}) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _snap();
          f();
          _snap();
          focus.requestFocus();
        },
        child: Container(
          width: 44,
          height: 40,
          margin: const EdgeInsets.only(right: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: kNeo ? C.card2 : const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(14)),
          child: child,
        ),
      );

  Widget _undo(IconData ic, bool on, VoidCallback f) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: on ? f : null,
        child: Container(
          width: 44,
          height: 40,
          margin: const EdgeInsets.only(right: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: on ? C.limeBright : (kNeo ? C.card2 : const Color(0xE6FFFFFF)), borderRadius: BorderRadius.circular(14)),
          child: Icon(ic, size: 21, color: on ? const Color(0xFF15161A) : C.muted.withOpacity(0.5)),
        ),
      );

  Widget _lbl(String t) => Text(t, style: inter(13, w: FontWeight.w800, color: C.ink));

  @override
  Widget build(BuildContext context) {
    final ar = widget.doc.lang == 'ar';
    final dir = ar ? TextDirection.rtl : TextDirection.ltr;
    final ic = C.ink;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: AppBackground(
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 10),
              child: Row(children: [
                SquareBtn(bg: C.cream, onTap: () => Navigator.of(context).maybePop(), child: Icon(Icons.arrow_back_rounded, size: 20, color: kNeo ? const Color(0xFF15161A) : C.navy)),
                const SizedBox(width: 12),
                Expanded(child: Text('EDIT SECTION', style: kNeo ? inter(22, w: FontWeight.w300) : inter(16, w: FontWeight.w800))),
                SquareBtn(bg: C.cream, onTap: _delete, child: Icon(Icons.delete_outline_rounded, size: 20, color: C.red)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
              child: Directionality(textDirection: dir, child: TField(controller: title, hint: 'Section title', clearOnFocus: false)),
            ),
            Expanded(
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                decoration: kNeo ? BoxDecoration(color: C.card2, borderRadius: BorderRadius.circular(26)) : BoxDecoration(color: const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(22)),
                child: Directionality(
                  textDirection: dir,
                  child: TextField(
                    controller: body,
                    focusNode: focus,
                    expands: true,
                    maxLines: null,
                    minLines: null,
                    textAlignVertical: TextAlignVertical.top,
                    keyboardType: TextInputType.multiline,
                    cursorColor: C.fg,
                    onTapOutside: (_) {},
                    style: inter(14, color: C.ink, h: 1.5),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: tr('Write here. Use the bar below for bold, headings and lists.'),
                      hintStyle: inter(13, color: C.muted),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ),
            ),
            SizedBox(
              height: 46,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(18, 0, 12, 0),
                children: [
                  _undo(Icons.undo_rounded, _hi > 0, () => _go(_hi - 1)),
                  _undo(Icons.redo_rounded, _hi < _hist.length - 1, () => _go(_hi + 1)),
                  _tb(Icon(Icons.format_bold_rounded, size: 22, color: ic), () => Md.bold(body)),
                  _tb(_lbl('H1'), () => Md.block(body, 'h1')),
                  _tb(_lbl('H2'), () => Md.block(body, 'h2')),
                  _tb(Icon(Icons.format_list_bulleted_rounded, size: 22, color: ic), () => Md.block(body, 'bullet')),
                  _tb(Icon(Icons.format_list_numbered_rounded, size: 22, color: ic), () => Md.block(body, 'num')),
                  _tb(Icon(Icons.format_indent_increase_rounded, size: 22, color: ic), () => Md.indent(body, true)),
                  _tb(Icon(Icons.format_indent_decrease_rounded, size: 22, color: ic), () => Md.indent(body, false)),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
  }
}
