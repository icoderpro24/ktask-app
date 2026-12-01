import 'package:flutter/material.dart';
import '../api.dart';
import '../main.dart';
import '../widgets.dart';

/// Tasks that an assignee marked "Done" which are waiting for MY approval
/// (I am the assigner). Approve → task completes. Reject → sent back, stays open.
class ApprovalsScreen extends StatefulWidget {
  const ApprovalsScreen({super.key});
  @override
  State<ApprovalsScreen> createState() => _ApprovalsScreenState();
}

class _ApprovalsScreenState extends State<ApprovalsScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  Object? _error;
  final Set<int> _busy = {}; // task_ids being approved/rejected

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await Api.pendingApprovals();
      final list = (r['approvals'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      if (mounted) setState(() { _items = list; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e; _loading = false; });
    }
  }

  String _fmt(dynamic v) {
    if (v == null) return '';
    final d = DateTime.tryParse(v.toString());
    if (d == null) return '';
    const mon = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    int h = d.hour % 12; if (h == 0) h = 12;
    final ap = d.hour < 12 ? 'AM' : 'PM';
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${mon[d.month - 1]}, $h:$mm $ap';
  }

  Future<void> _approve(Map<String, dynamic> t) async {
    final id = int.parse(t['task_id'].toString());
    setState(() => _busy.add(id));
    try {
      final r = await Api.approveTask(id);
      if (!mounted) return;
      setState(() => _items.removeWhere((x) => x['task_id'].toString() == id.toString()));
      _snack(r['message']?.toString() ?? 'Approved ✓', const Color(0xFF16A34A));
    } catch (e) {
      if (mounted) { setState(() => _busy.remove(id)); _snack(e.toString(), Colors.red); }
    }
  }

  Future<void> _reject(Map<String, dynamic> t) async {
    final id = int.parse(t['task_id'].toString());
    final remark = await _askRemark();
    if (remark == null) return; // cancelled
    setState(() => _busy.add(id));
    try {
      final r = await Api.rejectTask(id, remark: remark);
      if (!mounted) return;
      setState(() => _items.removeWhere((x) => x['task_id'].toString() == id.toString()));
      _snack(r['message']?.toString() ?? 'Sent back', const Color(0xFFB45309));
    } catch (e) {
      if (mounted) { setState(() => _busy.remove(id)); _snack(e.toString(), Colors.red); }
    }
  }

  Future<String?> _askRemark() async {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Send back to assignee?'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLines: 2,
          decoration: const InputDecoration(hintText: 'Reason (optional) — e.g. incomplete, redo…'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB45309)),
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Send back'),
          ),
        ],
      ),
    );
  }

  void _snack(String msg, Color bg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: bg));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Approvals', style: TextStyle(fontWeight: FontWeight.w800))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: _loading
            ? const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()))
            : _error != null
                ? errorView(_error, _load)
                : _items.isEmpty
                    ? ListView(children: const [
                        SizedBox(height: 120),
                        Icon(Icons.task_alt, size: 56, color: Color(0xFFCBD5E1)),
                        SizedBox(height: 12),
                        Center(child: Text('No pending approvals', style: TextStyle(color: kMuted, fontWeight: FontWeight.w600))),
                        SizedBox(height: 6),
                        Center(child: Text('When someone marks a task you assigned as done,\nit shows up here for your approval.',
                            textAlign: TextAlign.center, style: TextStyle(color: kMuted, fontSize: 12))),
                      ])
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (_, i) => _card(_items[i]),
                      ),
      ),
    );
  }

  Widget _card(Map<String, dynamic> t) {
    final id = int.parse(t['task_id'].toString());
    final busy = _busy.contains(id);
    final owner = (t['owner'] ?? '—').toString();
    final details = (t['details'] ?? '').toString();
    final requested = _fmt(t['requested_at']);
    final due = _fmt(t['due_date']);
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(details, style: const TextStyle(fontWeight: FontWeight.w700, color: kInk, fontSize: 14.5)),
        const SizedBox(height: 8),
        Row(children: [
          const Icon(Icons.person_outline, size: 15, color: kMuted),
          const SizedBox(width: 4),
          Expanded(child: Text('Done by $owner', style: const TextStyle(color: kMuted, fontSize: 12.5))),
        ]),
        if (requested.isNotEmpty) Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(children: [
            const Icon(Icons.schedule, size: 15, color: kMuted),
            const SizedBox(width: 4),
            Text('Marked done: $requested', style: const TextStyle(color: kMuted, fontSize: 12)),
          ]),
        ),
        if (due.isNotEmpty) Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Row(children: [
            const Icon(Icons.event, size: 15, color: kMuted),
            const SizedBox(width: 4),
            Text('Due: $due', style: const TextStyle(color: kMuted, fontSize: 12)),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: busy ? null : () => _reject(t),
            icon: const Icon(Icons.undo, size: 18),
            label: const Text('Send back'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFB45309),
              side: const BorderSide(color: Color(0xFFFCD9A8)),
              padding: const EdgeInsets.symmetric(vertical: 10),
            ),
          )),
          const SizedBox(width: 10),
          Expanded(child: FilledButton.icon(
            onPressed: busy ? null : () => _approve(t),
            icon: busy
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check_circle, size: 18),
            label: const Text('Approve'),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF16A34A),
              padding: const EdgeInsets.symmetric(vertical: 10),
            ),
          )),
        ]),
      ]),
    );
  }
}
