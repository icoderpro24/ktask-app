import 'package:flutter/material.dart';
import '../api.dart';
import '../main.dart';
import '../widgets.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() { super.initState(); _load(); Api.setNotifSeen(); }

  Future<void> _load() async {
    try {
      final r = await Api.notifications();
      _items = (r['notifications'] as List).cast<Map<String, dynamic>>();
      if (mounted) setState(() { _loading = false; _error = null; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  ({IconData icon, Color color}) _style(String type) {
    switch (type) {
      case 'task_assigned': return (icon: Icons.assignment_ind, color: kBlue);
      case 'reminder':      return (icon: Icons.notifications_active, color: const Color(0xFFB45309));
      case 'reschedule':    return (icon: Icons.event_repeat, color: const Color(0xFFD97706));
      case 'task_updated':  return (icon: Icons.edit, color: kPurple);
      case 'daily_digest':  return (icon: Icons.wb_sunny, color: const Color(0xFF16A34A));
      default:              return (icon: Icons.notifications, color: Colors.black54);
    }
  }

  Future<void> _clearAll() async {
    final yes = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
      title: const Text('Clear all notifications?'),
      content: const Text('This removes your notification history.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: () => Navigator.pop(context, true), child: const Text('Clear')),
      ],
    ));
    if (yes != true) return;
    try {
      await Api.clearNotifications();
      if (mounted) setState(() => _items = []);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (_items.isNotEmpty)
            TextButton.icon(
              onPressed: _clearAll,
              icon: const Icon(Icons.clear_all, size: 18, color: kRed),
              label: const Text('Clear', style: TextStyle(color: kRed, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54))))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: Responsive(child: _items.isEmpty
                      ? ListView(children: const [
                          SizedBox(height: 120),
                          Icon(Icons.notifications_off_outlined, size: 54, color: Colors.black26),
                          SizedBox(height: 12),
                          Center(child: Text('No notifications yet', style: TextStyle(color: Colors.black45))),
                        ])
                      : ListView.separated(
                          padding: const EdgeInsets.all(12),
                          itemCount: _items.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final n = _items[i];
                            final s = _style(n['event_type']?.toString() ?? '');
                            return Card(child: ListTile(
                              leading: CircleAvatar(backgroundColor: s.color.withOpacity(.13), child: Icon(s.icon, color: s.color, size: 20)),
                              title: Text(n['message']?.toString() ?? '-', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                const SizedBox(height: 3),
                                if ((n['sender'] ?? '').toString().isNotEmpty)
                                  Text('From ${n['sender']}', style: const TextStyle(fontSize: 12)),
                                Text(_fmt(n['created_at']), style: const TextStyle(fontSize: 11, color: Colors.black45)),
                              ]),
                              isThreeLine: (n['sender'] ?? '').toString().isNotEmpty,
                            ));
                          },
                        )),
                ),
    );
  }

  static String _fmt(dynamic dt) {
    if (dt == null) return '';
    final d = DateTime.tryParse(dt.toString());
    if (d == null) return dt.toString();
    final now = DateTime.now();
    final diff = now.difference(d);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} hr ago';
    if (diff.inDays < 7) return '${diff.inDays} day${diff.inDays > 1 ? 's' : ''} ago';
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }
}
