import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../lock.dart';
import '../main.dart';

class AppLockSettingsScreen extends StatefulWidget {
  const AppLockSettingsScreen({super.key});
  @override
  State<AppLockSettingsScreen> createState() => _AppLockSettingsScreenState();
}

class _AppLockSettingsScreenState extends State<AppLockSettingsScreen> {
  bool _enabled = false, _bio = true, _bioAvailable = false, _hasPin = false, _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    _enabled = await Lock.isEnabled();
    _bio = await Lock.biometricPref();
    _bioAvailable = await Lock.biometricAvailable();
    _hasPin = await Lock.hasPin();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _setPinDialog() async {
    final p1 = TextEditingController();
    final p2 = TextEditingController();
    String? err;
    final ok = await showDialog<bool>(context: context, builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: const Text('Set M-PIN'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: p1, obscureText: true, keyboardType: TextInputType.number, maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'New PIN (4–6 digits)', counterText: '')),
          TextField(controller: p2, obscureText: true, keyboardType: TextInputType.number, maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Confirm PIN', counterText: '')),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(err!, style: const TextStyle(color: Colors.red, fontSize: 12))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            final a = p1.text.trim(), b = p2.text.trim();
            if (a.length < 4) { setD(() => err = 'PIN must be at least 4 digits'); return; }
            if (a != b) { setD(() => err = 'PINs do not match'); return; }
            Navigator.pop(ctx, true);
          }, child: const Text('Save')),
        ],
      ),
    ));
    if (ok == true) {
      await Lock.setPin(p1.text.trim());
      _hasPin = true;
      if (mounted) { setState(() {}); ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('M-PIN set ✓'), backgroundColor: Color(0xFF16A34A))); }
    }
  }

  Future<void> _toggleEnabled(bool on) async {
    if (on && !await Lock.hasPin()) {
      await _setPinDialog();
      if (!await Lock.hasPin()) return; // user cancelled
    }
    await Lock.setEnabled(on);
    setState(() => _enabled = on);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('App Lock')),
      body: _loading ? const Center(child: CircularProgressIndicator()) : ListView(
        padding: const EdgeInsets.all(8),
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.lock, color: kBlue),
            title: const Text('Enable App Lock', style: TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Ask for PIN / fingerprint every time the app opens'),
            value: _enabled, activeColor: const Color(0xFF16A34A),
            onChanged: _toggleEnabled,
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.pin, color: kPurple),
            title: Text(_hasPin ? 'Change M-PIN' : 'Set M-PIN'),
            subtitle: const Text('4–6 digit PIN'),
            trailing: const Icon(Icons.chevron_right),
            onTap: _setPinDialog,
          ),
          SwitchListTile(
            secondary: const Icon(Icons.fingerprint, color: kBlue),
            title: const Text('Fingerprint / Face unlock'),
            subtitle: Text(_bioAvailable ? 'Use biometric when available' : 'No biometric enrolled on this device'),
            value: _bio && _bioAvailable,
            activeColor: const Color(0xFF16A34A),
            onChanged: _bioAvailable ? (v) async { await Lock.setBiometricPref(v); setState(() => _bio = v); } : null,
          ),
        ],
      ),
    );
  }
}
