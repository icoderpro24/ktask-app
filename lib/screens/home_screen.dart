import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../api.dart';
import '../main.dart';
import '../widgets.dart';
import 'login_screen.dart';
import 'create_task_screen.dart';
import 'manage_screens.dart';
import 'edit_task_screen.dart';
import 'scheduler_screens.dart';
import 'notifications_screen.dart';
import 'approvals_screen.dart';
import 'comments_screen.dart';
import 'applock_settings_screen.dart';
import 'meeting_tasks_screen.dart';
import '../push.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  int _unread = 0;
  int _pendingApprovals = 0;

  @override
  void initState() {
    super.initState();
    _loadUnread();
    _loadApprovals();
    // Pull latest profile (photo/name) from server so web-side changes sync in.
    Api.refreshMe().then((_) { if (mounted) setState(() {}); });
    // Notification tap → open a tab (My Tasks / Meeting) or a specific task.
    _applyRequestedTab();
    _openRequestedTask();
    _openRequestedApproval();
    Push.requestedTab.addListener(_applyRequestedTab);
    Push.requestedTaskId.addListener(_openRequestedTask);
    Push.requestedApproval.addListener(_openRequestedApproval);
    _checkForUpdate();
  }

  // Prompt an in-app update when a newer build is published (Play internal/prod).
  Future<void> _checkForUpdate() async {
    try {
      // Read the REAL installed build number at runtime so the prompt can never
      // fire on a false mismatch. (Previously this used a hardcoded constant
      // that drifted below the published build, so the dialog showed forever.)
      int installed = kBuildNumber;
      try {
        final info = await PackageInfo.fromPlatform();
        installed = int.tryParse(info.buildNumber) ?? kBuildNumber;
      } catch (_) {}
      final r = await Api.appVersion();
      final latest = int.tryParse((r['latest'] ?? 0).toString()) ?? 0;
      if (latest <= installed || !mounted) return;
      final url = (r['url'] ?? '').toString();
      final mandatory = r['mandatory'] == true || r['mandatory'] == 1;
      final notes = (r['notes'] ?? '').toString();
      await showDialog(
        context: context,
        barrierDismissible: !mandatory,
        builder: (_) => AlertDialog(
          title: const Text('Update available'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('A newer version of Kiran Task Manager is available.'),
            if (notes.isNotEmpty) ...[const SizedBox(height: 8), Text(notes, style: const TextStyle(fontSize: 13, color: Colors.black54))],
          ]),
          actions: [
            if (!mandatory) TextButton(onPressed: () => Navigator.pop(context), child: const Text('Later')),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: kBlue),
              onPressed: () async {
                if (url.isNotEmpty) {
                  try { await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication); } catch (_) {}
                }
                if (mounted && !mandatory) Navigator.pop(context);
              },
              icon: const Icon(Icons.system_update),
              label: const Text('Update'),
            ),
          ],
        ),
      );
    } catch (_) { /* offline / check failed → skip silently */ }
  }

  void _applyRequestedTab() {
    final t = Push.requestedTab.value;
    if (t >= 0 && mounted) {
      setState(() => _tab = t);
      Push.requestedTab.value = -1; // consume
    }
  }

  // A task-specific notification was tapped → open that task's detail.
  Future<void> _openRequestedTask() async {
    final tid = Push.requestedTaskId.value;
    if (tid <= 0 || !mounted) return;
    Push.requestedTaskId.value = -1; // consume
    try {
      final r = await Api.taskById(tid);
      final task = r['task'];
      if (task is Map && mounted) {
        Navigator.push(context, MaterialPageRoute(
            builder: (_) => TaskDetailScreen(
                  task: Map<String, dynamic>.from(task),
                  onChanged: () { if (mounted) setState(() {}); },
                )));
        return;
      }
    } catch (_) { /* fall through */ }
    if (mounted) setState(() => _tab = 1); // fallback → My Tasks
  }

  // An approval-request notification was tapped → open the Approvals screen so
  // the assigner can approve/reject the completion right away.
  Future<void> _openRequestedApproval() async {
    final v = Push.requestedApproval.value;
    if (v < 0 || !mounted) return;
    Push.requestedApproval.value = -1; // consume
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const ApprovalsScreen()));
    _loadApprovals();
    if (mounted) setState(() {}); // a task may have been approved → refresh lists
  }

  @override
  void dispose() {
    Push.requestedTab.removeListener(_applyRequestedTab);
    Push.requestedTaskId.removeListener(_openRequestedTask);
    Push.requestedApproval.removeListener(_openRequestedApproval);
    super.dispose();
  }

  Future<void> _loadUnread() async {
    try {
      final r = await Api.notifications();
      final list = (r['notifications'] as List).cast<Map<String, dynamic>>();
      final seen = await Api.notifLastSeen();
      int count = 0;
      for (final n in list) {
        final t = DateTime.tryParse((n['created_at'] ?? '').toString());
        if (t != null && (seen == null || t.isAfter(seen))) count++;
      }
      if (mounted) setState(() => _unread = count);
    } catch (_) {}
  }

  Future<void> _openNotifications() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationsScreen()));
    _loadUnread(); // badge clears after viewing
  }

  // How many tasks people marked done are waiting for MY approval (assigner).
  Future<void> _loadApprovals() async {
    try {
      final r = await Api.pendingApprovals();
      if (mounted) setState(() => _pendingApprovals = int.tryParse((r['count'] ?? 0).toString()) ?? 0);
    } catch (_) {}
  }

  Future<void> _openApprovals() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const ApprovalsScreen()));
    _loadApprovals();
    if (mounted) setState(() {}); // a task may have been approved → refresh lists
  }

  Future<void> _logout() async {
    await Api.logout();
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  Future<void> _go(Widget screen) async {
    Navigator.pop(context); // close drawer
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) setState(() {});
  }

  Widget _drawerItem(IconData ic, String label, VoidCallback onTap, {Color? color}) => ListTile(
        leading: Icon(ic, color: color ?? kInk, size: 22),
        title: Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: color ?? kInk)),
        onTap: onTap,
        visualDensity: VisualDensity.compact,
      );

  Widget _buildDrawer(BuildContext context) {
    final name = (Api.user?['name'] ?? 'User').toString();
    final role = (Api.user?['role'] ?? '').toString().replaceAll('_', ' ');
    final photo = Api.user?['photo'];
    return Drawer(
      child: Column(children: [
        // Header — logo/photo + name + role
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(20, 60, 20, 22),
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [kBlue, kIndigo], begin: Alignment.topLeft, end: Alignment.bottomRight),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              radius: 32, backgroundColor: Colors.white,
              backgroundImage: photo != null ? NetworkImage(photo.toString()) : const AssetImage('assets/icon.png') as ImageProvider,
            ),
            const SizedBox(height: 12),
            Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
            if (role.isNotEmpty)
              Text(role.toUpperCase(), style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600)),
          ]),
        ),
        Expanded(child: ListView(padding: EdgeInsets.zero, children: [
          _drawerItem(Icons.person_outline, 'My Profile', () => _go(const ProfileScreen())),
          if (Api.isAdmin) _drawerItem(Icons.insights, 'Team Performance', () => _go(const TeamPerformanceScreen())),
          _drawerItem(Icons.fact_check_outlined,
              _pendingApprovals > 0 ? 'Approvals ($_pendingApprovals)' : 'Approvals',
              () => _go(const ApprovalsScreen()),
              color: _pendingApprovals > 0 ? const Color(0xFFB45309) : null),
          _drawerItem(Icons.event_repeat, 'Task Scheduler', () => _go(const SchedulersScreen())),
          if (Api.canAddEmployee) _drawerItem(Icons.person_add_alt, 'Add Employee', () => _go(const AddEmployeeScreen())),
          if (Api.canAddEmployee) _drawerItem(Icons.add_business, 'Add Vendor', () => _go(const AddVendorScreen())),
          const Divider(),
          _drawerItem(Icons.lock_outline, 'App Lock', () => _go(const AppLockSettingsScreen())),
          _drawerItem(Icons.privacy_tip_outlined, 'Privacy Policy', () async {
            Navigator.pop(context);
            try {
              await launchUrl(Uri.parse('https://thekirangroup.org/Anroidapp/'),
                  mode: LaunchMode.externalApplication);
            } catch (_) {}
          }),
          _drawerItem(Icons.logout, 'Logout', () { Navigator.pop(context); _logout(); }, color: kRed),
        ])),
        const Padding(padding: EdgeInsets.only(bottom: 16),
            child: Text('Kiran Task Manager', style: TextStyle(color: Colors.black38, fontSize: 12))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      drawer: _buildDrawer(context),
      appBar: AppBar(
        titleSpacing: 12,
        title: Row(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/icon.png', height: 30, width: 30),
          const SizedBox(width: 8),
          const Flexible(child: Text('Kiran Task Manager',
              overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w800))),
        ]),
        actions: [
          IconButton(
            onPressed: _openApprovals,
            tooltip: 'Approvals',
            icon: Badge(
              isLabelVisible: _pendingApprovals > 0,
              label: Text('$_pendingApprovals'),
              backgroundColor: const Color(0xFFB45309),
              child: const Icon(Icons.fact_check_outlined),
            ),
          ),
          IconButton(
            onPressed: _openNotifications,
            tooltip: 'Notifications',
            icon: Badge(
              isLabelVisible: _unread > 0,
              label: Text('$_unread'),
              backgroundColor: kRed,
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: _tab == 0
          ? const DashboardTab()
          : _tab == 1
              ? const TasksTab()
              : const MeetingTasksTab(),
      floatingActionButton: FloatingActionButton(
        backgroundColor: kBlue,
        foregroundColor: Colors.white,
        elevation: 3,
        highlightElevation: 6,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        tooltip: 'New Task',
        onPressed: () async {
          final done = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const CreateTaskScreen()));
          if (done == true) setState(() {}); // refresh tabs on return
        },
        child: const Icon(Icons.add, color: Colors.white, size: 28),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'Dashboard'),
          NavigationDestination(icon: Icon(Icons.task_outlined), selectedIcon: Icon(Icons.task), label: 'My Tasks'),
          NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: 'Meeting'),
        ],
      ),
    );
  }
}

