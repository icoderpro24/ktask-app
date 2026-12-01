import 'package:flutter/material.dart';
import '../api.dart';
import '../main.dart';
import '../push.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _id = TextEditingController();
  final _otp = TextEditingController();
  bool _otpStage = false;
  bool _busy = false;
  int _userId = 0;
  String? _sentTo;
  String? _error;

  Future<void> _sendOtp() async {
    setState(() { _busy = true; _error = null; });
    try {
      final j = await Api.sendOtp(_id.text.trim());
      setState(() {
        _otpStage = true;
        _userId = j['user_id'] as int;
        _sentTo = j['sent_to']?.toString();
      });
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    setState(() { _busy = true; _error = null; });
    try {
      await Api.verifyOtp(_userId, _otp.text.trim());
      Push.registerToken(); // send this device's FCM token now that we're logged in
      if (!mounted) return;
      Navigator.pushReplacement(
          context, MaterialPageRoute(builder: (_) => const HomeScreen()));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [kIndigo, kBlue, kPurple],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: Image.asset('assets/logo_new.png', height: 96, fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => Image.asset('assets/icon.png', height: 84))),
                      const SizedBox(height: 16),
                      const Text('Kiran Task Manager',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kInk)),
                      const SizedBox(height: 4),
                      Text(_otpStage ? 'Enter the OTP we sent you' : 'Assign • Track • Get things done',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: kMuted, fontSize: 13)),
                      const SizedBox(height: 24),

                      if (!_otpStage) ...[
                        TextField(
                          controller: _id,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Email or Mobile',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                        ),
                      ] else ...[
                        if (_sentTo != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text('OTP sent to $_sentTo',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.black54, fontSize: 12)),
                          ),
                        TextField(
                          controller: _otp,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 22, letterSpacing: 8, fontWeight: FontWeight.bold),
                          decoration: const InputDecoration(hintText: '••••••'),
                        ),
                      ],

                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
                        ),

                      const SizedBox(height: 18),
                      SizedBox(
                        height: 50,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: kBlue,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _busy ? null : (_otpStage ? _verify : _sendOtp),
                          child: _busy
                              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : Text(_otpStage ? 'Verify & Login' : 'Send OTP',
                                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      if (_otpStage)
                        TextButton(
                          onPressed: _busy ? null : () => setState(() { _otpStage = false; _otp.clear(); }),
                          child: const Text('Change email / mobile'),
                        ),
                    ],
                  ),
                ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
