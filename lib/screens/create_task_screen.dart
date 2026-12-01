import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import '../api.dart';
import '../main.dart';
import '../widgets.dart';

class CreateTaskScreen extends StatefulWidget {
  const CreateTaskScreen({super.key});
  @override
  State<CreateTaskScreen> createState() => _CreateTaskScreenState();
}

class _CreateTaskScreenState extends State<CreateTaskScreen> {
  final _details = TextEditingController();
  String _assignType = 'employee'; // employee | vendor
  List<Map<String, dynamic>> _emps = [];
  List<Map<String, dynamic>> _vendors = [];
  final List<Map<String, dynamic>> _pickedEmps = []; // multiple employees
  int? _vendorId;
  String? _vendorName;
  DateTime? _due;
  DateTime? _remStart; // reminder window start (optional)
  DateTime? _remEnd;   // reminder window end (optional)
  String _severity = 'minor';
  String _freqSel = '0'; // hours-as-string, or 'custom'
  final _customDays = TextEditingController();

  // Reminder frequency options — same as the web app (value = hours).
  static const Map<String, String> _freqOptions = {
    '0': 'No Repeat',
    '0.5': 'Every Half Hour',
    '1': 'Every 1 Hour',
    '2': 'Every 2 Hours',
    '3': 'Every 3 Hours',
    '6': 'Every 6 Hours',
    '12': 'Every 12 Hours',
    '24': 'Every Day',
    '72': 'Every 3 Days',
    '168': 'Every Week',
    '360': 'Every 15 Days',
    '720': 'Every Month',
    '2160': 'Quarterly',
    '4320': 'Half Yearly',
    '8760': 'Every Year',
    'custom': 'Custom (enter days)',
  };

  double get _reminderFreq {
    if (_freqSel == 'custom') return (double.tryParse(_customDays.text.trim()) ?? 0) * 24;
    return double.tryParse(_freqSel) ?? 0;
  }
  bool _busy = false;
  bool _loading = true;
  String? _error;

  final SpeechToText _speech = SpeechToText();
  bool _listening = false;   // mic currently capturing
  bool _micOn = false;       // user intent: stay ON until turned OFF (manual)
  bool _speechReady = false;
  String _detailsBase = '';

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() { _micOn = false; _speech.stop(); _details.dispose(); _customDays.dispose(); super.dispose(); }