// ================= DASHBOARD =================
class DashboardTab extends StatefulWidget {
  const DashboardTab({super.key});
  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  Map<String, dynamic>? _data;
  Object? _error;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    // Silent auto-refresh so the dashboard stays live without a spinner.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load(silent: true));
  }

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

  Future<void> _load({bool silent = false}) async {
    try {
      final d = await Api.dashboard();
      if (!mounted) return;
      setState(() { _data = d; _error = null; });
    } catch (e) {
      if (!mounted) return;
      if (_data == null) setState(() => _error = e); // keep showing old data on a silent failure
    }
  }

  Future<void> _reload() => _load();

  @override
  Widget build(BuildContext context) {
    if (_data == null && _error != null) return errorView(_error, _reload);
    if (_data == null) return const Center(child: CircularProgressIndicator());
    final d = _data!;
    final s = d['stats'] as Map;
    final needs = (d['needs_attention'] as List).cast<Map<String, dynamic>>();
    final mine = (d['my_tasks'] as List).cast<Map<String, dynamic>>();
    final byme = (d['assigned_by_me'] as List).cast<Map<String, dynamic>>();
    return RefreshIndicator(
      onRefresh: _reload,
      child: Responsive(child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Row(children: [
                _stat(context, 'Open', s['open'], Icons.assignment, kBlue, 'open'),
                _stat(context, 'Due Today', s['today'], Icons.today, const Color(0xFF16A34A), 'today'),
              ]),
              Row(children: [
                _stat(context, 'Overdue', s['overdue'], Icons.error_outline, const Color(0xFFDC2626), 'overdue'),
                _stat(context, 'On Hold', s['hold'], Icons.pause_circle_outline, kPurple, 'hold'),
              ]),
              const SizedBox(height: 8),
              _section('Needs Attention', needs, empty: 'All clear 🎉', onChanged: _reload),
              _section('My Tasks', mine, empty: 'No pending tasks 🎉', onChanged: _reload),
              _section('Assigned by Me', byme, empty: 'Nothing pending', onChanged: _reload),
              const SizedBox(height: 80),
            ],
          )),
    );
  }

  Widget _stat(BuildContext context, String label, dynamic n, IconData ic, Color c, String status) => Expanded(
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute(
              builder: (_) => TaskListScreen(title: label, status: status),
            )).then((_) => _reload()),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Container(width: 42, height: 42, decoration: BoxDecoration(color: c.withOpacity(.12), borderRadius: BorderRadius.circular(12)), child: Icon(ic, color: c, size: 20)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${n ?? 0}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                    Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54)),
                  ]),
                ),
                const Icon(Icons.chevron_right, size: 16, color: Colors.black26),
              ]),
            ),
          ),
        ),
      );

  Widget _section(String title, List<Map<String, dynamic>> items, {required String empty, required VoidCallback onChanged}) => Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 6), child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15))),
            if (items.isEmpty)
              Padding(padding: const EdgeInsets.all(16), child: Text(empty, style: const TextStyle(color: Colors.black45)))
            else
              ...items.map((t) => TaskTile(task: t, onChanged: onChanged)),
          ]),
        ),
      );
}

