import 'dart:convert';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:math_expressions/math_expressions.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

void main() => runApp(const BookMathApp());

const navy = Color(0xFF172554);
const blue = Color(0xFF3457D5);
const pale = Color(0xFFF4F6FC);

class BookMathApp extends StatelessWidget {
  const BookMathApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'BookMath AI',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(seedColor: blue),
      scaffoldBackgroundColor: pale,
      appBarTheme: const AppBarTheme(backgroundColor: pale, foregroundColor: navy),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      ),
    ),
    home: const MainShell(),
  );
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});
  @override
  State<MainShell> createState() => _MainShellState();
}
class _MainShellState extends State<MainShell> {
  int index = 0;
  final pages = const [DashboardPage(), TutorPage(), SolverPage(), BooksPage(), MorePage()];
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Row(children: [
        Icon(Icons.functions_rounded, color: blue),
        SizedBox(width: 9),
        Text('BookMath AI', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: -.4)),
      ]),
    ),
    body: IndexedStack(index: index, children: pages),
    bottomNavigationBar: NavigationBar(
      selectedIndex: index,
      onDestinationSelected: (v) => setState(() => index = v),
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
        NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), label: 'Tutor'),
        NavigationDestination(icon: Icon(Icons.calculate_outlined), label: 'Solver'),
        NavigationDestination(icon: Icon(Icons.menu_book_outlined), label: 'Books'),
        NavigationDestination(icon: Icon(Icons.grid_view_rounded), label: 'More'),
      ],
    ),
  );
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(18), children: [
    Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(colors: [navy, Color(0xFF4569E8)], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('YOUR PERSONAL MATH SPACE', style: TextStyle(color: Colors.white70, fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.bold)),
        SizedBox(height: 12),
        Text('Learn mathematics\nstep by step.', style: TextStyle(color: Colors.white, fontSize: 28, height: 1.15, fontWeight: FontWeight.w900)),
        SizedBox(height: 10),
        Text('Study • Solve • Understand', style: TextStyle(color: Colors.white70)),
      ]),
    ),
    const SizedBox(height: 22),
    const Text('Learning tools', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy)),
    const SizedBox(height: 12),
    _dashTile(context, Icons.auto_awesome, 'AI / Book Tutor', 'Ask questions and search your notes', 1),
    _dashTile(context, Icons.calculate, 'Math Solver', 'Arithmetic and algebra expressions', 2),
    _dashTile(context, Icons.menu_book, 'My Textbooks', 'Import and search PDF textbooks', 3),
    _dashTile(context, Icons.query_stats, 'Statistics & Probability', 'Descriptive statistics and probability tools', 4),
    const SizedBox(height: 12),
    const Text('Important: book search works locally on imported PDFs. Generative AI explanations require a separately configured AI service; this source project does not pretend an AI service is connected.', style: TextStyle(color: Colors.black54, height: 1.45)),
  ]);
  Widget _dashTile(BuildContext c, IconData icon, String title, String sub, int tab) => Card(
    elevation: 0, margin: const EdgeInsets.only(bottom: 9),
    child: ListTile(
      onTap: () => (c.findAncestorStateOfType<_MainShellState>()?.setState(() => c.findAncestorStateOfType<_MainShellState>()!.index = tab)),
      leading: CircleAvatar(backgroundColor: const Color(0xFFE9EDFF), child: Icon(icon, color: blue)),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text(sub), trailing: const Icon(Icons.chevron_right),
    ),
  );
}

class TutorConfig {
  static const _defaultUrl = String.fromEnvironment('TUTOR_URL', defaultValue: '');
  static const _defaultKey = String.fromEnvironment('TUTOR_APP_KEY', defaultValue: '');
  static Future<String> url() async {
    final p = await SharedPreferences.getInstance();
    final v = (p.getString('tutor_url') ?? _defaultUrl).trim();
    return v.endsWith('/') ? v.substring(0, v.length - 1) : v;
  }
  static Future<String> key() async {
    final p = await SharedPreferences.getInstance();
    return (p.getString('tutor_key') ?? _defaultKey).trim();
  }
}

class ChatMsg {
  final bool fromUser;
  final String text;
  final List<String> sources;
  final bool isError;
  const ChatMsg(this.fromUser, this.text, {this.sources = const [], this.isError = false});
}

class Passage {
  final String source, text;
  final int score;
  const Passage(this.source, this.text, this.score);
}