  // Manual ON/OFF mic. Once turned ON it keeps listening — auto-restarting after
  // any pause or timeout — until the user taps it OFF. It does NOT auto-stop.
  Future<void> _toggleMic() async {
    if (_micOn) {                       // user tapped to STOP
      _micOn = false;
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    if (!_speechReady) {
      _speechReady = await _speech.initialize(
        onError: (e) {
          // While the mic is meant to be ON, a transient error shouldn't end it —
          // just restart. Only surface the error when the user has it OFF.
          if (_micOn) { _startListening(); }
          else if (mounted) setState(() { _listening = false; _error = 'Voice: ${e.errorMsg}'; });
        },
        onStatus: (s) {
          if (s == 'done' || s == 'notListening') {
            if (_micOn) { _startListening(); }   // keep going until turned off
            else if (mounted) setState(() => _listening = false);
          }
        },
      );
    }
    if (!_speechReady) { setState(() => _error = 'Speech recognition not available on this device'); return; }
    _detailsBase = _details.text.trim();
    _micOn = true;
    if (mounted) setState(() { _listening = true; _error = null; });
    _startListening();
  }

  void _startListening() {
    if (!_micOn) return;
    // Small delay so the plugin fully settles between sessions (avoids a restart race).
    Future.delayed(const Duration(milliseconds: 150), () {
      if (!_micOn || _speech.isListening) return;
      _speech.listen(
        onResult: (r) {
          final spoken = r.recognizedWords;
          _details.text = (_detailsBase.isEmpty ? spoken : '$_detailsBase $spoken');
          _details.selection = TextSelection.collapsed(offset: _details.text.length);
          // Commit finalised words so continuous restarts keep appending, not replacing.
          if (r.finalResult) _detailsBase = _details.text.trim();
        },
        listenFor: const Duration(minutes: 5),
        pauseFor: const Duration(seconds: 30),
      );
      if (mounted) setState(() => _listening = true);
    });
  }

  Future<void> _load() async {
    try {
      final e = await Api.employees();
      _emps = (e['employees'] as List).cast<Map<String, dynamic>>();
      try {
        final v = await Api.vendors();
        _vendors = (v['vendors'] as List).cast<Map<String, dynamic>>();
      } catch (_) { _vendors = []; }
      setState(() => _loading = false);
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _pick() async {
    if (_assignType == 'vendor') {
      if (_vendors.isEmpty) { setState(() => _error = 'No vendors found'); return; }
      final sel = await showSearchPicker(context, title: 'Select Vendor', items: _vendors);
      if (sel != null) setState(() { _vendorId = int.parse(sel['id'].toString()); _vendorName = sel['name']?.toString(); });
      return;
    }
    // employee — add to the multi-select list
    if (_emps.isEmpty) { setState(() => _error = 'No employees found'); return; }
    final sel = await showSearchPicker(context, title: 'Add Employee', items: _emps,
        onToggleFavorite: (item) => Api.toggleFavorite(int.parse(item['id'].toString())));
    if (sel != null) _addEmp(sel);
  }

  void _addEmp(Map<String, dynamic> emp) {
    final id = int.parse(emp['id'].toString());
    if (_pickedEmps.any((e) => int.parse(e['id'].toString()) == id)) return; // dedupe
    setState(() { _pickedEmps.add(emp); _error = null; });
  }

  void _assignToMe() {
    final me = Api.user;
    if (me == null || me['id'] == null) {
      setState(() => _error = 'Could not identify current user');
      return;
    }
    setState(() => _assignType = 'employee');
    _addEmp({'id': me['id'], 'name': '${me['name'] ?? 'Me'} (Me)'});
  }

  Future<void> _pickDue() async {
    final d = await showDatePicker(context: context, firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime(2100), initialDate: DateTime.now());
    if (d == null) return;
    if (!mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.now());
    setState(() => _due = DateTime(d.year, d.month, d.day, t?.hour ?? 18, t?.minute ?? 0));
  }

  // Generic date+time picker for the optional reminder window fields.
  Future<DateTime?> _pickDateTime(DateTime? initial) async {
    final base = initial ?? DateTime.now();
    final d = await showDatePicker(context: context, firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime(2100), initialDate: base);
    if (d == null || !mounted) return null;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base));
    return DateTime(d.year, d.month, d.day, t?.hour ?? 9, t?.minute ?? 0);
  }

  String? _fmtDt(DateTime? x) => x == null ? null
      : '${x.year}-${_two(x.month)}-${_two(x.day)} ${_two(x.hour)}:${_two(x.minute)}:00';

  Future<void> _submit() async {
    final noAssignee = _assignType == 'vendor' ? _vendorId == null : _pickedEmps.isEmpty;
    if (noAssignee || _details.text.trim().isEmpty || _due == null) {
      setState(() => _error = 'Please select ${_assignType == 'vendor' ? 'a vendor' : 'employee(s)'}, details and due date');
      return;
    }
    if (_remStart != null && _remEnd != null && _remEnd!.isBefore(_remStart!)) {
      setState(() => _error = 'Reminder End must be the same as or after Reminder Start');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final due = '${_due!.year}-${_two(_due!.month)}-${_two(_due!.day)} ${_two(_due!.hour)}:${_two(_due!.minute)}:00';
      await Api.createTask(
        assignType: _assignType,
        assignToIds: _assignType == 'employee'
            ? _pickedEmps.map((e) => int.parse(e['id'].toString())).toList()
            : null,
        vendorId: _assignType == 'vendor' ? _vendorId : null,
        details: _details.text.trim(), dueDate: due, severity: _severity,
        frequency: _reminderFreq,
        reminderStart: _fmtDt(_remStart),
        reminderEnd: _fmtDt(_remEnd),
      );
      if (!mounted) return;
      final n = _pickedEmps.length;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_assignType == 'employee' && n > 1 ? 'Task assigned to $n employees ✓' : 'Task assigned ✓'),
        backgroundColor: const Color(0xFF16A34A)));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New Task', style: TextStyle(fontWeight: FontWeight.w800))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Responsive(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const _Label('Assign To'),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'employee', label: Text('Employee'), icon: Icon(Icons.person)),
                      ButtonSegment(value: 'vendor', label: Text('Vendor'), icon: Icon(Icons.local_shipping)),
                    ],
                    selected: {_assignType},
                    onSelectionChanged: (s) => setState(() { _assignType = s.first; _vendorId = null; _vendorName = null; _pickedEmps.clear(); }),
                  ),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: _pick,
                    child: InputDecorator(
                      decoration: InputDecoration(
                        prefixIcon: Icon(_assignType == 'vendor' ? Icons.local_shipping : Icons.person_add_alt),
                        suffixIcon: const Icon(Icons.search),
                      ),
                      child: Text(
                        _assignType == 'vendor'
                            ? (_vendorName ?? 'Select vendor')
                            : 'Add employee (you can pick many)',
                        style: TextStyle(color: (_assignType == 'vendor' && _vendorName != null) ? Colors.black87 : Colors.black38),
                      ),
                    ),
                  ),
                  if (_assignType == 'employee') ...[
                    if (_pickedEmps.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(spacing: 8, runSpacing: 6, children: _pickedEmps.map((e) => Chip(
                        label: Text(e['name'].toString(), style: const TextStyle(fontSize: 12.5)),
                        backgroundColor: kBlue.withOpacity(.10),
                        side: BorderSide(color: kBlue.withOpacity(.25)),
                        labelStyle: const TextStyle(color: kBlue),
                        deleteIconColor: kBlue,
                        onDeleted: () => setState(() => _pickedEmps.remove(e)),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      )).toList()),
                    ],
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: _assignToMe,
                        icon: const Icon(Icons.person_pin_circle, size: 18),
                        label: const Text('Assign to myself'),
                        style: TextButton.styleFrom(foregroundColor: kBlue),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(children: [
                    const _Label('Task Details'),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _toggleMic,
                      icon: Icon(_micOn ? Icons.stop_circle : Icons.mic, size: 18, color: _micOn ? kRed : kBlue),
                      label: Text(_micOn ? 'Listening… tap to stop' : 'Speak', style: TextStyle(color: _micOn ? kRed : kBlue, fontWeight: FontWeight.w600)),
                      style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  TextField(controller: _details, maxLines: 4,
                    decoration: InputDecoration(
                      hintText: _micOn ? 'Listening — start speaking…' : 'What needs to be done? (or tap Speak)',
                      fillColor: _micOn ? const Color(0xFFFFF1F2) : Colors.white,
                    )),
                  const SizedBox(height: 16),
                  const _Label('Due Date & Time'),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: _pickDue,
                    child: InputDecorator(
                      decoration: const InputDecoration(prefixIcon: Icon(Icons.event)),
                      child: Text(_due == null ? 'Select due date' : '${_due!.day}/${_due!.month}/${_due!.year}  ${_two(_due!.hour)}:${_two(_due!.minute)}',
                          style: TextStyle(color: _due == null ? Colors.black38 : Colors.black87)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const _Label('Severity'),
                  const SizedBox(height: 6),
                  Row(children: [_sevChip('Minor', 'minor'), const SizedBox(width: 8), _sevChip('Major', 'major')]),
                  const SizedBox(height: 16),
                  const _Label('Reminder Frequency'),
                  const SizedBox(height: 6),
                  InputDecorator(
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.alarm), isDense: true),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _freqSel,
                        isExpanded: true,
                        items: _freqOptions.entries
                            .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                            .toList(),
                        onChanged: (v) => setState(() => _freqSel = v ?? '0'),
                      ),
                    ),
                  ),
                  if (_freqSel == 'custom') ...[
                    const SizedBox(height: 8),
                    TextField(
                      controller: _customDays,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(prefixIcon: Icon(Icons.calendar_month), hintText: 'Repeat every N days'),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const _Label('Reminder Window (optional)'),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(child: InkWell(
                      onTap: () async { final x = await _pickDateTime(_remStart); if (x != null) setState(() => _remStart = x); },
                      child: InputDecorator(
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.play_circle_outline, size: 20),
                          isDense: true,
                          suffixIcon: _remStart == null ? null : IconButton(icon: const Icon(Icons.close, size: 16), onPressed: () => setState(() => _remStart = null)),
                        ),
                        child: Text(_remStart == null ? 'Start' : '${_remStart!.day}/${_remStart!.month}  ${_two(_remStart!.hour)}:${_two(_remStart!.minute)}',
                            style: TextStyle(fontSize: 13, color: _remStart == null ? Colors.black38 : Colors.black87)),
                      ),
                    )),
                    const SizedBox(width: 8),
                    Expanded(child: InkWell(
                      onTap: () async { final x = await _pickDateTime(_remEnd ?? _remStart); if (x != null) setState(() => _remEnd = x); },
                      child: InputDecorator(
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.stop_circle_outlined, size: 20),
                          isDense: true,
                          suffixIcon: _remEnd == null ? null : IconButton(icon: const Icon(Icons.close, size: 16), onPressed: () => setState(() => _remEnd = null)),
                        ),
                        child: Text(_remEnd == null ? 'End' : '${_remEnd!.day}/${_remEnd!.month}  ${_two(_remEnd!.hour)}:${_two(_remEnd!.minute)}',
                            style: TextStyle(fontSize: 13, color: _remEnd == null ? Colors.black38 : Colors.black87)),
                      ),
                    )),
                  ]),
                  const SizedBox(height: 4),
                  const Text('Start = when reminders begin, End = when they stop. Leave blank to start now / never end.',
                      style: TextStyle(fontSize: 11, color: Colors.black45)),
                  const SizedBox(height: 4),
                  const Text('Reminder goes via push + email + WhatsApp until the task is done.',
                      style: TextStyle(fontSize: 11, color: Colors.black45)),
                  if (_error != null) Padding(padding: const EdgeInsets.only(top: 14), child: Text(_error!, style: const TextStyle(color: Colors.red))),
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 52,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: kBlue),
                      onPressed: _busy ? null : _submit,
                      icon: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send),
                      label: Text(_busy ? 'Assigning…' : 'Assign Task', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _sevChip(String label, String val) {
    final sel = _severity == val;
    final c = val == 'major' ? const Color(0xFFDC2626) : kBlue;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => setState(() => _severity = val),
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
          decoration: BoxDecoration(
            color: sel ? c : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: sel ? c : const Color(0xFFD1D5DB)),
          ),
          child: Text(label, style: TextStyle(color: sel ? Colors.white : Colors.black87, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String t;
  const _Label(this.t);
  @override
  Widget build(BuildContext context) => Text(t, style: const TextStyle(fontWeight: FontWeight.w700));
}
