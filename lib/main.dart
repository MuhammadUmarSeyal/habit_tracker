// Habit Tracker - Daily Habit Management Application
// Single-file version: everything is inside main.dart

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

// ============================================================
//  MODEL + HELPERS
// ============================================================

class Habit {
  final int id;
  final String name;
  final String icon;
  Habit({required this.id, required this.name, required this.icon});
}

String dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Current streak = consecutive days completed (ending today or yesterday).
int streakFor(Set<String> dates) {
  var day = DateTime.now();
  day = DateTime(day.year, day.month, day.day);
  if (!dates.contains(dateKey(day))) {
    day = DateTime(day.year, day.month, day.day - 1);
  }
  int s = 0;
  while (dates.contains(dateKey(day))) {
    s++;
    day = DateTime(day.year, day.month, day.day - 1);
  }
  return s;
}

const habitIcons = ['📚', '💧', '🏃', '🧘', '📖', '🛌', '🍎', '💪', '✍️', '🎯'];

// ============================================================
//  DATABASE (SQLite)
// ============================================================

class Db {
  Db._();
  static final Db i = Db._();
  Database? _d;

  Future<Database> get db async => _d ??= await _open();

  Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), 'habit_tracker_v2.db');
    return openDatabase(path, version: 1, onCreate: (d, v) async {
      await d.execute(
          'CREATE TABLE habits(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, icon TEXT NOT NULL)');
      await d.execute(
          'CREATE TABLE completions(habit_id INTEGER NOT NULL, date TEXT NOT NULL, PRIMARY KEY(habit_id, date))');
      await d.execute(
          'CREATE TABLE settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
    });
  }

  Future<List<Habit>> getHabits() async {
    final d = await db;
    final rows = await d.query('habits', orderBy: 'id ASC');
    return rows
        .map((r) => Habit(
            id: r['id'] as int,
            name: r['name'] as String,
            icon: r['icon'] as String))
        .toList();
  }

  Future<void> addHabit(String name, String icon) async {
    final d = await db;
    await d.insert('habits', {'name': name, 'icon': icon});
  }

  Future<void> updateHabit(int id, String name, String icon) async {
    final d = await db;
    await d.update('habits', {'name': name, 'icon': icon},
        where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteHabit(int id) async {
    final d = await db;
    await d.delete('completions', where: 'habit_id = ?', whereArgs: [id]);
    await d.delete('habits', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> setDone(int habitId, String date, bool done) async {
    final d = await db;
    if (done) {
      await d.insert('completions', {'habit_id': habitId, 'date': date},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    } else {
      await d.delete('completions',
          where: 'habit_id = ? AND date = ?', whereArgs: [habitId, date]);
    }
  }

  /// habitId -> set of dates on which it was completed
  Future<Map<int, Set<String>>> allCompletions() async {
    final d = await db;
    final rows = await d.query('completions');
    final map = <int, Set<String>>{};
    for (final r in rows) {
      map.putIfAbsent(r['habit_id'] as int, () => <String>{}).add(r['date'] as String);
    }
    return map;
  }

  Future<String?> getSetting(String key) async {
    final d = await db;
    final rows = await d.query('settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) async {
    final d = await db;
    await d.insert('settings', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }
}

// ============================================================
//  APP ROOT (with Dark Mode)
// ============================================================

void main() => runApp(const HabitTrackerApp());

class HabitTrackerApp extends StatefulWidget {
  const HabitTrackerApp({super.key});
  @override
  State<HabitTrackerApp> createState() => _HabitTrackerAppState();
}

class _HabitTrackerAppState extends State<HabitTrackerApp> {
  bool _dark = false;

  @override
  void initState() {
    super.initState();
    Db.i.getSetting('dark').then((v) {
      if (mounted) setState(() => _dark = v == 'true');
    });
  }

  void _toggleTheme() {
    setState(() => _dark = !_dark);
    Db.i.setSetting('dark', _dark.toString());
  }

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness b) => ThemeData(
          useMaterial3: true,
          colorSchemeSeed: Colors.teal,
          brightness: b,
          cardTheme: CardThemeData(
            elevation: 1,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
        );
    return MaterialApp(
      title: 'Habit Tracker',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
      home: HomeShell(isDark: _dark, onToggleTheme: _toggleTheme),
    );
  }
}

class HomeShell extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;
  const HomeShell({super.key, required this.isDark, required this.onToggleTheme});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      TodayPage(isDark: widget.isDark, onToggleTheme: widget.onToggleTheme),
      const WeeklyPage(),
    ];
    return Scaffold(
      body: pages[_index],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.check_circle_outline),
              selectedIcon: Icon(Icons.check_circle),
              label: 'Today'),
          NavigationDestination(
              icon: Icon(Icons.bar_chart_outlined),
              selectedIcon: Icon(Icons.bar_chart),
              label: 'Weekly'),
        ],
      ),
    );
  }
}