// ================= TASKS =================
class TasksTab extends StatefulWidget {
  const TasksTab({super.key});
  @override
  State<TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends State<TasksTab> {
  String _scope = 'all';
  String _status = 'open';
  late Future<Map<String, dynamic>> _f;
  @override
  void initState() { super.initState(); _f = Api.tasks(scope: _scope, status: _status); }
  void _reload() {
    setState(() => _f = Api.tasks(scope: _scope, status: _status));
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
        child: Row(children: [
          Expanded(child: _dropdown(
            label: 'Show',
            value: _scope,
            items: const {'all': 'All Tasks', 'mine': 'My Tasks', 'byme': 'Assigned by Me'},
            color: kBlue,
            onChanged: (v) { setState(() => _scope = v); _reload(); },
          )),
          const SizedBox(width: 10),
          Expanded(child: _dropdown(
            label: 'Status',
            value: _status,
            items: const {'all': 'All', 'open': 'Open', 'overdue': 'Overdue', 'completed': 'Completed'},
            color: kPurple,
            onChanged: (v) { setState(() => _status = v); _reload(); },
          )),
        ]),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: () async { _reload(); await _f; },
          child: FutureBuilder<Map<String, dynamic>>(
            future: _f,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              if (snap.hasError) return errorView(snap.error, () async => _reload());
              final tasks = (snap.data!['tasks'] as List).cast<Map<String, dynamic>>();
              if (tasks.isEmpty) return const Center(child: Text('No tasks found', style: TextStyle(color: Colors.black45)));
              return Responsive(child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  Card(child: Column(children: tasks.map((t) => TaskTile(task: t, onChanged: _reload)).toList())),
                  const SizedBox(height: 80),
                ],
              ));
            },
          ),
        ),
      ),
    ]);
  }

  Widget _dropdown({
    required String label,
    required String value,
    required Map<String, String> items,
    required Color color,
    required ValueChanged<String> onChanged,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFD1D5DB)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: 1.5),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          isDense: true,
          icon: Icon(Icons.keyboard_arrow_down, color: color),
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.black87),
          items: items.entries
              .map((e) => DropdownMenuItem<String>(value: e.key, child: Text(e.value)))
              .toList(),
          onChanged: (v) { if (v != null) onChanged(v); },
        ),
      ),
    );
  }
}

