/// Small data classes added in v4: project links/files, expenses, and proposal / contract documents.
DateTime _d(dynamic ms) => DateTime.fromMillisecondsSinceEpoch((ms as num).toInt());

class ProjLink {
  String name;
  String url; // a web address, or a file path when [file] is true
  bool file;
  ProjLink(this.name, this.url, {this.file = false});
  Map<String, dynamic> toJson() => {'n': name, 'u': url, 'f': file};
  factory ProjLink.fromJson(Map<String, dynamic> j) => ProjLink((j['n'] ?? '') as String, (j['u'] ?? '') as String, file: (j['f'] ?? false) as bool);
}

class Expense {
  final String id;
  String projectId; // '' = not tied to a project
  String name;
  double amount;
  String currency; // '' = the space currency
  DateTime date;
  String category;
  Expense({required this.id, this.projectId = '', required this.name, required this.amount, this.currency = '', required this.date, this.category = ''});
  Map<String, dynamic> toJson() => {'id': id, 'p': projectId, 'n': name, 'a': amount, 'c': currency, 'd': date.millisecondsSinceEpoch, 'k': category};
  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
        id: j['id'] as String,
        projectId: (j['p'] ?? '') as String,
        name: (j['n'] ?? '') as String,
        amount: ((j['a'] ?? 0) as num).toDouble(),
        currency: (j['c'] ?? '') as String,
        date: _d(j['d']),
        category: (j['k'] ?? '') as String,
      );
}

class DocSection {
  String title;
  String body;
  DocSection(this.title, this.body);
  Map<String, dynamic> toJson() => {'t': title, 'b': body};
  factory DocSection.fromJson(Map<String, dynamic> j) => DocSection((j['t'] ?? '') as String, (j['b'] ?? '') as String);
}

/// A proposal or a contract: a title plus editable sections (the price table comes from a quote).
class DocItem {
  final String id;
  String kind; // 'proposal' | 'contract'
  String projectId;
  String title;
  String lang; // 'en' | 'ar'
  String quoteId; // proposal: the quote whose lines make the price table
  DateTime at;
  List<DocSection> sections;
  DocItem({required this.id, required this.kind, required this.projectId, required this.title, this.lang = 'en', this.quoteId = '', required this.at, List<DocSection>? sections})
      : sections = sections ?? [];
  Map<String, dynamic> toJson() => {'id': id, 'k': kind, 'p': projectId, 't': title, 'l': lang, 'q': quoteId, 'at': at.millisecondsSinceEpoch, 's': sections.map((e) => e.toJson()).toList()};
  factory DocItem.fromJson(Map<String, dynamic> j) => DocItem(
        id: j['id'] as String,
        kind: (j['k'] ?? 'proposal') as String,
        projectId: (j['p'] ?? '') as String,
        title: (j['t'] ?? '') as String,
        lang: (j['l'] ?? 'en') as String,
        quoteId: (j['q'] ?? '') as String,
        at: _d(j['at']),
        sections: ((j['s'] ?? []) as List).map((e) => DocSection.fromJson(e as Map<String, dynamic>)).toList(),
      );
}