const _stopWords = {'the','and','what','how','why','who','when','where','which','that','this','with','for','are','you','your','can','does','from','into','about','explain','tell','give','show','please','mean','means','find','solve','example'};

Future<List<Passage>> findPassages(String question, {int limit = 4}) async {
  final prefs = await SharedPreferences.getInstance();
  final saved = prefs.getStringList('bookmath_pdf_texts') ?? [];
  final terms = question.toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((e) => e.length > 2 && !_stopWords.contains(e)).toSet();
  if (terms.isEmpty) return [];
  final found = <Passage>[];
  for (final entry in saved) {
    final parts = entry.split('\n---BOOK---\n');
    if (parts.length < 2) continue;
    final title = parts.first;
    final body = parts.skip(1).join('\n');
    final buf = StringBuffer();
    void flush() {
      final chunk = buf.toString().trim();
      buf.clear();
      if (chunk.length < 40) return;
      final lower = chunk.toLowerCase();
      var score = 0;
      for (final t in terms) { if (lower.contains(t)) score++; }
      if (score > 0) found.add(Passage(title, chunk.length > 1400 ? chunk.substring(0, 1400) : chunk, score));
    }
    for (final line in body.split('\n')) {
      buf.write('$line ');
      if (buf.length > 700) flush();
    }
    flush();
  }
  found.sort((a, b) => b.score.compareTo(a.score));
  return found.take(limit).toList();
}

class TutorPage extends StatefulWidget {
  const TutorPage({super.key});
  @override
  State<TutorPage> createState() => _TutorPageState();
}
class _TutorPageState extends State<TutorPage> {
  final q = TextEditingController();
  final scroll = ScrollController();
  final messages = <ChatMsg>[];
  bool busy = false;
  @override
  void dispose() { q.dispose(); scroll.dispose(); super.dispose(); }

  String _excerptText(List<Passage> ps) {
    final out = <String>[];
    for (final p in ps) { out.add('[' + p.source + ']\n' + p.text); }
    return out.join('\n\n');
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (scroll.hasClients) scroll.animateTo(scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  Future<String> _askServer(String url, String key, List<Passage> passages) async {
    final history = messages.where((m) => !m.isError).toList();
    final recent = history.length > 10 ? history.sublist(history.length - 10) : history;
    final res = await http.post(
      Uri.parse('$url/api/tutor'),
      headers: {'Content-Type': 'application/json', if (key.isNotEmpty) 'x-app-key': key},
      body: jsonEncode({
        'messages': [for (final m in recent) {'role': m.fromUser ? 'user' : 'assistant', 'content': m.text}],
        'context': [for (final p in passages) {'source': p.source, 'text': p.text}],
      }),
    ).timeout(const Duration(seconds: 70));
    Map<String, dynamic> body = {};
    try { body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>; } catch (_) {}
    if (res.statusCode != 200) throw Exception(body['error'] ?? 'Server error (${res.statusCode})');
    final answer = (body['answer'] ?? '').toString().trim();
    if (answer.isEmpty) throw Exception('Empty answer from server');
    return answer;
  }

  Future<void> ask() async {
    final question = q.text.trim();
    if (question.isEmpty || busy) return;
    q.clear();
    FocusScope.of(context).unfocus();
    setState(() { messages.add(ChatMsg(true, question)); busy = true; });
    _scrollDown();
    final passages = await findPassages(question);
    final url = await TutorConfig.url();
    final key = await TutorConfig.key();
    final excerpts = passages.isEmpty ? '' : '\n\nMatching passages from your books:\n\n${_excerptText(passages)}';
    ChatMsg reply;
    if (url.isEmpty) {
      reply = ChatMsg(false, 'The AI tutor server is not set up yet. Open More → AI Tutor server to connect it.$excerpts', isError: true);
    } else {
      try {
        final answer = await _askServer(url, key, passages);
        reply = ChatMsg(false, answer, sources: passages.map((p) => p.source).toSet().toList());
      } catch (e) {
        final msg = e.toString().replaceFirst('Exception: ', '');
        reply = ChatMsg(false, 'Could not reach the AI tutor: $msg\n\nCheck your internet connection and the server address in More → AI Tutor server.$excerpts', isError: true);
      }
    }
    if (!mounted) return;
    setState(() { messages.add(reply); busy = false; });
    _scrollDown();
  }

  Widget _bubble(ChatMsg m) => Align(
    alignment: m.fromUser ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .88),
      decoration: BoxDecoration(
        color: m.fromUser ? blue : (m.isError ? const Color(0xFFFFF4E5) : Colors.white),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SelectableText(m.text, style: TextStyle(height: 1.45, color: m.fromUser ? Colors.white : Colors.black87)),
        if (m.sources.isNotEmpty) Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('Used excerpts from: ${m.sources.join(', ')}', style: const TextStyle(fontSize: 12, color: Colors.black54)),
        ),
      ]),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(children: [
    Expanded(child: ListView(controller: scroll, padding: const EdgeInsets.all(18), children: [
      const _PageHeading('Math Tutor', 'Ask anything. Answers use your imported textbooks when they help.'),
      const SizedBox(height: 14),
      if (messages.isEmpty) const _OutputBox('Try:\n• Explain eigenvalues with an example\n• How do I solve 2x^2 - 5x + 3 = 0?\n• Why does the chain rule work?'),
      for (final m in messages) _bubble(m),
      if (busy) const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
    ])),
    SafeArea(top: false, child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: TextField(controller: q, minLines: 1, maxLines: 4, textInputAction: TextInputAction.newline, decoration: const InputDecoration(hintText: 'Ask your math question...'))),
        const SizedBox(width: 8),
        IconButton.filled(onPressed: busy ? null : ask, icon: const Icon(Icons.send_rounded)),
        if (messages.isNotEmpty) IconButton(tooltip: 'New chat', onPressed: busy ? null : () => setState(messages.clear), icon: const Icon(Icons.refresh)),
      ]),
    )),
  ]);
}