// ================= shared task tile =================
class TaskTile extends StatelessWidget {
  final Map<String, dynamic> task;
  final VoidCallback onChanged;
  const TaskTile({super.key, required this.task, required this.onChanged});

  Color _statusColor(String code) {
    switch (code) {
      case 'overdue': return const Color(0xFFDC2626);
      case 'today': return const Color(0xFFD97706);
      case 'hold': return const Color(0xFF64748B);
      case 'delayed': return const Color(0xFFC2410C);
      case 'done': return const Color(0xFF16A34A);
      default: return kBlue;
    }
  }

  Future<void> _act(BuildContext context, Future<Map<String, dynamic>> Function() call, String ok, {bool useServerMsg = false}) async {
    try {
      final res = await call();
      String msg = ok;
      Color bg = const Color(0xFF16A34A);
      if (useServerMsg) {
        final m = res['message'];
        if (m is String && m.trim().isNotEmpty) msg = m;
        // A completion that still needs the assigner's approval → amber, not green.
        if (res['status']?.toString() == 'pending_approval') bg = const Color(0xFFB45309);
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: bg));
      }
      onChanged();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = (task['status'] as Map);
    final code = st['code'].toString();
    final id = int.parse(task['task_id'].toString());
    final owner = task['owner']?.toString();
    final assigner = task['assigner']?.toString();
    final rc = int.tryParse((task['reminder_count'] ?? 0).toString()) ?? 0;
    final myId = int.tryParse((Api.user?['id'] ?? 0).toString()) ?? 0;
    final assignerId = int.tryParse((task['assigner_id'] ?? 0).toString()) ?? 0;
    final assigntoId = int.tryParse((task['assignto_id'] ?? 0).toString()) ?? 0;
    // I can edit/reschedule/delete a task only if I assigned it, or (as admin)
    // it's someone else's task — NOT a task given TO me by someone else.
    final canManage = (assignerId != 0 && assignerId == myId) ||
        (Api.isAdmin && assigntoId != myId);
    // Who is this task between? Show the *other* person + direction.
    final iAmAssignee = assigntoId != 0 && assigntoId == myId;
    String personLabel; IconData personIcon; Color personColor;
    if (iAmAssignee && assignerId != 0 && assignerId != myId) {
      personLabel = 'From: ${assigner ?? '-'}'; personIcon = Icons.call_received; personColor = const Color(0xFF7C3AED);
    } else if (!iAmAssignee && owner != null) {
      personLabel = 'To: $owner'; personIcon = Icons.call_made; personColor = kBlue;
    } else {
      personLabel = 'Self task'; personIcon = Icons.person; personColor = Colors.black45;
    }
    return Dismissible(
      key: ValueKey('task_$id'),
      background: _swipeBg(Alignment.centerLeft, const Color(0xFF16A34A), Icons.check_circle, 'Done'),
      secondaryBackground: _swipeBg(Alignment.centerRight, const Color(0xFFDC2626), Icons.delete, 'Delete'),
      confirmDismiss: (dir) => _onSwipe(context, dir, id, code, canManage),
      child: ListTile(
      title: Text(task['details']?.toString() ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 5),
        Row(children: [
          Icon(personIcon, size: 13, color: personColor), const SizedBox(width: 3),
          Flexible(child: Text(personLabel, style: TextStyle(fontSize: 12, color: personColor, fontWeight: FontWeight.w600))),
        ]),
        const SizedBox(height: 3),
        Row(children: [
          const Icon(Icons.play_circle_outline, size: 12, color: Colors.black38),
          const SizedBox(width: 3),
          Text('Assigned ${_fmt(task['assign_date'])}', style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
        ]),
        Row(children: [
          const Icon(Icons.event, size: 13, color: Colors.black38),
          const SizedBox(width: 3),
          Text('Due ${_fmt(task['due_date'])}', style: const TextStyle(fontSize: 11.5, color: Colors.black54)),
          const SizedBox(width: 10),
          if (rc > 0) ...[const Icon(Icons.notifications_active, size: 12, color: Color(0xFFB45309)), Text(' $rc', style: const TextStyle(fontSize: 12, color: Color(0xFFB45309)))],
        ]),
        // Read receipt — shown to the assigner (task given to someone else)
        if (!iAmAssignee && assigntoId != 0) ...[
          const SizedBox(height: 3),
          Row(children: [
            Icon(task['seen_at'] != null ? Icons.done_all : Icons.done,
                size: 13, color: task['seen_at'] != null ? kBlue : Colors.black38),
            const SizedBox(width: 3),
            Text(
              task['seen_at'] != null
                  ? 'Seen${task['seen_via'] != null ? ' · ${task['seen_via']}' : ''}'
                  : 'Delivered',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                  color: task['seen_at'] != null ? kBlue : Colors.black45),
            ),
          ]),
        ],
      ]),
      trailing: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: _statusColor(code).withOpacity(.12), borderRadius: BorderRadius.circular(999)),
          child: Text(st['label'].toString(), style: TextStyle(color: _statusColor(code), fontSize: 11, fontWeight: FontWeight.bold)),
        ),
      ]),
      onTap: () {
        if (iAmAssignee) Api.markSeen(id); // I'm the assignee → mark this task read
        // Open the full detail view (list text is truncated for long tasks).
        Navigator.push(context, MaterialPageRoute(
            builder: (_) => TaskDetailScreen(task: task, onChanged: onChanged)));
      },
      ),
    );
  }

  Widget _swipeBg(Alignment align, Color color, IconData ic, String label) => Container(
        color: color.withOpacity(.12),
        alignment: align,
        padding: const EdgeInsets.symmetric(horizontal: 22),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ic, color: color, size: 22),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.bold)),
        ]),
      );

  // Right swipe (startToEnd) → mark Done. Left swipe (endToStart) → delete (assigner/admin only).
  Future<bool> _onSwipe(BuildContext context, DismissDirection dir, int id, String code, bool canManage) async {
    if (dir == DismissDirection.startToEnd) {
      if (code == 'done') {
        if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Already completed')));
        return false;
      }
      await _act(context, () => Api.taskDone(id), 'Done ✓', useServerMsg: true);
      return false; // reload removes it from open lists
    }
    if (!canManage) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Only the person who assigned this task can delete it')));
      }
      return false;
    }
    final yes = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete task?'),
        content: const Text('This will permanently remove the task. This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true) return false;
    try {
      await Api.taskDelete(id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Task deleted'), backgroundColor: Color(0xFF16A34A)));
      }
      onChanged();
      return true;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.red));
      }
      return false;
    }
  }

  void _showActions(BuildContext context, int id, String code, bool canManage) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const SizedBox(height: 6),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: const Color(0xFFD1D5DB), borderRadius: BorderRadius.circular(999))),
          const SizedBox(height: 6),
          if (code != 'done')
            ListTile(leading: const Icon(Icons.check_circle, color: Color(0xFF16A34A)), title: const Text('Mark as Done'),
                onTap: () { Navigator.pop(context); _completeTask(context, id); }),
          if (task['proof_photo'] != null)
            ListTile(leading: const Icon(Icons.photo_camera_back, color: Color(0xFF16A34A)), title: const Text('View Completion Proof'),
                onTap: () { Navigator.pop(context); _viewProof(context, task['proof_photo'].toString()); }),
          ListTile(leading: const Icon(Icons.forum_outlined, color: Color(0xFF0891B2)), title: const Text('Comments'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(context, MaterialPageRoute(
                  builder: (_) => CommentsScreen(taskId: id, taskTitle: task['details']?.toString() ?? 'Task')));
              }),
          // Assigner / admin only — a task someone else gave you is Done-only.
          if (canManage) ...[
            ListTile(leading: const Icon(Icons.notifications_active, color: kBlue), title: const Text('Send Reminder'),
                onTap: () { Navigator.pop(context); _act(context, () => Api.taskReminder(id), 'Reminder sent ✓'); }),
            if (code != 'done' && code != 'hold')
              ListTile(leading: const Icon(Icons.pause_circle, color: Color(0xFF64748B)), title: const Text('Put on Hold'),
                  onTap: () async { Navigator.pop(context); final r = await _askRemark(context); if (r != null) _act(context, () => Api.taskHold(id, r), 'Task on hold'); }),
            if (code != 'done')
              ListTile(leading: const Icon(Icons.swap_horiz, color: Color(0xFF0891B2)), title: const Text('Reassign'),
                  onTap: () async { Navigator.pop(context); await _reassign(context, id); }),
            const Divider(height: 1),
            ListTile(leading: const Icon(Icons.edit, color: Color(0xFF7C3AED)), title: const Text('Edit Task'),
                onTap: () async {
                  Navigator.pop(context);
                  final changed = await Navigator.push<bool>(context,
                      MaterialPageRoute(builder: (_) => EditTaskScreen(task: task)));
                  if (changed == true) onChanged();
                }),
            if (code != 'done')
              ListTile(leading: const Icon(Icons.event_repeat, color: Color(0xFFD97706)), title: const Text('Set Next Due Date'),
                  onTap: () async { Navigator.pop(context); await _pickAndReschedule(context, id); }),
            ListTile(leading: const Icon(Icons.delete_outline, color: Color(0xFFDC2626)), title: const Text('Delete Task'),
                onTap: () async {
                  Navigator.pop(context);
                  final ok = await _onSwipe(context, DismissDirection.endToStart, id, code, true);
                  if (ok) onChanged();
                }),
          ],
          const SizedBox(height: 8),
        ]),
        ),
      ),
    );
  }

  // Mark done with an optional completion-proof photo + remark.
  Future<void> _completeTask(BuildContext context, int id) async {
    final remark = TextEditingController();
    String? imgB64;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: StatefulBuilder(builder: (ctx, setSheet) => SafeArea(child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Complete Task', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 12),
            TextField(controller: remark, decoration: const InputDecoration(hintText: 'Completion note (optional)'), maxLines: 2),
            const SizedBox(height: 12),
            if (imgB64 != null)
              ClipRRect(borderRadius: BorderRadius.circular(10),
                child: Image.memory(base64Decode(imgB64!), height: 140, width: double.infinity, fit: BoxFit.cover))
            else
              OutlinedButton.icon(
                onPressed: () async {
                  final src = await showModalBottomSheet<ImageSource>(context: ctx, builder: (sc) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
                    ListTile(leading: const Icon(Icons.photo_camera, color: kBlue), title: const Text('Take Photo'), onTap: () => Navigator.pop(sc, ImageSource.camera)),
                    ListTile(leading: const Icon(Icons.photo_library, color: kPurple), title: const Text('Gallery'), onTap: () => Navigator.pop(sc, ImageSource.gallery)),
                  ])));
                  if (src == null) return;
                  final x = await ImagePicker().pickImage(source: src, maxWidth: 1024, maxHeight: 1024, imageQuality: 75);
                  if (x != null) { final b = await x.readAsBytes(); setSheet(() => imgB64 = base64Encode(b)); }
                },
                icon: const Icon(Icons.add_a_photo), label: const Text('Add proof photo (optional)'),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
              ),
            if (imgB64 != null)
              TextButton.icon(onPressed: () => setSheet(() => imgB64 = null), icon: const Icon(Icons.close, size: 16), label: const Text('Remove photo')),
            const SizedBox(height: 12),
            SizedBox(height: 50, width: double.infinity, child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A)),
              onPressed: () {
                Navigator.pop(ctx);
                _act(context, () => Api.taskDone(id, remark: remark.text.trim(), imageBase64: imgB64), 'Done ✓', useServerMsg: true);
              },
              icon: const Icon(Icons.check_circle), label: const Text('Mark Done', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            )),
          ]),
        ))),
      ),
    );
  }

  void _viewProof(BuildContext context, String url) {
    showDialog(context: context, builder: (_) => Dialog(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        AppBar(title: const Text('Completion Proof'), automaticallyImplyLeading: false,
          actions: [IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close))]),
        Flexible(child: InteractiveViewer(child: Image.network(url,
          errorBuilder: (_, __, ___) => const Padding(padding: EdgeInsets.all(30), child: Text('Could not load image'))))),
      ]),
    ));
  }

  Future<void> _reassign(BuildContext context, int id) async {
    try {
      final e = await Api.employees();
      final emps = (e['employees'] as List).cast<Map<String, dynamic>>();
      if (!context.mounted || emps.isEmpty) return;
      final sel = await showSearchPicker(context, title: 'Reassign to', items: emps,
          onToggleFavorite: (item) => Api.toggleFavorite(int.parse(item['id'].toString())));
      if (sel == null) return;
      await _act(context, () => Api.reassignTask(id, int.parse(sel['id'].toString())), 'Reassigned to ${sel['name']} ✓');
    } catch (err) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err.toString()), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _pickAndReschedule(BuildContext context, int id) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
      helpText: 'Select new due date',
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now),
      helpText: 'Select time',
    );
    if (!context.mounted) return;
    final dt = DateTime(date.year, date.month, date.day, time?.hour ?? 18, time?.minute ?? 0);
    String two(int n) => n.toString().padLeft(2, '0');
    final fmt = '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}:00';
    await _act(context, () => Api.taskReschedule(id, fmt), 'New due date set ✓');
  }

  Future<String?> _askRemark(BuildContext context) async {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Hold remark'),
        content: TextField(controller: c, decoration: const InputDecoration(hintText: 'Reason')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, c.text.trim()), child: const Text('Hold')),
        ],
      ),
    );
  }

  static String _fmt(dynamic dt) {
    if (dt == null) return '—';
    final d = DateTime.tryParse(dt.toString());
    if (d == null) return dt.toString();
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  // Date + time — used on the detail screen where the exact time matters.
  static String _fmtDT(dynamic dt) {
    if (dt == null) return '—';
    final d = DateTime.tryParse(dt.toString());
    if (d == null) return dt.toString();
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    String two(int n) => n.toString().padLeft(2, '0');
    final h = d.hour == 0 ? 12 : (d.hour > 12 ? d.hour - 12 : d.hour);
    final ap = d.hour >= 12 ? 'PM' : 'AM';
    return '${d.day} ${m[d.month - 1]} ${d.year}, $h:${two(d.minute)} $ap';
  }
}

