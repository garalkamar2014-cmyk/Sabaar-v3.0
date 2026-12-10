import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'package:http/http.dart' as http;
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
    final req = http.MultipartRequest('POST', Uri.parse('https://api.groq.com/openai/v1/audio/transcriptions'))
      ..headers['Authorization'] = 'Bearer $key'
      ..fields['model'] = 'whisper-large-v3'
      ..fields['temperature'] = '0'
      ..fields['response_format'] = 'json'
      ..fields['prompt'] = lang == 'en' ? 'New project, task, logo design, invoice, prices and dates.' : 'مشروع جديد، مهمة، تصميم شعار، هوية بصرية، فاتورة، جنيه، ريال، دولار، بكرة، الأسبوع الجاي.';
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