class SolverPage extends StatefulWidget {
  const SolverPage({super.key});
  @override
  State<SolverPage> createState() => _SolverPageState();
}
class _SolverPageState extends State<SolverPage> {
  final expr = TextEditingController(text: '(2 + 3) * 4');
  final xValue = TextEditingController(text: '2');
  String output = 'Your solution will appear here.';
  String tool = 'Expression';
  void calculate() {
    try {
      final p = Parser();
      final parsed = p.parse(expr.text.replaceAll('^', '^'));
      final value = parsed.evaluate(EvaluationType.REAL, ContextModel());
      setState(() => output = 'Expression:\n${expr.text}\n\nResult:\n$value');
    } catch (_) {
      setState(() => output = 'Could not evaluate this expression. Check the syntax. Use +, -, *, /, ^, parentheses and supported math functions.');
    }
  }
  void derivative() {
    try {
      final p = Parser();
      final node = p.parse(expr.text);
      final d = node.derive('x').simplify();
setState(() => output =
    "Function: f(x) = ${expr.text}\n\nDerivative: f'(x) = $d\n\nThis is a symbolic derivative generated by the expression engine.");
    } catch (_) { setState(() => output = 'Could not differentiate. Enter an expression in x, such as x^3 + 2*x.'); }
  }
  void evaluateAt() {
    try {
      final node = Parser().parse(expr.text);
      final ctx = ContextModel()..bindVariableName('x', Number(double.parse(xValue.text)));
      final val = node.evaluate(EvaluationType.REAL, ctx);
      setState(() => output = 'f(x) = ${expr.text}\nx = ${xValue.text}\n\nf(${xValue.text}) = $val');
    } catch (_) { setState(() => output = 'Check your function and x value.'); }
  }
  @override
  void dispose() { expr.dispose(); xValue.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(18), children: [
    const _PageHeading('Math Solver', 'Expression evaluation and symbolic differentiation.'),
    const SizedBox(height: 14),
    DropdownButtonFormField<String>(
      value: tool, decoration: const InputDecoration(labelText: 'Operation'),
      items: const ['Expression', 'Differentiate', 'Evaluate at x'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
      onChanged: (v) => setState(() => tool = v ?? 'Expression'),
    ),
    const SizedBox(height: 12),
    TextField(controller: expr, decoration: const InputDecoration(labelText: 'Mathematical expression', hintText: 'x^3 + 2*x^2 - 5')),
    if (tool == 'Evaluate at x') ...[
      const SizedBox(height: 10),
      TextField(controller: xValue, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Value of x')),
    ],
    const SizedBox(height: 12),
    FilledButton.icon(
      onPressed: () { if (tool == 'Differentiate') derivative(); else if (tool == 'Evaluate at x') evaluateAt(); else calculate(); },
      icon: const Icon(Icons.play_arrow), label: Text(tool == 'Differentiate' ? 'Differentiate' : tool == 'Evaluate at x' ? 'Evaluate function' : 'Calculate'),
    ),
    const SizedBox(height: 14), _OutputBox(output),
    const SizedBox(height: 20),
    const Text('Other topics planned for the next solver modules: limits, integration, matrices, ODE, probability distributions and 2D/3D graphing.', style: TextStyle(color: Colors.black54, height: 1.45)),
  ]);
}

class BooksPage extends StatefulWidget {
  const BooksPage({super.key});
  @override
  State<BooksPage> createState() => _BooksPageState();
}
class _BooksPageState extends State<BooksPage> {
  List<String> books = [];
  bool loading = true;
  @override
  void initState() { super.initState(); load(); }
  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() { books = p.getStringList('bookmath_pdf_texts') ?? []; loading = false; });
  }
  Future<void> addPdf() async {
    final pick = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf'], withData: true);
    if (pick == null || pick.files.single.bytes == null) return;
    try {
      final bytes = pick.files.single.bytes!;
      final doc = PdfDocument(inputBytes: bytes);
      final buffer = StringBuffer();
      for (int i = 0; i < doc.pages.count; i++) {
        final PdfTextExtractor extractor = PdfTextExtractor(doc);
          buffer.writeln(extractor.extractText());
      }
      doc.dispose();
      final title = pick.files.single.name;
      final p = await SharedPreferences.getInstance();
      final current = p.getStringList('bookmath_pdf_texts') ?? [];
      current.removeWhere((e) => e.startsWith('$title\n---BOOK---\n'));
      current.add('$title\n---BOOK---\n${buffer.toString()}');
      await p.setStringList('bookmath_pdf_texts', current);
      await load();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$title imported successfully')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not read this PDF. It may be scanned or password-protected.')));
    }
  }
  Future<void> removeBook(String title) async {
    final p = await SharedPreferences.getInstance();
    final current = p.getStringList('bookmath_pdf_texts') ?? [];
    current.removeWhere((e) => e.startsWith('$title\n---BOOK---\n'));
    await p.setStringList('bookmath_pdf_texts', current);
    await load();
  }
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(18), children: [
    const _PageHeading('My Textbooks', 'Import searchable PDF mathematics books.'),
    const SizedBox(height: 14),
    FilledButton.icon(onPressed: addPdf, icon: const Icon(Icons.upload_file), label: const Text('Import PDF textbook')),
    const SizedBox(height: 12),
    if (loading) const Center(child: CircularProgressIndicator())
    else if (books.isEmpty)
      const _OutputBox('No books imported yet.\n\nTap “Import PDF textbook” and select a PDF from your device.')
    else ...books.map((b) {
      final title = b.split('\n---BOOK---\n').first;
      return Card(elevation: 0, child: ListTile(
        leading: const Icon(Icons.picture_as_pdf, color: Colors.red),
        title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: const Text('Text extracted and saved on this device'),
        trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => removeBook(title)),
      ));
    }),
    const SizedBox(height: 12),
    const Text('PDF note: text-based PDFs can be searched. Scanned image-only PDFs need OCR, which is not included in this build.', style: TextStyle(color: Colors.black54, height: 1.4)),
  ]);
}