// Renders text with tappable links (URLs, www., emails, phone numbers) while
// keeping the rest selectable/copyable — mirrors the web view's clickable links.
class LinkText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  const LinkText(this.text, {super.key, this.style});
  @override
  State<LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<LinkText> {
  final List<TapGestureRecognizer> _recognizers = [];
  late List<InlineSpan> _spans;

  // http(s):// or www. links, emails, and 8-15 digit phone numbers.
  static final _re = RegExp(
    r'((?:https?:\/\/|www\.)[^\s]+)'
    r'|([\w.+-]+@[\w-]+\.[\w.-]+)'
    r'|((?:\+?\d[\d\s-]{7,14}\d))',
    caseSensitive: false,
  );

  @override
  void initState() {
    super.initState();
    _build();
  }

  @override
  void didUpdateWidget(LinkText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) { _dispose(); _build(); }
  }

  void _dispose() { for (final r in _recognizers) { r.dispose(); } _recognizers.clear(); }

  void _build() {
    final base = widget.style ?? const TextStyle();
    final linkStyle = base.copyWith(color: kBlue, decoration: TextDecoration.underline, fontWeight: FontWeight.w700);
    final spans = <InlineSpan>[];
    int last = 0;
    for (final m in _re.allMatches(widget.text)) {
      if (m.start > last) spans.add(TextSpan(text: widget.text.substring(last, m.start), style: base));
      final raw = m.group(0)!;
      final r = TapGestureRecognizer()..onTap = () => _open(raw);
      _recognizers.add(r);
      spans.add(TextSpan(text: raw, style: linkStyle, recognizer: r));
      last = m.end;
    }
    if (last < widget.text.length) spans.add(TextSpan(text: widget.text.substring(last), style: base));
    _spans = spans.isEmpty ? [TextSpan(text: widget.text, style: base)] : spans;
  }

  Future<void> _open(String raw) async {
    Uri uri;
    if (raw.contains('@') && !raw.startsWith('http')) {
      uri = Uri(scheme: 'mailto', path: raw);
    } else if (RegExp(r'^\+?[\d\s-]+$').hasMatch(raw)) {
      uri = Uri(scheme: 'tel', path: raw.replaceAll(RegExp(r'[\s-]'), ''));
    } else {
      uri = Uri.parse(raw.startsWith('http') ? raw : 'https://$raw');
    }
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open $raw')));
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open $raw')));
    }
  }

  @override
  void dispose() { _dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => SelectableText.rich(TextSpan(children: _spans));
}

