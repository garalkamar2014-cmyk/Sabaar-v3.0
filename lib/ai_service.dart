import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'package:http/http.dart' as http;
import 'ai_actions.dart';
import 'models.dart';
import 'theme.dart' show kCurrencies, kCurrency;

class AiPlan {
  String project;
  String client;
  bool existing;
  List<PlannedTask> tasks;
  AiPlan(this.project, this.client, this.existing, this.tasks);
}

class AiException implements Exception {
  final String message;
  AiException(this.message);
  @override
  String toString() => message;
}

/// Turns a dictated sentence (Arabic dialects or English) into a project with tasks,
/// using a free Groq-hosted model. The user's own API key is sent only to Groq.
class AiService {
  // Groq retired llama-3.3-70b-versatile in Aug 2026; these are the recommended replacements.
  static const _attempts = <({String model, bool effort})>[
    (model: 'openai/gpt-oss-120b', effort: true),
    (model: 'openai/gpt-oss-120b', effort: false),
    (model: 'openai/gpt-oss-20b', effort: false),
  ];

  /// Speech to text with Whisper on Groq. Understands Arabic dialects and mixed Arabic / English.
  static Future<String> transcribe(String path, AppState s) async {
    final key = s.groqKey.trim();
    if (key.isEmpty) throw AiException('Add your Groq key in Settings first.');
    if (!await File(path).exists()) throw AiException('No audio was recorded.');
    final lang = s.voiceLocale.startsWith('ar') ? 'ar' : (s.voiceLocale == 'en-US' ? 'en' : null);
    for (int attempt = 0;; attempt++) {
      try {
        return await _transcribeOnce(path, s, key, lang);
      } on AiException {
        rethrow;
      } catch (_) {
        if (attempt >= 1) throw AiException('Could not reach the voice service. Check your internet and try again.');
        await Future.delayed(const Duration(milliseconds: 700));
      }
    }
  }

