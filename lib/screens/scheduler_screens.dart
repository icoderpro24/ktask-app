import 'package:flutter/material.dart';
import '../api.dart';
import '../main.dart';
import '../widgets.dart';

// ===================== SCHEDULERS LIST =====================
class SchedulersScreen extends StatefulWidget {
  const SchedulersScreen({super.key});
  @override
  State<SchedulersScreen> createState() => _SchedulersScreenState();
}

class _SchedulersScreenState extends State<SchedulersScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final r = await Api.schedulers();
      _items = (r['schedulers'] as List).cast<Map<String, dynamic>>();
      if (mounted) setState(() { _loading = false; _error = null; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _toggle(Map<String, dynamic> s) async {
    final newActive = (s['active'] ?? 0) != 1;
    try {
      await Api.toggleScheduler(int.parse(s['id'].toString()), newActive);
      _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.red));
    }
  }

  Future<void> _delete(Map<String, dynamic> s) async {
    final yes = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
      title: const Text('Delete scheduler?'),
      content: const Text('This stops future auto-created tasks from this schedule.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
      ],
    ));
    if (yes != true) return;
    try {
      await Api.deleteScheduler(int.parse(s['id'].toString()));
      _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Task Scheduler')),
      floatingActionButton: FloatingActionButton(
        backgroundColor: kBlue, foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        onPressed: () async {
          final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const CreateSchedulerScreen()));
          if (done == true) _load();
        },
        child: const Icon(Icons.add, size: 28),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54))))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: Responsive(child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
                    children: [
                      if (_items.isEmpty)
                        const Padding(padding: EdgeInsets.only(top: 80), child: Column(children: [
                          Icon(Icons.event_repeat, size: 54, color: Colors.black26),
                          SizedBox(height: 12),
                          Center(child: Text('No schedulers yet.\nTap + to create a recurring task.',
                              textAlign: TextAlign.center, style: TextStyle(color: Colors.black45))),
                        ])),
                      ..._items.map(_card),
                    ],
                  )),
                ),
    );
  }

  Widget _card(Map<String, dynamic> s) {
    final active = (s['active'] ?? 0) == 1;
    return Card(child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s['details']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 6),
          Row(children: [
            const Icon(Icons.person, size: 13, color: Colors.black38), const SizedBox(width: 3),
            Flexible(child: Text(s['assignee']?.toString() ?? '-', style: const TextStyle(fontSize: 12))),
          ]),
          const SizedBox(height: 3),
          Row(children: [
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: kBlue.withOpacity(.10), borderRadius: BorderRadius.circular(999)),
              child: Text(s['repeat_label']?.toString() ?? '', style: const TextStyle(fontSize: 11, color: kBlue, fontWeight: FontWeight.w600))),
            const SizedBox(width: 8),
            Text('Next: ${s['next_date'] ?? '-'}', style: const TextStyle(fontSize: 11, color: Colors.black45)),
          ]),
        ])),
        Column(children: [
          Switch(value: active, activeColor: const Color(0xFF16A34A), onChanged: (_) => _toggle(s)),
          InkWell(onTap: () => _delete(s), child: const Padding(padding: EdgeInsets.all(6),
              child: Icon(Icons.delete_outline, size: 20, color: Color(0xFFDC2626)))),
        ]),
      ]),
    ));
  }
}

// ===================== CREATE SCHEDULER =====================
class CreateSchedulerScreen extends StatefulWidget {
  const CreateSchedulerScreen({super.key});
  @override
  State<CreateSchedulerScreen> createState() => _CreateSchedulerScreenState();
}