// Full-screen task detail — opened by tapping a task tile. Long task text is
// truncated in the list, so this shows everything untruncated plus all metadata
// and reuses TaskTile's action logic (same-library privacy lets us call it).
class TaskDetailScreen extends StatefulWidget {
  final Map<String, dynamic> task;
  final VoidCallback onChanged;
  const TaskDetailScreen({super.key, required this.task, required this.onChanged});
  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  Map<String, dynamic> get task => widget.task;

  // Wrap the caller's refresh: after an action that changes/removes the task,
  // refresh the underlying list and return to it.
  void _changedAndClose() {
    widget.onChanged();
    if (mounted) Navigator.of(context).pop();
  }

  Widget _row(IconData ic, String label, String value, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(ic, size: 18, color: color ?? Colors.black45),
          const SizedBox(width: 10),
          SizedBox(width: 92, child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.black54, fontWeight: FontWeight.w600))),
          Expanded(child: Text(value, style: TextStyle(fontSize: 13.5, color: color ?? Colors.black87, fontWeight: FontWeight.w600))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final st = (task['status'] as Map);
    final code = st['code'].toString();
    final id = int.parse(task['task_id'].toString());
    final owner = task['owner']?.toString();
    final assigner = task['assigner']?.toString();
    final rc = int.tryParse((task['reminder_count'] ?? 0).toString()) ?? 0;
    final myId = int.tryParse((Api.user?['id'] ?? 0).toString()) ?? 0;
    final assignerId = int.tryParse((task['assigner_id'] ?? 0).toString()) ?? 0;
    final assigntoId = int.tryParse((task['assignto_id'] ?? 0).toString()) ?? 0;
    final canManage = (assignerId != 0 && assignerId == myId) || (Api.isAdmin && assigntoId != myId);
    final iAmAssignee = assigntoId != 0 && assigntoId == myId;

    // A TaskTile instance carries the (private) action logic we reuse. Its
    // onChanged is wrapped so any completing/removing action returns to the list.
    final actions = TaskTile(task: task, onChanged: _changedAndClose);
    final proof = task['proof_photo']?.toString();

    String personLabel; IconData personIcon; Color personColor;
    if (iAmAssignee && assignerId != 0 && assignerId != myId) {
      personLabel = 'From: ${assigner ?? '-'}'; personIcon = Icons.call_received; personColor = const Color(0xFF7C3AED);
    } else if (!iAmAssignee && owner != null) {
      personLabel = 'To: $owner'; personIcon = Icons.call_made; personColor = kBlue;
    } else {
      personLabel = 'Self task'; personIcon = Icons.person; personColor = Colors.black45;
    }
    final sc = actions._statusColor(code);

    return Scaffold(
      appBar: AppBar(title: const Text('Task Details')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
        // Status chip
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(color: sc.withOpacity(.12), borderRadius: BorderRadius.circular(999)),
            child: Text(st['label'].toString(), style: TextStyle(color: sc, fontSize: 13, fontWeight: FontWeight.bold)),
          ),
          const Spacer(),
          if (rc > 0)
            Row(children: [const Icon(Icons.notifications_active, size: 15, color: Color(0xFFB45309)),
              Text(' $rc reminder${rc > 1 ? 's' : ''}', style: const TextStyle(fontSize: 12.5, color: Color(0xFFB45309), fontWeight: FontWeight.w600))]),
        ]),
        const SizedBox(height: 16),
        // Full, untruncated task text (selectable)
        const Text('TASK', style: TextStyle(fontSize: 11, color: Colors.black38, fontWeight: FontWeight.w700, letterSpacing: .5)),
        const SizedBox(height: 6),
        LinkText(task['details']?.toString() ?? '—',
            style: const TextStyle(fontSize: 16, height: 1.4, fontWeight: FontWeight.w600, color: Color(0xFF1F2937))),
        const SizedBox(height: 18),
        const Divider(height: 1),
        const SizedBox(height: 8),
        _row(personIcon, iAmAssignee ? 'From' : (owner != null ? 'To' : 'Type'),
            personLabel.replaceFirst(RegExp(r'^(From: |To: )'), ''), color: personColor),
        _row(Icons.play_circle_outline, 'Assigned', TaskTile._fmtDT(task['assign_date'])),
        _row(Icons.event, 'Due', TaskTile._fmtDT(task['due_date']),
            color: code == 'overdue' ? const Color(0xFFDC2626) : null),
        if (task['completion_date'] != null)
          _row(Icons.check_circle, 'Completed', TaskTile._fmtDT(task['completion_date']), color: const Color(0xFF16A34A)),
        if (task['priority'] != null && task['priority'].toString().isNotEmpty)
          _row(Icons.flag_outlined, 'Priority', task['priority'].toString()),
        if (task['remark'] != null && task['remark'].toString().trim().isNotEmpty)
          _row(Icons.sticky_note_2_outlined, 'Remark', task['remark'].toString()),
        // Read receipt (assigner view)
        if (!iAmAssignee && assigntoId != 0)
          _row(task['seen_at'] != null ? Icons.done_all : Icons.done,
              'Status',
              task['seen_at'] != null
                  ? 'Seen${task['seen_via'] != null ? ' · ${task['seen_via']}' : ''} (${TaskTile._fmtDT(task['seen_at'])})'
                  : 'Delivered',
              color: task['seen_at'] != null ? kBlue : Colors.black54),
        if (proof != null) ...[
          const SizedBox(height: 14),
          const Text('COMPLETION PROOF', style: TextStyle(fontSize: 11, color: Colors.black38, fontWeight: FontWeight.w700, letterSpacing: .5)),
          const SizedBox(height: 8),
          GestureDetector(
            onTap: () => actions._viewProof(context, proof),
            child: ClipRRect(borderRadius: BorderRadius.circular(12),
              child: Image.network(proof, height: 180, width: double.infinity, fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(height: 100, color: const Color(0xFFF3F4F6),
                  alignment: Alignment.center, child: const Text('Could not load proof image')))),
          ),
        ],
        const SizedBox(height: 24),
        // Primary + secondary actions
        if (code != 'done')
          SizedBox(height: 52, child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A)),
            onPressed: () {
              if (iAmAssignee) Api.markSeen(id);
              actions._completeTask(context, id);
            },
            icon: const Icon(Icons.check_circle),
            label: const Text('Mark as Done', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          )),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: OutlinedButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => CommentsScreen(taskId: id, taskTitle: task['details']?.toString() ?? 'Task'))),
            icon: const Icon(Icons.forum_outlined, size: 19),
            label: const Text('Comments'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          )),
          const SizedBox(width: 10),
          Expanded(child: OutlinedButton.icon(
            onPressed: () => actions._showActions(context, id, code, canManage),
            icon: const Icon(Icons.more_horiz, size: 19),
            label: const Text('Actions'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          )),
        ]),
      ]),
    );
  }
}

