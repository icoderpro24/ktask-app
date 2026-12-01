import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../api.dart';
import '../main.dart';
import '../widgets.dart';
import 'home_screen.dart' show TaskTile;

// ===================== PROFILE =====================
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _mobile;
  late final TextEditingController _mobile2;
  bool _busy = false;
  bool _photoBusy = false;
  String? _error, _ok;

  @override
  void initState() {
    super.initState();
    final u = Api.user ?? {};
    _name = TextEditingController(text: (u['name'] ?? '').toString());
    _email = TextEditingController(text: (u['email'] ?? '').toString());
    _mobile = TextEditingController(text: (u['mobile'] ?? '').toString());
    _mobile2 = TextEditingController(text: (u['mobile2'] ?? '').toString());
  }

  Future<void> _changePhoto() async {
    final src = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (_) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.photo_camera, color: kBlue), title: const Text('Take Photo'),
            onTap: () => Navigator.pop(context, ImageSource.camera)),
        ListTile(leading: const Icon(Icons.photo_library, color: kPurple), title: const Text('Choose from Gallery'),
            onTap: () => Navigator.pop(context, ImageSource.gallery)),
      ])),
    );
    if (src == null) return;
    try {
      final x = await ImagePicker().pickImage(source: src, maxWidth: 512, maxHeight: 512, imageQuality: 80);
      if (x == null) return;
      setState(() { _photoBusy = true; _error = null; _ok = null; });
      final bytes = await x.readAsBytes();
      await Api.uploadPhoto(base64Encode(bytes));
      if (!mounted) return;
      setState(() { _photoBusy = false; _ok = 'Photo updated ✓'; });
    } catch (e) {
      if (!mounted) return;
      setState(() { _photoBusy = false; _error = e.toString(); });
    }
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) { setState(() => _error = 'Name is required'); return; }
    setState(() { _busy = true; _error = null; _ok = null; });
    try {
      await Api.updateProfile(
        name: _name.text.trim(), email: _email.text.trim(),
        mobile: _mobile.text.trim(), mobile2: _mobile2.text.trim(),
      );
      setState(() => _ok = 'Profile updated ✓');
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = Api.user ?? {};
    final role = (u['role'] ?? '').toString().replaceAll('_', ' ');
    return Scaffold(
      appBar: AppBar(title: const Text('My Profile')),
      body: Responsive(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(child: Column(children: [
            Stack(children: [
              _photoBusy
                  ? const CircleAvatar(radius: 44, backgroundColor: Color(0xFFE8EDF7),
                      child: CircularProgressIndicator(strokeWidth: 2.5))
                  : (u['photo'] != null
                      ? CircleAvatar(radius: 44, backgroundColor: const Color(0xFFE8EDF7),
                          backgroundImage: NetworkImage(u['photo'].toString()))
                      : CircleAvatar(radius: 44, backgroundColor: kBlue,
                          child: Text((_name.text.isNotEmpty ? _name.text[0] : 'U').toUpperCase(),
                              style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.bold)))),
              Positioned(right: 0, bottom: 0, child: InkWell(
                onTap: _photoBusy ? null : _changePhoto,
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(color: kBlue, shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2)),
                  child: const Icon(Icons.camera_alt, size: 16, color: Colors.white),
                ),
              )),
            ]),
            const SizedBox(height: 10),
            if (role.isNotEmpty)
              Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: kBlue.withOpacity(.12), borderRadius: BorderRadius.circular(999)),
                child: Text(role.toUpperCase(), style: const TextStyle(color: kBlue, fontSize: 11, fontWeight: FontWeight.bold))),
          ])),
          const SizedBox(height: 20),
          _field('Full Name', _name, Icons.person),
          _field('Email', _email, Icons.email, type: TextInputType.emailAddress),
          _field('Mobile Number', _mobile, Icons.phone, type: TextInputType.phone),
          _field('Alternate Mobile', _mobile2, Icons.phone_android, type: TextInputType.phone),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, style: const TextStyle(color: Colors.red))),
          if (_ok != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_ok!, style: const TextStyle(color: Color(0xFF16A34A), fontWeight: FontWeight.w600))),
          const SizedBox(height: 20),
          SizedBox(height: 52, child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: kBlue),
            onPressed: _busy ? null : _save,
            icon: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.save),
            label: Text(_busy ? 'Saving…' : 'Save Changes', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          )),
        ],
      )),
    );
  }

  Widget _field(String label, TextEditingController c, IconData ic, {TextInputType? type}) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 6),
          TextField(controller: c, keyboardType: type, decoration: InputDecoration(prefixIcon: Icon(ic, size: 20))),
        ]),
      );
}