class MorePage extends StatefulWidget {
  const MorePage({super.key});
  @override
  State<MorePage> createState() => _MorePageState();
}
class _MorePageState extends State<MorePage> {
  final data = TextEditingController(text: '2, 4, 4, 6, 8');
  String output = 'Statistics results will appear here.';
  void stats() {
    try {
      final a = data.text.split(',').map((e) => double.parse(e.trim())).toList()..sort();
      if (a.isEmpty) throw Exception();
      final mean = a.reduce((x,y)=>x+y)/a.length;
      final median = a.length.isOdd ? a[a.length~/2] : (a[a.length~/2-1]+a[a.length~/2])/2;
      final counts = <double,int>{};
      for (final n in a) { counts[n] = (counts[n]??0)+1; }
      final maxCount = counts.values.reduce(math.max);
      final mode = counts.entries.where((e)=>e.value==maxCount).map((e)=>e.key).join(', ');
      final variance = a.map((n)=>math.pow(n-mean,2)).reduce((x,y)=>x+y)/a.length;
      setState(()=>output='Count: ${a.length}\nMean: $mean\nMedian: $median\nMode: $mode\nPopulation variance: $variance\nStandard deviation: ${math.sqrt(variance)}');
    } catch (_) { setState(()=>output='Please enter valid comma-separated numbers, e.g. 2, 4, 4, 6, 8'); }
  }
  @override
  void dispose(){data.dispose();super.dispose();}
  @override
  Widget build(BuildContext context)=>ListView(padding: const EdgeInsets.all(18),children:[
    const _PageHeading('Statistics', 'Descriptive statistics calculator.'),
    const SizedBox(height:14),
    TextField(controller:data,decoration:const InputDecoration(labelText:'Data values',hintText:'2, 4, 4, 6, 8')),
    const SizedBox(height:10),
    FilledButton.icon(onPressed:stats,icon:const Icon(Icons.query_stats),label:const Text('Calculate statistics')),
    const SizedBox(height:14),_OutputBox(output),
    const SizedBox(height:24),
    const TutorSettingsCard(),
    const SizedBox(height:20),
    const _PageHeading('About this build', 'BookMath AI starter release'),
    const SizedBox(height:8),
    const _OutputBox('Included now: PDF text import, local textbook keyword search, expression calculator, symbolic differentiation, function evaluation and descriptive statistics.\n\nAI tutor: works once you connect your own tutor server (see AI Tutor server above). Not included yet: OCR for scanned PDFs, full integration/ODE/matrix solver suite, 2D/3D graphing, user accounts and cloud sync.'),
  ]);
}