  static Future<String> _transcribeOnce(String path, AppState s, String key, String? lang) async {
    // names of the user's own projects and clients help Whisper spell them correctly
    final names = <String>{
      for (final p in s.projects.take(25)) p.name,
      for (final c in s.clients.take(25)) c.name,
    }.where((e) => e.trim().isNotEmpty && e.length < 40).take(30).join('، ');
    final req = http.MultipartRequest('POST', Uri.parse('https://api.groq.com/openai/v1/audio/transcriptions'))
      ..headers['Authorization'] = 'Bearer $key'
      ..fields['model'] = 'whisper-large-v3'
      ..fields['temperature'] = '0'
      ..fields['response_format'] = 'json'
      ..fields['prompt'] = (lang == 'en' ? 'New project, task, logo design, invoice, proposal, contract, revision, expense, prices and dates.' : 'مشروع جديد، مهمة، تصميم شعار، هوية بصرية، فاتورة، عرض سعر، عقد، تعديلات، مصروفات، جنيه، ريال، دولار، بكرة، الأسبوع الجاي.') + (names.isEmpty ? '' : ' $names.');
    if (lang != null) req.fields['language'] = lang;
    req.files.add(await http.MultipartFile.fromPath('file', path));
    try {
      final res = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 60)));
      if (res.statusCode == 401) throw AiException('The Groq key was rejected. Check it in Settings.');
      if (res.statusCode == 429) throw AiException('Too many requests. Wait a minute and try again.');
      if (res.statusCode != 200) throw AiException('Transcription failed (HTTP ${res.statusCode}).');
      final text = (jsonDecode(utf8.decode(res.bodyBytes))['text'] ?? '').toString().trim();
      if (text.isEmpty) throw AiException('I did not hear anything. Try again, a little closer to the microphone.');
      return text;
    } on TimeoutException {
      throw AiException('The request timed out.');
    }
  }

  static Future<AiPlan> plan(String text, AppState s) async {
    final key = s.groqKey.trim();
    if (key.isEmpty) throw AiException('Add your Groq key in Settings first.');
    final now = DateTime.now();
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    String d(DateTime x) => '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
    final known = s.projects.take(40).map((p) => '${p.name}${p.client.isEmpty ? '' : ' (client: ${p.client})'}').join('; ');
    final clients = s.clients.take(40).map((c) => c.name).join('; ');

    final system = '''You turn a freelancer's dictated sentence into a project with tasks. The speaker uses Arabic (Egyptian, Gulf or other dialects) or English, often mixed.
Today is ${d(now)} (${days[now.weekday - 1]}). The workspace currency is $kCurrency.
Known projects: ${known.isEmpty ? 'none' : known}
Known clients: ${clients.isEmpty ? 'none' : clients}
Reply with ONLY one JSON object, no other text:
{"project":{"name":"","client":"","existing":false},"tasks":[{"name":"","due":null,"price":null,"currency":null,"priority":"medium"}]}
Rules:
- project.name: the project mentioned. If the speaker adds tasks to one of the known projects, copy its exact name and set existing true. If no project is mentioned use "".
- project.client: the client name if mentioned (copy a known client's exact spelling when it is the same person), else "".
- tasks: one entry per task, names short and clear, in the language the speaker used. Do not invent tasks.
- due: YYYY-MM-DD or null. Resolve relative dates (tomorrow, بكرة, بعد بكرة, الأربعاء الجاي, next week, آخر الشهر) from today.
- price: a plain number or null. currency: one of ${kCurrencies.join(', ')} or null (جنيه=EGP, ريال=SAR, درهم=AED, دينار كويتي=KWD, ريال قطري=QAR, دولار=USD, يورو=EUR, جنيه إسترليني=GBP). If a price has no currency, use null.
- priority: "high" if urgent (مستعجل, ضروري, urgent, ASAP), "low" if the speaker says it is not important, otherwise "medium".
- Write Arabic digits as normal digits in numbers.''';

    String? lastError;
    for (final a in _attempts) {
      try {
        final body = <String, dynamic>{
          'model': a.model,
          'temperature': 0.1,
          'max_completion_tokens': 2500,
          'messages': [
            {'role': 'system', 'content': system},
            {'role': 'user', 'content': text},
          ],
          if (a.effort) 'reasoning_effort': 'low',
        };
        final res = await http
            .post(
              Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
              headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json; charset=utf-8'},
              body: jsonEncode(body),
            )
            .timeout(const Duration(seconds: 40));
        final raw = utf8.decode(res.bodyBytes);
        if (res.statusCode == 401) throw AiException('The Groq key was rejected. Check it in Settings.');
        if (res.statusCode == 429) throw AiException('Too many requests. Wait a minute and try again.');
        if (res.statusCode != 200) {
          lastError = 'HTTP ${res.statusCode}';
          continue; // try the next model / without the extra option
        }
        final content = ((jsonDecode(raw)['choices'] as List).first['message']['content'] ?? '') as String;
        return _parse(content);
      } on AiException {
        rethrow;
      } on TimeoutException {
        lastError = 'The request timed out.';
      } catch (e) {
        lastError = 'Could not read the answer.';
      }
    }
    throw AiException(lastError == null ? 'Something went wrong.' : 'The assistant is not available right now ($lastError).');
  }

  /// The assistant: understands a spoken or typed request about anything in the app
  /// (projects, tasks, invoices, quotes, payments, clients, timers, settings), possibly several at once.
  static Future<AiCommand> command(String text, AppState s) async {
    final key = s.groqKey.trim();
    if (key.isEmpty) throw AiException('Add your Groq key in Settings first.');
    final now = DateTime.now();
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    String d(DateTime x) => '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';

    // a compact picture of the workspace so the assistant can refer to real names
    final ctx = StringBuffer();
    var taskCount = 0;
    for (final p in s.projects.take(40)) {
      final bill = [
        if (p.retOn) 'retainer ${p.retAmount} ${p.retCurrency}',
        if (p.hrOn) 'hourly ${p.hrRate} ${p.hrCurrency}',
      ].join(', ');
      ctx.writeln('PROJECT "${p.name}"${p.client.isEmpty ? '' : ' client "${p.client}"'} status ${p.status.name} due ${d(p.due)}${bill.isEmpty ? '' : ' ($bill)'}');
      for (final t in p.tasks.take(30)) {
        if (taskCount++ > 260) break;
        ctx.writeln('  TASK "${t.name}" due ${d(t.due)}${t.done ? ' DONE' : ''}${t.price > 0 ? ' price ${t.price} ${t.cur}' : ''}${t.invoiced ? ' invoiced' : ''}${t.running ? ' TIMER RUNNING' : ''}');
      }
    }
    for (final i in s.allInvoices.where((i) => i.spaceId == s.currentSpace).toList().reversed.take(40)) {
      final pr = s.project(i.projectId);
      ctx.writeln('${i.quote ? 'QUOTE' : 'INVOICE'} ${i.code} project "${pr?.name ?? ''}" total ${i.total} ${i.cur} ${i.quote ? '' : (i.paid ? 'PAID' : 'balance ${i.balance} due ${d(i.due)}${i.overdueOn(s.today) ? ' OVERDUE' : ''}')} lines: ${i.lines.take(8).map((l) => '"${l.name}" ${l.qty}x${l.rate}').join('; ')}');
    }
    for (final p in s.projects.take(40)) {
      for (final d in s.docsOf(p.id)) {
        ctx.writeln('DOCUMENT ${d.kind} "${d.title}" project "${p.name}" lang ${d.lang} sections: ${d.sections.map((x) => x.title).join(' | ')}');
      }
      if (p.revAllowed > 0 || p.revUsed > 0) ctx.writeln('REVISIONS "${p.name}" ${p.revUsed}/${p.revAllowed}');
    }
    for (final c in s.clients.take(40)) {
      ctx.writeln('CLIENT "${c.name}"${c.email.isEmpty ? '' : ' ${c.email}'}${c.phone.isEmpty ? '' : ' ${c.phone}'}');
    }

    final system = '''You are the personal assistant inside a freelancer's project, task and invoice app. The user speaks or types in Arabic (Egyptian, Gulf or other dialects) or English, often mixed. You control the app by returning actions. You can do several actions in one answer, for several projects at once.
Today is ${d(now)} (${days[now.weekday - 1]}). Workspace currency: $kCurrency. Currencies: ${kCurrencies.join(', ')} (جنيه=EGP, ريال سعودي=SAR, درهم=AED, دينار كويتي=KWD, ريال قطري=QAR, دولار=USD, يورو=EUR).
CURRENT DATA (use these exact names when referring to existing things):
${ctx.isEmpty ? '(empty)' : ctx}
Reply with ONLY one JSON object, no other text:
{"reply":"","actions":[ ... ]}
"reply": a short sentence in the user's language. Use it to answer questions (what is late, how much is owed, what is due today ...) from CURRENT DATA, or to say you could not do something. For commands keep it empty or one short line.
Action types (fields not mentioned are optional; leave out what the user did not say):
- {"type":"create_project","name","client","due":"YYYY-MM-DD","retainer":{"amount","currency","day"},"hourly":{"rate","currency"},"tasks":[TASK]}
- {"type":"add_tasks","project":"existing project","tasks":[TASK]}
- {"type":"update_task","project","task":"existing task","name","due","price","currency","priority","time":"HH:MM","done":true|false}
- {"type":"delete_task","project","task"}
- {"type":"update_project","project","name","client","due","status":"active|hold","retainer":{...},"hourly":{...}}
- {"type":"delete_project","project"}
- {"type":"create_invoice","project","quote":false,"tasks":["names, or * for every task not invoiced yet"],"lines":[{"name","qty","rate"}],"due","discount":number,"tax":percent,"notes","currency"}  (without tasks and lines it uses the finished tasks that are not invoiced yet; "quote":true makes a price offer)
- {"type":"update_invoice","invoice":"#0012 or Q-0003 or the project name","due","discount","tax","notes","currency","add_lines":[{"name","qty","rate"}],"edit_lines":[{"match":"existing line text","name","qty","rate"}],"remove_lines":["line text"]}
- {"type":"record_payment","invoice","amount":number (omit for the full balance),"date"}
- {"type":"set_invoice_status","invoice","status":"paid|unpaid"}
- {"type":"delete_invoice","invoice"}  - {"type":"convert_quote","invoice"}
- {"type":"start_timer","project","task"}  - {"type":"finish_timer","project","task"}
- {"type":"create_client","name","email","phone","city"}  - {"type":"update_client","client","name","email","phone","city"}  - {"type":"delete_client","client"}
- {"type":"add_expense","project","name","amount","currency","category":"STOCK & ASSETS|FONTS & SOFTWARE|PRINTING|FREELANCER|TRAVEL|OTHER","date"}  (money the user spent on work; project optional)
- {"type":"add_revision","project"} (the client asked for another revision round)  - {"type":"set_revisions","project","allowed":number}
- {"type":"add_link","project","name","url"}
- {"type":"create_doc","project","kind":"proposal|contract","language":"ar|en"}  (a proposal uses the project's quote for its price table)
- {"type":"update_doc","project","kind":"proposal|contract","section":"section title, e.g. Payment, Terms, Deadline, Scope, Introduction","text":"the new wording written in the document's language","mode":"replace|append","title"}  (edit the newest document of that project; write "text" as final document wording, not as a command)
- {"type":"draft_message","kind":"reminder|followup|extension|thanks|delivery","project","invoice","tone":"friendly|firm|final","language":"ar|en","new_date":"YYYY-MM-DD"}  (a ready message to send to the client)
- {"type":"briefing"}  (the user asks to hear today's briefing / what is on today, out loud)
- {"type":"set_setting","key":"appearance|language|currency|payment_terms","value":"light|dark|auto | ar|en | EGP... | days"}
TASK = {"name","due":"YYYY-MM-DD" or null,"price":number or null,"currency":code or null,"priority":"high|medium|low","time":"HH:MM" or null}
Rules:
- Copy existing project, task, invoice and client names exactly as in CURRENT DATA. If the user names one loosely, pick the closest. Never invent things that are not in CURRENT DATA for update, delete, invoice and payment actions; if you cannot find it, add nothing and explain in "reply".
- Several projects in one sentence = several actions. "Mark all of X's tasks done" = one update_task per task.
- Resolve relative dates (tomorrow, بكرة, بعد بكرة, الأربعاء الجاي, next week, آخر الشهر) from today. "time" only when the user gives an hour.
- priority: high if urgent (مستعجل, ضروري, urgent, ASAP), low if not important, else medium. Write Arabic digits as normal digits. Task names short, in the language used.
- price without a currency: currency null.''';

    final content = await _chat(system, text, key);
    try {
      final cmd = AiActions.parse(content, s);
      if (cmd.actions.isEmpty && cmd.reply.isEmpty) throw AiException('I did not understand a request. Try again.');
      return cmd;
    } on AiException {
      rethrow;
    } on FormatException catch (e) {
      throw AiException(e.message.isEmpty ? 'I could not understand that. Try saying it again.' : e.message);
    }
  }

  /// A plain question to the Groq model (used for the weekly plan).
  static Future<String> ask(String system, String user, AppState s) async {
    final key = s.groqKey.trim();
    if (key.isEmpty) throw AiException('Add your Groq key in Settings first.');
    return _chat(system, user, key);
  }

  static Future<String> _chat(String system, String user, String key) async {
    String? lastError;
    for (final a in _attempts) {
      try {
        final body = <String, dynamic>{
          'model': a.model,
          'temperature': 0.1,
          'max_completion_tokens': 4500,
          'messages': [
            {'role': 'system', 'content': system},
            {'role': 'user', 'content': user},
          ],
          if (a.effort) 'reasoning_effort': 'low',
        };
        final res = await http
            .post(
              Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
              headers: {'Authorization': 'Bearer $key', 'Content-Type': 'application/json; charset=utf-8'},
              body: jsonEncode(body),
            )
            .timeout(const Duration(seconds: 50));
        final raw = utf8.decode(res.bodyBytes);
        if (res.statusCode == 401) throw AiException('The Groq key was rejected. Check it in Settings.');
        if (res.statusCode == 429) throw AiException('Too many requests. Wait a minute and try again.');
        if (res.statusCode != 200) {
          lastError = 'HTTP ${res.statusCode}';
          continue;
        }
        return ((jsonDecode(raw)['choices'] as List).first['message']['content'] ?? '') as String;
      } on AiException {
        rethrow;
      } on TimeoutException {
        lastError = 'The request timed out.';
      } catch (e) {
        lastError = 'Could not read the answer.';
      }
    }
    throw AiException(lastError == null ? 'Something went wrong.' : 'The assistant is not available right now ($lastError).');
  }

  static AiPlan _parse(String content) {
    final a = content.indexOf('{');
    final b = content.lastIndexOf('}');
    if (a < 0 || b <= a) throw AiException('I could not understand that. Try saying it again.');
    final j = jsonDecode(content.substring(a, b + 1)) as Map<String, dynamic>;
    final pr = (j['project'] ?? {}) as Map<String, dynamic>;
    final tasks = <PlannedTask>[];
    for (final e in ((j['tasks'] ?? []) as List)) {
      final t = e as Map<String, dynamic>;
      final name = ((t['name'] ?? '') as String).trim();
      if (name.isEmpty) continue;
      final due = t['due'] is String ? DateTime.tryParse(t['due'] as String) : null;
      final price = t['price'] is num ? (t['price'] as num).toDouble() : (double.tryParse('${t['price'] ?? ''}') ?? 0);
      final cur = ('${t['currency'] ?? ''}').toUpperCase().trim();
      final pri = '${t['priority'] ?? 'medium'}'.toLowerCase();
      tasks.add(PlannedTask(
        name,
        due: due == null ? null : DateTime(due.year, due.month, due.day),
        price: price < 0 ? 0 : price,
        cur: kCurrencies.contains(cur) ? cur : kCurrency,
        prio: pri == 'high' ? Prio.urgent : (pri == 'low' ? Prio.low : Prio.normal),
      ));
    }
    final name = ('${pr['name'] ?? ''}').trim();
    if (name.isEmpty && tasks.isEmpty) throw AiException('I did not hear a project or a task. Try again.');
    return AiPlan(name, ('${pr['client'] ?? ''}').trim(), (pr['existing'] ?? false) == true, tasks);
  }
}