// ===================== ADD VENDOR =====================
class AddVendorScreen extends StatefulWidget {
  const AddVendorScreen({super.key});
  @override
  State<AddVendorScreen> createState() => _AddVendorScreenState();
}

class _AddVendorScreenState extends State<AddVendorScreen> {
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _email = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _mobile.text.trim().isEmpty) {
      setState(() => _error = 'Vendor name and mobile are required'); return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await Api.createVendor(name: _name.text.trim(), mobile: _mobile.text.trim(), email: _email.text.trim());
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Vendor added ✓'), backgroundColor: Color(0xFF16A34A)));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add Vendor')),
      body: Responsive(child: ListView(padding: const EdgeInsets.all(16), children: [
        _lbl('Vendor Name *'),
        TextField(controller: _name, decoration: const InputDecoration(prefixIcon: Icon(Icons.local_shipping), hintText: 'Company / vendor name')),
        const SizedBox(height: 14),
        _lbl('Mobile Number *'),
        TextField(controller: _mobile, keyboardType: TextInputType.phone, decoration: const InputDecoration(prefixIcon: Icon(Icons.phone))),
        const SizedBox(height: 14),
        _lbl('Email'),
        TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(prefixIcon: Icon(Icons.email))),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Colors.red))),
        const SizedBox(height: 22),
        SizedBox(height: 52, child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: kBlue),
          onPressed: _busy ? null : _save,
          icon: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.add_business),
          label: Text(_busy ? 'Saving…' : 'Add Vendor', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        )),
      ])),
    );
  }
}

// ===================== ADD EMPLOYEE =====================
class AddEmployeeScreen extends StatefulWidget {
  const AddEmployeeScreen({super.key});
  @override
  State<AddEmployeeScreen> createState() => _AddEmployeeScreenState();
}