// Drill-down list opened from a dashboard stat card (Open/Overdue/etc.)
class TaskListScreen extends StatefulWidget {
  final String title;
  final String status; // open|today|overdue|hold|completed
  final String scope;
  const TaskListScreen({super.key, required this.title, required this.status, this.scope = 'all'});
  @override
  State<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends State<TaskListScreen> {
  late Future<Map<String, dynamic>> _f;
  @override
  void initState() { super.initState(); _f = Api.tasks(scope: widget.scope, status: widget.status); }
  void _reload() => setState(() => _f = Api.tasks(scope: widget.scope, status: widget.status));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800))),
      body: RefreshIndicator(
        onRefresh: () async { _reload(); await _f; },
        child: FutureBuilder<Map<String, dynamic>>(
          future: _f,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) return errorView(snap.error, () async => _reload());
            final tasks = (snap.data!['tasks'] as List).cast<Map<String, dynamic>>();
            if (tasks.isEmpty) return const Center(child: Text('No tasks here 🎉', style: TextStyle(color: Colors.black45)));
            return Responsive(child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(child: Column(children: tasks.map((t) => TaskTile(task: t, onChanged: _reload)).toList())),
                const SizedBox(height: 24),
              ],
            ));
          },
        ),
      ),
    );
  }
}

