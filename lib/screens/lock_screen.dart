import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../lock.dart';
import '../main.dart';

/// Shown on app open when App Lock is enabled. Requires biometric or M-PIN.
class LockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;
  const LockScreen({super.key, required this.onUnlocked});
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final _pin = TextEditingController();
  String? _error;
  bool _bioAvailable = false;

  @override
  void initState() { super.initState(); _tryBiometric(); }

  Future<void> _tryBiometric() async {
    _bioAvailable = await Lock.biometricAvailable();
    if (mounted) setState(() {});
    if (_bioAvailable && await Lock.biometricPref()) {
      final ok = await Lock.authenticateBiometric();
      if (ok) widget.onUnlocked();
    }
  }

  Future<void> _submitPin() async {
    if (await Lock.verifyPin(_pin.text.trim())) {
      widget.onUnlocked();
    } else {
      setState(() => _error = 'Wrong PIN');
      _pin.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(child: Center(child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Image.asset('assets/logo_new.png', height: 90, fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Image.asset('assets/icon.png', height: 84)),
          const SizedBox(height: 16),
          const Text('App Locked', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kInk)),
          const SizedBox(height: 4),
          const Text('Enter your M-PIN to continue', style: TextStyle(color: kMuted)),
          const SizedBox(height: 24),
          TextField(
            controller: _pin,
            keyboardType: TextInputType.number,
            obscureText: true,
            textAlign: TextAlign.center,
            maxLength: 6,
            style: const TextStyle(fontSize: 24, letterSpacing: 8, fontWeight: FontWeight.bold),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(counterText: '', hintText: '••••'),
            onSubmitted: (_) => _submitPin(),
          ),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_error!, style: const TextStyle(color: Colors.red))),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, height: 50, child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: kBlue),
            onPressed: _submitPin,
            child: const Text('Unlock', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          )),
          if (_bioAvailable) ...[
            const SizedBox(height: 18),
            TextButton.icon(
              onPressed: _tryBiometric,
              icon: const Icon(Icons.fingerprint, size: 26),
              label: const Text('Use fingerprint / face'),
              style: TextButton.styleFrom(foregroundColor: kBlue),
            ),
          ],
        ]),
      ))),
    );
  }
}
