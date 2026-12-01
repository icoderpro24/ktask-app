import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-lock: fingerprint/face (local_auth) + a 4–6 digit M-PIN fallback.
class Lock {
  static final LocalAuthentication _auth = LocalAuthentication();

  static String _hash(String pin) => sha256.convert(utf8.encode('ktask:$pin')).toString();

  static Future<bool> isEnabled() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getBool('lock_enabled') ?? false;
    } catch (_) { return false; }
  }

  static Future<bool> biometricPref() async {
    try {
      final p = await SharedPreferences.getInstance();
      return p.getBool('lock_biometric') ?? true;
    } catch (_) { return true; }
  }

  static Future<void> setEnabled(bool on) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('lock_enabled', on);
  }

  static Future<void> setBiometricPref(bool on) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('lock_biometric', on);
  }

  static Future<void> setPin(String pin) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('lock_pin', _hash(pin));
  }

  static Future<bool> hasPin() async {
    final p = await SharedPreferences.getInstance();
    return (p.getString('lock_pin') ?? '').isNotEmpty;
  }

  static Future<bool> verifyPin(String pin) async {
    final p = await SharedPreferences.getInstance();
    return (p.getString('lock_pin') ?? '') == _hash(pin);
  }

  /// True if the device actually has fingerprint/face enrolled.
  static Future<bool> biometricAvailable() async {
    try {
      final can = await _auth.canCheckBiometrics || await _auth.isDeviceSupported();
      if (!can) return false;
      final list = await _auth.getAvailableBiometrics();
      return list.isNotEmpty;
    } catch (_) { return false; }
  }

  static Future<bool> authenticateBiometric() async {
    try {
      return await _auth.authenticate(
        localizedReason: 'Unlock Kiran Task Manager',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } catch (_) { return false; }
  }
}