class _CreateSchedulerScreenState extends State<CreateSchedulerScreen> {
  final _details = TextEditingController();
  final _dueDays = TextEditingController(text: '0');
  List<Map<String, dynamic>> _emps = [];
  Map<String, dynamic>? _emp;
  String _unit = 'DAY';
  int _value = 1;
  DateTime _start = DateTime.now();
  TimeOfDay? _assignTime, _dueTime;
  bool _active = true, _loading = true, _busy = false;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final e = await Api.employees();
      _emps = (e['employees'] as List).cast<Map<String, dynamic>>();
      setState(() => _loading = false);
    } catch (e) { setState(() { _error = e.toString(); _loading = false; }); }
  }

  String _two(int n) => n.toString().padLeft(2, '0');
  String? _fmtTime(TimeOfDay? t) => t == null ? null : '${_two(t.hour)}:${_two(t.minute)}:00';

  Future<void> _save() async {
    if (_emp == null || _details.text.trim().isEmpty) { setState(() => _error = 'Select employee and enter details'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      await Api.createScheduler(
        assignToId: int.parse(_emp!['id'].toString()),
        details: _details.text.trim(),
        repeatUnit: _unit, repeatValue: _value,
        startDate: '${_start.year}-${_two(_start.month)}-${_two(_start.day)}',
        assignTime: _fmtTime(_assignTime), dueTime: _fmtTime(_dueTime),
        dueDays: int.tryParse(_dueDays.text.trim()) ?? 0, active: _active,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Scheduler created ✓'), backgroundColor: Color(0xFF16A34A)));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New Scheduler')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Responsive(child: ListView(padding: const EdgeInsets.all(16), children: [
              _lbl('Assign To *'),
              InkWell(
                onTap: () async {
                  if (_emps.isEmpty) { setState(() => _error = 'No employees'); return; }
                  final sel = await showSearchPicker(context, title: 'Select Employee', items: _emps,
                      onToggleFavorite: (item) => Api.toggleFavorite(int.parse(item['id'].toString())));
                  if (sel != null) setState(() => _emp = sel);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.person_search), suffixIcon: Icon(Icons.search)),
                  child: Text(_emp?['name']?.toString() ?? 'Select employee',
                      style: TextStyle(color: _emp == null ? Colors.black38 : Colors.black87)),
                ),
              ),
              const SizedBox(height: 14),
              _lbl('Task Details *'),
              TextField(controller: _details, maxLines: 3, decoration: const InputDecoration(hintText: 'What needs to be done repeatedly?')),
              const SizedBox(height: 14),
              _lbl('Repeat Every'),
              Row(children: [
                SizedBox(width: 90, child: TextField(
                  keyboardType: TextInputType.number,
                  controller: TextEditingController(text: _value.toString())..selection = TextSelection.collapsed(offset: _value.toString().length),
                  onChanged: (v) => _value = int.tryParse(v) ?? 1,
                  decoration: const InputDecoration(isDense: true),
                )),
                const SizedBox(width: 10),
                Expanded(child: InputDecorator(
                  decoration: const InputDecoration(isDense: true),
                  child: DropdownButtonHideUnderline(child: DropdownButton<String>(
                    value: _unit, isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: 'DAY', child: Text('Day(s)')),
                      DropdownMenuItem(value: 'WEEK', child: Text('Week(s)')),
                      DropdownMenuItem(value: 'MONTH', child: Text('Month(s)')),
                      DropdownMenuItem(value: 'YEAR', child: Text('Year(s)')),
                    ],
                    onChanged: (v) => setState(() => _unit = v ?? 'DAY'),
                  )),
                )),
              ]),
              const SizedBox(height: 14),
              _lbl('Start Date'),
              InkWell(
                onTap: () async {
                  final d = await showDatePicker(context: context, initialDate: _start,
                      firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime(DateTime.now().year + 3));
                  if (d != null) setState(() => _start = d);
                },
                child: InputDecorator(
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.event)),
                  child: Text('${_start.day}/${_start.month}/${_start.year}'),
                ),
              ),
              const SizedBox(height: 14),
              _lbl('Due after (days from each creation)'),
              TextField(controller: _dueDays, keyboardType: TextInputType.number,
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.timelapse), hintText: '0 = same day')),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: _timeField('Assign Time', _assignTime, (t) => setState(() => _assignTime = t))),
                const SizedBox(width: 10),
                Expanded(child: _timeField('Due Time', _dueTime, (t) => setState(() => _dueTime = t))),
              ]),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Active', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                subtitle: const Text('Auto-create tasks on schedule', style: TextStyle(fontSize: 11)),
                value: _active, activeColor: const Color(0xFF16A34A),
                onChanged: (v) => setState(() => _active = v),
              ),
              if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: Colors.red))),
              const SizedBox(height: 16),
              SizedBox(height: 52, child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: kBlue),
                onPressed: _busy ? null : _save,
                icon: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.event_repeat),
                label: Text(_busy ? 'Saving…' : 'Create Scheduler', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              )),
            ])),
    );
  }

  Widget _timeField(String label, TimeOfDay? val, ValueChanged<TimeOfDay?> onSet) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _lbl(label),
          InkWell(
            onTap: () async {
              final t = await showTimePicker(context: context, initialTime: val ?? TimeOfDay.now());
              onSet(t);
            },
            child: InputDecorator(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.schedule), isDense: true),
              child: Text(val == null ? '--:--' : val.format(context),
                  style: TextStyle(color: val == null ? Colors.black38 : Colors.black87)),
            ),
          ),
        ],
      );

  Widget _lbl(String t) => Padding(padding: const EdgeInsets.only(bottom: 6),
      child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)));
}
