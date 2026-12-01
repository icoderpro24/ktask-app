import 'package:flutter/material.dart';
import '../api.dart';
import '../main.dart';
import '../widgets.dart';

/// Edit an existing task's details + due date (assigner/admin only — the
/// server enforces this; others get a clear error message).
class EditTaskScreen extends StatefulWidget {
  final Map<String, dynamic> task;
  const EditTaskScreen({super.key, required this.task});
  @override
  State<EditTaskScreen> createState() => _EditTaskScreenState();
}

class _EditTaskScreenState extends State<EditTaskScreen> {
  late final TextEditingController _details;
  DateTime? _due;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _details = TextEditingController(text: (widget.task['details'] ?? '').toString());
    _due = DateTime.tryParse((widget.task['due_date'] ?? '').toString());
  }

  Future<void> _pickDue() async {
    final base = _due ?? DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: base,
      firstDate: DateTime(DateTime.now().year - 1),
      lastDate: DateTime(DateTime.now().year + 3),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base));
    setState(() => _due = DateTime(d.year, d.month, d.day, t?.hour ?? base.hour, t?.minute ?? base.minute));
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  Future<void> _save() async {
    if (_details.text.trim().isEmpty || _due == null) {
      setState(() => _error = 'Details and due date are required');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final due = '${_due!.year}-${_two(_due!.month)}-${_two(_due!.day)} ${_two(_due!.hour)}:${_two(_due!.minute)}:00';
      await Api.updateTask(
        id: int.parse(widget.task['task_id'].toString()),
        details: _details.text.trim(),
        dueDate: due,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Task updated ✓'), backgroundColor: Color(0xFF16A34A)));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Edit Task')),
      body: Responsive(child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Task Details', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 6),
          TextField(controller: _details, maxLines: 4),
          const SizedBox(height: 16),
          const Text('Due Date & Time', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 6),
          InkWell(
            onTap: _pickDue,
            child: InputDecorator(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.event)),
              child: Text(
                _due == null
                    ? 'Select due date'
                    : '${_due!.day}/${_due!.month}/${_due!.year}  ${_two(_due!.hour)}:${_two(_due!.minute)}',
                style: TextStyle(color: _due == null ? Colors.black38 : Colors.black87),
              ),
            ),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 24),
          SizedBox(height: 52, child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: kBlue),
            onPressed: _busy ? null : _save,
            icon: _busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.save),
            label: Text(_busy ? 'Saving…' : 'Save Changes', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          )),
        ],
      )),
    );
  }
}