class TutorSettingsCard extends StatefulWidget {
  const TutorSettingsCard({super.key});
  @override
  State<TutorSettingsCard> createState() => _TutorSettingsCardState();
}
class _TutorSettingsCardState extends State<TutorSettingsCard> {
  final url = TextEditingController();
  final key = TextEditingController();
  String status = '';
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    url.text = await TutorConfig.url();
    key.text = await TutorConfig.key();
    if (mounted) setState(() {});
  }
  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('tutor_url', url.text.trim());
    await p.setString('tutor_key', key.text.trim());
    if (mounted) setState(() => status = 'Saved.');
  }
  Future<void> _test() async {
    await _save();
    final base = await TutorConfig.url();
    if (base.isEmpty) { setState(() => status = 'Enter the server address first.'); return; }
    setState(() => status = 'Testing...');
    try {
      final r = await http.get(Uri.parse('$base/health')).timeout(const Duration(seconds: 15));
      if (mounted) setState(() => status = r.statusCode == 200 ? 'Connected. The AI tutor is ready.' : 'Server answered with status ${r.statusCode}.');
    } catch (_) {
      if (mounted) setState(() => status = 'Could not connect. Check the address (it must start with https://).');
    }
  }
  @override
  void dispose() { url.dispose(); key.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const _PageHeading('AI Tutor server', 'Address of your BookMath tutor backend.'),
    const SizedBox(height: 10),
    TextField(controller: url, keyboardType: TextInputType.url, decoration: const InputDecoration(labelText: 'Server address', hintText: 'https://your-server.example.com')),
    const SizedBox(height: 8),
    TextField(controller: key, obscureText: true, decoration: const InputDecoration(labelText: 'App key (if your server uses one)')),
    const SizedBox(height: 8),
    Row(children: [
      FilledButton(onPressed: _save, child: const Text('Save')),
      const SizedBox(width: 8),
      OutlinedButton(onPressed: _test, child: const Text('Test connection')),
    ]),
    if (status.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(status)),
  ]);
}

class _PageHeading extends StatelessWidget {
  final String title, subtitle;
  const _PageHeading(this.title,this.subtitle,{super.key});
  @override
  Widget build(BuildContext context)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(title,style:const TextStyle(fontSize:25,fontWeight:FontWeight.w900,color:navy)),
    const SizedBox(height:5),Text(subtitle,style:const TextStyle(color:Colors.black54)),
  ]);
}
class _OutputBox extends StatelessWidget {
  final String text;
  const _OutputBox(this.text,{super.key});
  @override
  Widget build(BuildContext context)=>Container(
    width:double.infinity,padding:const EdgeInsets.all(16),
    decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(16)),
    child:SelectableText(text,style:const TextStyle(height:1.55)),
  );
}