// ============================================================
//  TODAY PAGE
// ============================================================

class TodayPage extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;
  const TodayPage({super.key, required this.isDark, required this.onToggleTheme});
  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  final _today = dateKey(DateTime.now());
  List<Habit> _habits = [];
  Map<int, Set<String>> _comp = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final habits = await Db.i.getHabits();
    final comp = await Db.i.allCompletions();
    if (!mounted) return;
    setState(() {
      _habits = habits;
      _comp = comp;
      _loading = false;
    });
  }

  bool _isDone(Habit h) => (_comp[h.id] ?? {}).contains(_today);

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning ☀️';
    if (h < 17) return 'Good Afternoon 🌤️';
    return 'Good Evening 🌙';
  }

  String _dateText() {
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final n = DateTime.now();
    return '${days[n.weekday - 1]}, ${n.day} ${months[n.month - 1]} ${n.year}';
  }

  Future<void> _showHabitDialog({Habit? habit}) async {
    final controller = TextEditingController(text: habit?.name ?? '');
    String icon = habit?.icon ?? habitIcons.first;
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(habit == null ? 'Add New Habit' : 'Edit Habit'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Habit name',
                  hintText: 'e.g. Drink 8 glasses of water',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              const Text('Choose an icon'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final e in habitIcons)
                    GestureDetector(
                      onTap: () => setD(() => icon = e),
                      child: Container(
                        width: 42,
                        height: 42,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: icon == e
                              ? Theme.of(ctx).colorScheme.primaryContainer
                              : null,
                          border: Border.all(
                            color: icon == e
                                ? Theme.of(ctx).colorScheme.primary
                                : Colors.grey.shade400,
                          ),
                        ),
                        child: Text(e, style: const TextStyle(fontSize: 22)),
                      ),
                    ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(
                    ctx, {'name': controller.text.trim(), 'icon': icon}),
                child: const Text('Save')),
          ],
        ),
      ),
    );
    if (result == null || result['name']!.isEmpty) return;
    if (habit == null) {
      await Db.i.addHabit(result['name']!, result['icon']!);
    } else {
      await Db.i.updateHabit(habit.id, result['name']!, result['icon']!);
    }
    _load();
  }

  Future<void> _confirmDelete(Habit h) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Habit?'),
        content: Text('"${h.name}" and its history will be deleted.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      await Db.i.deleteHabit(h.id);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final total = _habits.length;
    final completed = _habits.where(_isDone).length;
    final remaining = total - completed;
    final progress = total == 0 ? 0.0 : completed / total;

    String message;
    if (total == 0) {
      message = 'Add your first habit to begin!';
    } else if (completed == 0) {
      message = "Let's get started today!";
    } else if (completed < total) {
      message = "Keep going, you're doing great!";
    } else {
      message = 'All habits done today! 🎉';
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Habit Tracker',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Dark / Light mode',
            icon: Icon(widget.isDark ? Icons.light_mode : Icons.dark_mode),
            onPressed: widget.onToggleTheme,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showHabitDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Add Habit'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                // ---------- Progress card ----------
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: LinearGradient(
                      colors: [cs.primary, cs.tertiary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_greeting(),
                                style: TextStyle(
                                    color: cs.onPrimary,
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold)),
                            const SizedBox(height: 4),
                            Text(_dateText(),
                                style: TextStyle(
                                    color: cs.onPrimary.withOpacity(0.85))),
                            const SizedBox(height: 14),
                            Text('✅ Completed: $completed',
                                style: TextStyle(color: cs.onPrimary)),
                            Text('⏳ Remaining: $remaining',
                                style: TextStyle(color: cs.onPrimary)),
                            const SizedBox(height: 10),
                            Text(message,
                                style: TextStyle(
                                    color: cs.onPrimary,
                                    fontStyle: FontStyle.italic)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 84,
                        height: 84,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 84,
                              height: 84,
                              child: CircularProgressIndicator(
                                value: progress,
                                strokeWidth: 9,
                                backgroundColor:
                                    cs.onPrimary.withOpacity(0.25),
                                valueColor:
                                    AlwaysStoppedAnimation(cs.onPrimary),
                              ),
                            ),
                            Text('${(progress * 100).round()}%',
                                style: TextStyle(
                                    color: cs.onPrimary,
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text('My Habits',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),

                // ---------- Habit list ----------
                if (_habits.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Column(
                      children: [
                        Text('🌱', style: TextStyle(fontSize: 48)),
                        SizedBox(height: 8),
                        Text('No habits yet.\nTap "Add Habit" to start!',
                            textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                for (final h in _habits) _habitCard(h, cs),
              ],
            ),
    );
  }

  Widget _habitCard(Habit h, ColorScheme cs) {
    final done = _isDone(h);
    final streak = streakFor(_comp[h.id] ?? {});
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      color: done ? cs.primaryContainer.withOpacity(0.6) : null,
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 14, right: 4),
        leading: CircleAvatar(
          backgroundColor: cs.secondaryContainer,
          child: Text(h.icon, style: const TextStyle(fontSize: 22)),
        ),
        title: Text(
          h.name,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            decoration: done ? TextDecoration.lineThrough : null,
          ),
        ),
        subtitle: Text(streak > 0
            ? '🔥 $streak day streak'
            : 'No streak yet - start today!'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              value: done,
              shape: const CircleBorder(),
              onChanged: (v) async {
                await Db.i.setDone(h.id, _today, v ?? false);
                _load();
              },
            ),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'edit') _showHabitDialog(habit: h);
                if (v == 'delete') _confirmDelete(h);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
//  WEEKLY PAGE
// ============================================================

class WeeklyPage extends StatefulWidget {
  const WeeklyPage({super.key});
  @override
  State<WeeklyPage> createState() => _WeeklyPageState();
}

class _WeeklyPageState extends State<WeeklyPage> {
  late final List<DateTime> _days;
  late final DateTime _todayDate;
  List<Habit> _habits = [];
  Map<int, Set<String>> _comp = {};
  bool _loading = true;

  static const _names = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _todayDate = DateTime(now.year, now.month, now.day);
    final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
    _days = List.generate(
        7, (i) => DateTime(monday.year, monday.month, monday.day + i));
    _load();
  }

  Future<void> _load() async {
    final habits = await Db.i.getHabits();
    final comp = await Db.i.allCompletions();
    if (!mounted) return;
    setState(() {
      _habits = habits;
      _comp = comp;
      _loading = false;
    });
  }

  bool _isDone(Habit h, DateTime d) =>
      (_comp[h.id] ?? {}).contains(dateKey(d));
  bool _isFuture(DateTime d) => d.isAfter(_todayDate);

  int _doneOnDay(DateTime d) => _habits.where((h) => _isDone(h, d)).length;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    int possible = 0, doneCount = 0;
    for (final d in _days) {
      if (_isFuture(d)) continue;
      possible += _habits.length;
      doneCount += _doneOnDay(d);
    }
    final percent = possible == 0 ? 0.0 : doneCount / possible;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Weekly Progress',
            style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _habits.isEmpty
              ? const Center(child: Text('Add some habits first 🌱'))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    // ---------- Summary ----------
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('This Week',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 12),
                            LinearProgressIndicator(
                              value: percent,
                              minHeight: 12,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            const SizedBox(height: 10),
                            Text(
                                '$doneCount of $possible habits completed  (${(percent * 100).round()}%)'),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // ---------- Daily bar chart ----------
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Daily Completion',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 16),
                            SizedBox(
                              height: 120,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  for (final d in _days)
                                    Expanded(child: _bar(d, cs)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // ---------- Habit x Day table ----------
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                const SizedBox(width: 110),
                                for (final d in _days)
                                  Expanded(
                                    child: Text(
                                      _names[d.weekday - 1],
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: d == _todayDate
                                            ? cs.primary
                                            : null,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const Divider(),
                            for (final h in _habits)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 6),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 110,
                                      child: Text('${h.icon} ${h.name}',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis),
                                    ),
                                    for (final d in _days)
                                      Expanded(
                                        child: Icon(
                                          _isFuture(d)
                                              ? Icons.remove
                                              : _isDone(h, d)
                                                  ? Icons.check_circle
                                                  : Icons.cancel_outlined,
                                          size: 22,
                                          color: _isFuture(d)
                                              ? Colors.grey
                                              : _isDone(h, d)
                                                  ? Colors.green
                                                  : Colors.redAccent,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 8),
                            const Text('✔ done    ✖ missed    – upcoming',
                                style: TextStyle(
                                    color: Colors.grey, fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _bar(DateTime d, ColorScheme cs) {
    final total = _habits.length;
    final done = _doneOnDay(d);
    final ratio = (total == 0 || _isFuture(d)) ? 0.0 : done / total;
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Text(_isFuture(d) ? '' : '$done',
            style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 4),
        Container(
          width: 22,
          height: 6 + 70 * ratio,
          decoration: BoxDecoration(
            color: _isFuture(d)
                ? Colors.grey.withOpacity(0.3)
                : (d == _todayDate ? cs.primary : cs.primary.withOpacity(0.6)),
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        const SizedBox(height: 6),
        Text(_names[d.weekday - 1],
            style: TextStyle(
                fontWeight: FontWeight.bold,
                color: d == _todayDate ? cs.primary : null)),
      ],
    );
  }
}
