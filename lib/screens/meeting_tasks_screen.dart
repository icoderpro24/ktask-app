import 'package:flutter/material.dart';
import '../api.dart';
import '../main.dart';
import '../widgets.dart';

// Meeting (agenda) tasks assigned to me — view + mark done, like normal tasks.
// Embeddable body (used as a bottom-nav tab in HomeScreen).
class MeetingTasksTab extends StatefulWidget {
  const MeetingTasksTab({super.key});
  @override
  State<MeetingTasksTab> createState() => _MeetingTasksTabState();
}

class _MeetingTasksTabState extends State<MeetingTasksTab> {
  String _status = 'open';
  late Future<List<Map<String, dynamic>>> _f;

  @override
  void initState() {
    super.initState();
    _f = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final r = await Api.meetingTasks(status: _status);
    return ((r['meeting_tasks'] as List?) ?? []).cast<Map<String, dynamic>>();
  }

  void _reload() => setState(() => _f = _load());

  void _switch(String s) {
    if (_status == s) return;
    setState(() { _status = s; _f = _load(); });
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
        // Open (not started + running) / Archive (completed + dropped) toggle
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Row(children: [
            _seg('Open', 'open'),
            const SizedBox(width: 8),
            _seg('Archive', 'completed'),
          ]),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async => _reload(),
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _f,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return errorView(snap.error, () async => _reload());
                }
                final items = snap.data ?? [];
                if (items.isEmpty) {
                  return ListView(children: [
                    const SizedBox(height: 100),
                    Icon(Icons.event_available, size: 54, color: Colors.black.withOpacity(.15)),
                    const SizedBox(height: 10),
                    Center(child: Text(_status == 'open' ? 'No open meeting tasks' : 'No archived meeting tasks',
                        style: const TextStyle(color: Colors.black54, fontSize: 15))),
                  ]);
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) => _card(items[i]),
                );
              },
            ),
          ),
        ),
      ]);
  }

  Widget _seg(String label, String val) {
    final sel = _status == val;
    return Expanded(
      child: InkWell(
        onTap: () => _switch(val),
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: sel ? kBlue : const Color(0xFFEFF2F7),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(label, style: TextStyle(color: sel ? Colors.white : Colors.black54, fontWeight: FontWeight.bold, fontSize: 14)),
        ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> m) {
    final st = (m['status'] as Map?) ?? {'code': 'running', 'label': ''};
    final code = st['code'].toString();
    final crit = (m['criticality'] ?? '').toString();
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final changed = await Navigator.push<bool>(context,
            MaterialPageRoute(builder: (_) => MeetingTaskDetailScreen(task: m)));
        if (changed == true) _reload();
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(.05), blurRadius: 8, offset: const Offset(0, 2))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.groups, size: 14, color: kPurple),
            const SizedBox(width: 4),
            Expanded(child: Text(m['meeting_name']?.toString() ?? 'Meeting',
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: kPurple, fontWeight: FontWeight.w700))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: _statusColor(code).withOpacity(.12), borderRadius: BorderRadius.circular(999)),
              child: Text(st['label'].toString(), style: TextStyle(color: _statusColor(code), fontSize: 11, fontWeight: FontWeight.bold)),
            ),
          ]),
          const SizedBox(height: 6),
          Text(m['details']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: kInk)),
          const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.event, size: 13, color: Colors.black38),
            const SizedBox(width: 3),
            Text('Due ${_fmt(m['due_date'])}', style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
            const Spacer(),
            if (crit.isNotEmpty) _critChip(crit),
          ]),
        ]),
      ),
    );
  }
}

Color _statusColor(String code) {
  switch (code) {
    case 'overdue': return const Color(0xFFDC2626);
    case 'today': return const Color(0xFFD97706);
    case 'done': return const Color(0xFF16A34A);
    case 'hold': return const Color(0xFF64748B); // dropped
    default: return kBlue;
  }
}

Widget _critChip(String crit) {
  final c = crit.toLowerCase();
  Color col = c == 'high' ? const Color(0xFFDC2626) : (c == 'low' ? const Color(0xFF16A34A) : const Color(0xFFD97706));
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: col.withOpacity(.12), borderRadius: BorderRadius.circular(999)),
    child: Text(crit[0].toUpperCase() + crit.substring(1), style: TextStyle(color: col, fontSize: 11, fontWeight: FontWeight.w700)),
  );
}

String _fmt(dynamic dt) {
  if (dt == null || dt.toString().isEmpty) return '—';
  final d = DateTime.tryParse(dt.toString());
  if (d == null) return dt.toString();
  const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  return '${d.day} ${m[d.month - 1]} ${d.year}';
}

// ── Detail view for one meeting task (full text + Mark Done) ──────────────────
class MeetingTaskDetailScreen extends StatefulWidget {
  final Map<String, dynamic> task;
  const MeetingTaskDetailScreen({super.key, required this.task});
  @override
  State<MeetingTaskDetailScreen> createState() => _MeetingTaskDetailScreenState();
}