class _AddEmployeeScreenState extends State<AddEmployeeScreen> {
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _email = TextEditingController();
  final _mobile2 = TextEditingController();
  List<Map<String, dynamic>> _depts = [], _desigs = [], _mgrs = [];
  Map<String, dynamic>? _dept, _desig, _mgr;
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final d = await Api.departments();
      final g = await Api.designations();
      _depts = (d['departments'] as List).cast<Map<String, dynamic>>();
      _desigs = (g['designations'] as List).cast<Map<String, dynamic>>();
      try {
        final e = await Api.employees();
        _mgrs = (e['employees'] as List).cast<Map<String, dynamic>>();
      } catch (_) { _mgrs = []; }
      setState(() => _loading = false);
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty || _mobile.text.trim().isEmpty) { setState(() => _error = 'Name and mobile are required'); return; }
    if (_dept == null || _desig == null) { setState(() => _error = 'Please select department and designation'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      await Api.createEmployee(
        name: _name.text.trim(), mobile: _mobile.text.trim(),
        email: _email.text.trim(), mobile2: _mobile2.text.trim(),
        departmentId: int.parse(_dept!['id'].toString()),
        loginType: int.parse(_desig!['id'].toString()),
        managerId: _mgr != null ? int.parse(_mgr!['id'].toString()) : null,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Employee added ✓'), backgroundColor: Color(0xFF16A34A)));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(String title, List<Map<String, dynamic>> items, void Function(Map<String, dynamic>) set) async {
    if (items.isEmpty) { setState(() => _error = 'No $title found'); return; }
    final sel = await showSearchPicker(context, title: title, items: items);
    if (sel != null) setState(() => set(sel));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add Employee')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Responsive(child: ListView(padding: const EdgeInsets.all(16), children: [
              _lbl('Name *'),
              TextField(controller: _name, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(prefixIcon: Icon(Icons.person))),
              const SizedBox(height: 14),
              _lbl('Mobile Number *'),
              TextField(controller: _mobile, keyboardType: TextInputType.phone, decoration: const InputDecoration(prefixIcon: Icon(Icons.phone))),
              const SizedBox(height: 14),
              _lbl('Department *'),
              _picker(_dept?['name']?.toString() ?? 'Select department', Icons.apartment, () => _pick('Select Department', _depts, (v) => _dept = v)),
              const SizedBox(height: 14),
              _lbl('Designation *'),
              _picker(_desig?['name']?.toString() ?? 'Select designation', Icons.badge, () => _pick('Select Designation', _desigs, (v) => _desig = v)),
              const SizedBox(height: 14),
              _lbl('Email'),
              TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(prefixIcon: Icon(Icons.email))),
              const SizedBox(height: 14),
              _lbl('Alternate Mobile'),
              TextField(controller: _mobile2, keyboardType: TextInputType.phone, decoration: const InputDecoration(prefixIcon: Icon(Icons.phone_android))),
              const SizedBox(height: 14),
              _lbl('Manager (optional)'),
              _picker(_mgr?['name']?.toString() ?? 'No manager', Icons.supervisor_account, () => _pick('Select Manager', _mgrs, (v) => _mgr = v)),
              if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Colors.red))),
              const SizedBox(height: 22),
              SizedBox(height: 52, child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: kBlue),
                onPressed: _busy ? null : _save,
                icon: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.person_add),
                label: Text(_busy ? 'Saving…' : 'Add Employee', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              )),
            ])),
    );
  }

  Widget _picker(String text, IconData ic, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: InputDecorator(
          decoration: InputDecoration(prefixIcon: Icon(ic), suffixIcon: const Icon(Icons.arrow_drop_down)),
          child: Text(text, style: TextStyle(color: text.startsWith('Select') || text == 'No manager' ? Colors.black38 : Colors.black87)),
        ),
      );
}

Widget _lbl(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
    );

// ===================== TEAM PERFORMANCE =====================
class TeamPerformanceScreen extends StatefulWidget {
  const TeamPerformanceScreen({super.key});
  @override
  State<TeamPerformanceScreen> createState() => _TeamPerformanceScreenState();
}

class _TeamPerformanceScreenState extends State<TeamPerformanceScreen> {
  List<Map<String, dynamic>> _team = [];
  bool _loading = true;
  String? _error;
  String _q = '';

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final r = await Api.teamPerformance();
      _team = (r['team'] as List).cast<Map<String, dynamic>>();
      if (mounted) setState(() => _loading = false);
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Color _pctColor(int pct) {
    if (pct >= 75) return const Color(0xFF16A34A);
    if (pct >= 40) return const Color(0xFFD97706);
    return const Color(0xFFDC2626);
  }

