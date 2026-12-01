import 'package:flutter/material.dart';
import '../api.dart';
import '../main.dart';

/// A simple chat-style comment thread for a task (shared with the web app).
class CommentsScreen extends StatefulWidget {
  final int taskId;
  final String taskTitle;
  const CommentsScreen({super.key, required this.taskId, required this.taskTitle});
  @override
  State<CommentsScreen> createState() => _CommentsScreenState();
}

class _CommentsScreenState extends State<CommentsScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true, _sending = false;
  String? _error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final r = await Api.taskComments(widget.taskId);
      _comments = (r['comments'] as List).cast<Map<String, dynamic>>();
      if (mounted) setState(() { _loading = false; _error = null; });
      _jumpToEnd();
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  void _jumpToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await Api.addComment(widget.taskId, text);
      _input.clear();
      await _load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Comments'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(28),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(alignment: Alignment.centerLeft,
              child: Text(widget.taskTitle, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.black54))),
          ),
        ),
      ),
      body: Column(children: [
        Expanded(child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54))))
                : _comments.isEmpty
                    ? const Center(child: Text('No comments yet. Start the conversation.', style: TextStyle(color: Colors.black45)))
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.all(12),
                        itemCount: _comments.length,
                        itemBuilder: (_, i) => _bubble(_comments[i]),
                      )),
        SafeArea(top: false, child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFEDF0F6)))),
          child: Row(children: [
            Expanded(child: TextField(
              controller: _input,
              minLines: 1, maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Write a comment…', isDense: true),
            )),
            const SizedBox(width: 8),
            _sending
                ? const Padding(padding: EdgeInsets.all(10), child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
                : IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: kBlue),
                    onPressed: _send,
                    icon: const Icon(Icons.send, color: Colors.white, size: 20),
                  ),
          ]),
        )),
      ]),
    );
  }

  Widget _bubble(Map<String, dynamic> c) {
    final mine = c['mine'] == true;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: mine ? kBlue : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: mine ? kBlue : const Color(0xFFE1E6F0)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (!mine)
            Text(c['name']?.toString() ?? '-', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: kPurple)),
          Text(c['comment']?.toString() ?? '',
              style: TextStyle(fontSize: 13.5, color: mine ? Colors.white : Colors.black87)),
          const SizedBox(height: 2),
          Text(_fmt(c['created_at']),
              style: TextStyle(fontSize: 9.5, color: mine ? Colors.white70 : Colors.black38)),
        ]),
      ),
    );
  }

  static String _fmt(dynamic dt) {
    final d = DateTime.tryParse((dt ?? '').toString());
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    const m = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d.day} ${m[d.month - 1]}, ${two(d.hour)}:${two(d.minute)}';
  }
}