class _MeetingTaskDetailScreenState extends State<MeetingTaskDetailScreen> {
  bool _busy = false;
  Map<String, dynamic> get t => widget.task;

  Widget _row(IconData ic, String label, String value, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(ic, size: 18, color: color ?? Colors.black45),
          const SizedBox(width: 10),
          SizedBox(width: 96, child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.black54, fontWeight: FontWeight.w600))),
          Expanded(child: Text(value, style: TextStyle(fontSize: 13.5, color: color ?? Colors.black87, fontWeight: FontWeight.w600))),
        ]),
      );

  Future<void> _markDone() async {
    final remark = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Complete meeting task', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 12),
            TextField(controller: remark, decoration: const InputDecoration(hintText: 'Remark (optional)'), maxLines: 2),
            const SizedBox(height: 14),
            SizedBox(height: 50, width: double.infinity, child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A)),
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.check_circle),
              label: const Text('Mark Done', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            )),
          ]),
        )),
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      final res = await Api.meetingTaskDone(int.parse(t['agenda_id'].toString()), remark: remark.text.trim());
      if (mounted) {
        final m = res['message'];
        final msg = (m is String && m.trim().isNotEmpty) ? m : 'Sent for approval ✓';
        final pending = res['status']?.toString() == 'pending_approval';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(msg),
          backgroundColor: pending ? const Color(0xFFB45309) : const Color(0xFF16A34A)));
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.red));
      }
    }
  }

  Widget _statusBtn(String value, String label, IconData ic, Color color) {
    final current = (t['raw_status']?.toString() ?? '') == value;
    return OutlinedButton.icon(
      onPressed: (_busy || current) ? null : () => _setStatus(value, label),
      icon: Icon(ic, size: 18, color: current ? Colors.white : color),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        backgroundColor: current ? color : null,
        foregroundColor: current ? Colors.white : color,
        side: BorderSide(color: color.withOpacity(.5)),
      ),
    );
  }

  Future<void> _setStatus(String status, String label) async {
    if (status == 'dropped') {
      final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
        title: const Text('Drop this task?'),
        content: const Text('Mark this meeting task as Dropped? It will move to the Archive tab.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xFF64748B)),
              onPressed: () => Navigator.pop(context, true), child: const Text('Drop')),
        ],
      ));
      if (ok != true) return;
    }
    setState(() => _busy = true);
    try {
      await Api.meetingTaskStatus(int.parse(t['agenda_id'].toString()), status);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Status: $label'), backgroundColor: const Color(0xFF16A34A)));
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = (t['status'] as Map?) ?? {'code': 'running', 'label': ''};
    final code = st['code'].toString();
    final sc = _statusColor(code);
    final crit = (t['criticality'] ?? '').toString();
    // Finished items (completed or dropped) are history — no Mark Done button.
    final finished = code == 'done' || (t['raw_status']?.toString() == 'dropped');
    return Scaffold(
      appBar: AppBar(title: const Text('Meeting Task')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(color: sc.withOpacity(.12), borderRadius: BorderRadius.circular(999)),
            child: Text(st['label'].toString(), style: TextStyle(color: sc, fontSize: 13, fontWeight: FontWeight.bold)),
          ),
          const Spacer(),
          if (crit.isNotEmpty) _critChip(crit),
        ]),
        const SizedBox(height: 16),
        const Text('TASK', style: TextStyle(fontSize: 11, color: Colors.black38, fontWeight: FontWeight.w700, letterSpacing: .5)),
        const SizedBox(height: 6),
        SelectableText(t['details']?.toString() ?? '—',
            style: const TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600, color: kInk)),
        const SizedBox(height: 18),
        const Divider(height: 1),
        const SizedBox(height: 8),
        _row(Icons.groups, 'Meeting', t['meeting_name']?.toString() ?? '-', color: kPurple),
        _row(Icons.event, 'Due', _fmt(t['due_date']), color: code == 'overdue' ? const Color(0xFFDC2626) : null),
        if (t['completion_date'] != null)
          _row(Icons.check_circle, 'Completed', _fmt(t['completion_date']), color: const Color(0xFF16A34A)),
        const SizedBox(height: 24),
        if (!finished)
          SizedBox(height: 52, child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A)),
            onPressed: _busy ? null : _markDone,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check_circle),
            label: const Text('Mark as Done', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          )),
        const SizedBox(height: 20),
        const Text('SET STATUS', style: TextStyle(fontSize: 11, color: Colors.black38, fontWeight: FontWeight.w700, letterSpacing: .5)),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _statusBtn('not_started', 'Not Started', Icons.radio_button_unchecked, const Color(0xFF64748B)),
          _statusBtn('in_progress', 'In Progress', Icons.timelapse, kBlue),
          _statusBtn('completed', 'Completed', Icons.check_circle, const Color(0xFF16A34A)),
          _statusBtn('dropped', 'Dropped', Icons.cancel_outlined, const Color(0xFF64748B)),
        ]),
      ]),
    );
  }
}