  @override
  Widget build(BuildContext context) {
    final list = _q.isEmpty
        ? _team
        : _team.where((e) => (e['name'] ?? '').toString().toLowerCase().contains(_q.toLowerCase()) ||
                             (e['department'] ?? '').toString().toLowerCase().contains(_q.toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Team Performance')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54))))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: Responsive(child: Column(children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                      child: TextField(
                        decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search employee / department', isDense: true),
                        onChanged: (v) => setState(() => _q = v),
                      ),
                    ),
                    Expanded(child: ListView(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                      children: [
                        if (list.isEmpty) const Padding(padding: EdgeInsets.all(40), child: Center(child: Text('No data', style: TextStyle(color: Colors.black45)))),
                        ...list.map(_card),
                      ],
                    )),
                  ])),
                ),
    );
  }

  Widget _card(Map<String, dynamic> e) {
    final total = e['total'] ?? 0, done = e['done'] ?? 0, pending = e['pending'] ?? 0, overdue = e['overdue'] ?? 0;
    final comp = int.tryParse((e['completion_pct'] ?? 0).toString()) ?? 0;
    final ontime = int.tryParse((e['ontime_pct'] ?? 0).toString()) ?? 0;
    return Card(clipBehavior: Clip.antiAlias, child: InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(
        builder: (_) => EmployeeTasksScreen(empId: int.parse(e['id'].toString()), empName: e['name'].toString()),
      )).then((_) => _load()),
      child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(radius: 18, backgroundColor: _pctColor(comp).withOpacity(.15),
            child: Text((e['name'] ?? '?').toString().isNotEmpty ? e['name'].toString()[0].toUpperCase() : '?',
                style: TextStyle(color: _pctColor(comp), fontWeight: FontWeight.bold))),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            if ((e['department'] ?? '').toString().isNotEmpty)
              Text(e['department'].toString(), style: const TextStyle(fontSize: 11, color: Colors.black45)),
          ])),
          Text('$comp%', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: _pctColor(comp))),
        ]),
        const SizedBox(height: 10),
        ClipRRect(borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(value: comp / 100, minHeight: 7,
            backgroundColor: const Color(0xFFEDF0F6), color: _pctColor(comp))),
        const SizedBox(height: 10),
        Row(children: [
          _pill('$total', 'Total', const Color(0xFF2563EB)),
          _pill('$done', 'Done', const Color(0xFF16A34A)),
          _pill('$pending', 'Pending', const Color(0xFFD97706)),
          _pill('$overdue', 'Overdue', const Color(0xFFDC2626)),
          _pill('$ontime%', 'On-time', const Color(0xFF7C3AED)),
        ]),
      ]),
    )));
  }

  Widget _pill(String val, String label, Color c) => Expanded(child: Column(children: [
        Text(val, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: c)),
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.black45)),
      ]));
}

// ===================== EMPLOYEE DRILL-DOWN =====================
class EmployeeTasksScreen extends StatefulWidget {
  final int empId;
  final String empName;
  const EmployeeTasksScreen({super.key, required this.empId, required this.empName});
  @override
  State<EmployeeTasksScreen> createState() => _EmployeeTasksScreenState();
}

class _EmployeeTasksScreenState extends State<EmployeeTasksScreen> {
  String _status = 'open';
  List<Map<String, dynamic>> _tasks = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await Api.employeeTasks(widget.empId, status: _status);
      _tasks = (r['tasks'] as List).cast<Map<String, dynamic>>();
      if (mounted) setState(() { _loading = false; _error = null; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.empName, style: const TextStyle(fontWeight: FontWeight.w800))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
          child: Row(children: [
            for (final s in const [['open','Open'],['overdue','Overdue'],['completed','Completed'],['all','All']])
              Padding(padding: const EdgeInsets.only(right: 8), child: ChoiceChip(
                label: Text(s[1]),
                selected: _status == s[0],
                selectedColor: kBlue.withOpacity(.15),
                labelStyle: TextStyle(color: _status == s[0] ? kBlue : Colors.black54, fontWeight: FontWeight.w600, fontSize: 12.5),
                onSelected: (_) { setState(() => _status = s[0]); _load(); },
              )),
          ]),
        ),
        Expanded(child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54))))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: Responsive(child: _tasks.isEmpty
                        ? ListView(children: const [SizedBox(height: 120), Center(child: Text('No tasks here 🎉', style: TextStyle(color: Colors.black45)))])
                        : ListView(padding: const EdgeInsets.all(12), children: [
                            Card(child: Column(children: _tasks.map((t) => TaskTile(task: t, onChanged: _load)).toList())),
                            const SizedBox(height: 24),
                          ])),
                  )),
      ]),
    );
  }
}
