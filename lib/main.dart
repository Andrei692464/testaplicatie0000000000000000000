import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

// ---------------------------------------------------------------- notificari

final FlutterLocalNotificationsPlugin notif = FlutterLocalNotificationsPlugin();

Future<void> initNotifications() async {
  tzdata.initializeTimeZones();
  const init = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
  );
  await notif.initialize(init);
  final android = notif.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  await android?.requestNotificationsPermission();
}

// Gaseste o zona de timp cu acelasi offset ca telefonul (fara plugin extra).
tz.Location _localLocation() {
  final offset = DateTime.now().timeZoneOffset;
  for (final loc in tz.timeZoneDatabase.locations.values) {
    if (tz.TZDateTime.now(loc).timeZoneOffset == offset) return loc;
  }
  return tz.UTC;
}

Future<void> scheduleDaily(TimeOfDay t) async {
  final loc = _localLocation();
  final now = tz.TZDateTime.now(loc);
  var when = tz.TZDateTime(loc, now.year, now.month, now.day, t.hour, t.minute);
  if (when.isBefore(now)) when = when.add(const Duration(days: 1));
  await notif.zonedSchedule(
    1,
    'Obiceiuri',
    'Nu uita să bifezi obiceiurile de azi și să-ți păstrezi seria! 🔥',
    when,
    const NotificationDetails(
      android: AndroidNotificationDetails(
        'daily_reminder',
        'Reminder zilnic',
        channelDescription: 'Notificare zilnică pentru obiceiuri',
        importance: Importance.high,
        priority: Priority.high,
      ),
    ),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    uiLocalNotificationDateInterpretation:
        UILocalNotificationDateInterpretation.absoluteTime,
    matchDateTimeComponents: DateTimeComponents.time,
  );
}

// ---------------------------------------------------------------------- date

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class Habit {
  Habit({required this.id, required this.name, Set<String>? done})
      : done = done ?? <String>{};

  final String id;
  String name;
  final Set<String> done;

  bool get doneToday => done.contains(dayKey(DateTime.now()));

  int get streak {
    var d = DateTime.now();
    if (!done.contains(dayKey(d))) d = DateTime(d.year, d.month, d.day - 1);
    var n = 0;
    while (done.contains(dayKey(d))) {
      n++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return n;
  }

  int get best {
    if (done.isEmpty) return 0;
    final days = done.map(DateTime.parse).toList()..sort();
    var best = 1, cur = 1;
    for (var i = 1; i < days.length; i++) {
      final prev = days[i - 1];
      final expected = DateTime(prev.year, prev.month, prev.day + 1);
      if (days[i] == expected) {
        cur++;
        if (cur > best) best = cur;
      } else {
        cur = 1;
      }
    }
    return best;
  }

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'done': done.toList()};

  factory Habit.fromJson(Map<String, dynamic> j) => Habit(
        id: j['id'] as String,
        name: j['name'] as String,
        done: (j['done'] as List).cast<String>().toSet(),
      );
}

// ----------------------------------------------------------------------- app

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initNotifications();
  runApp(const HabitApp());
}

class HabitApp extends StatelessWidget {
  const HabitApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Obiceiuri',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: Colors.deepOrange,
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.deepOrange,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final List<Habit> _habits = [];
  TimeOfDay _reminder = const TimeOfDay(hour: 20, minute: 0);
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('habits');
    if (raw != null) {
      final list = jsonDecode(raw) as List;
      _habits.addAll(
          list.map((e) => Habit.fromJson(e as Map<String, dynamic>)));
    }
    _reminder = TimeOfDay(
      hour: p.getInt('rem_h') ?? 20,
      minute: p.getInt('rem_m') ?? 0,
    );
    await scheduleDaily(_reminder);
    setState(() => _loaded = true);
  }

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString(
        'habits', jsonEncode(_habits.map((h) => h.toJson()).toList()));
  }

  Future<void> _addHabit() async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Obicei nou'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(hintText: 'ex: Citit 20 de minute'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Anulează')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, c.text),
              child: const Text('Adaugă')),
        ],
      ),
    );
    if (name != null && name.trim().isNotEmpty) {
      setState(() => _habits.add(Habit(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          name: name.trim())));
      await _save();
    }
  }

  Future<void> _toggle(Habit h) async {
    final k = dayKey(DateTime.now());
    setState(() {
      if (!h.done.remove(k)) h.done.add(k);
    });
    await _save();
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _reminder);
    if (t == null) return;
    setState(() => _reminder = t);
    final p = await SharedPreferences.getInstance();
    await p.setInt('rem_h', t.hour);
    await p.setInt('rem_m', t.minute);
    await scheduleDaily(t);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Reminder setat zilnic la ${t.format(context)}')));
    }
  }

  Future<bool> _confirmDelete(Habit h) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ștergi obiceiul?'),
        content: Text('„${h.name}” și seria lui vor fi șterse.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Nu')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Șterge')),
        ],
      ),
    );
    return ok ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final doneCount = _habits.where((h) => h.doneToday).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Obiceiuri'),
        actions: [
          IconButton(
            tooltip: 'Ora reminderului',
            icon: const Icon(Icons.alarm),
            onPressed: _pickTime,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addHabit,
        icon: const Icon(Icons.add),
        label: const Text('Obicei'),
      ),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : _habits.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Nu ai niciun obicei încă.\nApasă „+ Obicei” ca să începi o serie! 🔥',
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: LinearProgressIndicator(
                              value: doneCount / _habits.length,
                              minHeight: 8,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text('$doneCount/${_habits.length} azi'),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        padding: const EdgeInsets.only(bottom: 96),
                        itemCount: _habits.length,
                        itemBuilder: (ctx, i) {
                          final h = _habits[i];
                          return Dismissible(
                            key: ValueKey(h.id),
                            direction: DismissDirection.endToStart,
                            confirmDismiss: (_) => _confirmDelete(h),
                            onDismissed: (_) {
                              setState(() => _habits.removeAt(i));
                              _save();
                            },
                            background: Container(
                              color: Colors.red,
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 24),
                              child:
                                  const Icon(Icons.delete, color: Colors.white),
                            ),
                            child: ListTile(
                              leading: Checkbox(
                                value: h.doneToday,
                                onChanged: (_) => _toggle(h),
                              ),
                              title: Text(
                                h.name,
                                style: TextStyle(
                                  decoration: h.doneToday
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              ),
                              subtitle: Text('Cea mai bună serie: ${h.best} zile'),
                              trailing: Text(
                                '🔥 ${h.streak}',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              onTap: () => _toggle(h),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
    );
  }
}
