import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'persistence.dart';

class AuthException implements Exception {
  AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

class Account {
  Account({
    required this.id,
    required this.email,
    required this.name,
    required this.salt,
    required this.hash,
    required this.createdAt,
    this.lastLoginAt,
  });

  final String id;
  final String email;
  String name;
  String salt;
  String hash;
  final DateTime createdAt;
  DateTime? lastLoginAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'name': name,
        'salt': salt,
        'hash': hash,
        'createdAt': createdAt.toIso8601String(),
        'lastLoginAt': lastLoginAt?.toIso8601String(),
      };

  factory Account.fromJson(Map<String, dynamic> j) => Account(
        id: j['id'] as String,
        email: j['email'] as String,
        name: j['name'] as String? ?? '',
        salt: j['salt'] as String,
        hash: j['hash'] as String,
        createdAt: DateTime.parse(j['createdAt'] as String),
        lastLoginAt: j['lastLoginAt'] == null
            ? null
            : DateTime.parse(j['lastLoginAt'] as String),
      );
}

/// Local accounts. Passwords are never stored: only a per-account random
/// salt and a PBKDF2-HMAC-SHA256 derived key. This protects accounts that
/// share a device; it is not a substitute for server-side authentication
/// once data must sync across devices (see README).
class AuthService {
  AuthService(this._kv);

  final KeyValueStore _kv;
  static const _kAccounts = 'accounts';
  static const _kCurrent = 'currentAccount';
  static const iterations = 20000;
  static const maxFailures = 5;
  static const lockout = Duration(seconds: 30);

  final List<Account> accounts = [];
  String? currentId;
  int _failures = 0;
  DateTime? _lockedUntil;

  Account? get current {
    for (final a in accounts) {
      if (a.id == currentId) return a;
    }
    return null;
  }

  Future<void> load() async {
    final raw = await _kv.read(_kAccounts);
    accounts.clear();
    if (raw != null) {
      accounts.addAll((jsonDecode(raw) as List)
          .map((e) => Account.fromJson((e as Map).cast())));
    }
    currentId = await _kv.read(_kCurrent);
    if (current == null) currentId = null;
  }

  Future<void> _save() =>
      _kv.write(_kAccounts, jsonEncode(accounts.map((a) => a.toJson()).toList()));

  static String normaliseEmail(String e) => e.trim().toLowerCase();

  static String? validateEmail(String e) {
    final v = normaliseEmail(e);
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) {
      return 'Enter a valid email address.';
    }
    return null;
  }

  static String? validatePassword(String p) {
    if (p.length < 8) return 'Use at least 8 characters.';
    if (!RegExp(r'[A-Za-z]').hasMatch(p) || !RegExp(r'\d').hasMatch(p)) {
      return 'Use at least one letter and one number.';
    }
    return null;
  }

  Future<Account> signUp({
    required String email,
    required String name,
    required String password,
  }) async {
    final emailError = validateEmail(email);
    if (emailError != null) throw AuthException(emailError);
    final pwError = validatePassword(password);
    if (pwError != null) throw AuthException(pwError);
    if (name.trim().isEmpty) throw AuthException('Enter your name.');
    final e = normaliseEmail(email);
    if (accounts.any((a) => a.email == e)) {
      throw AuthException('An account with this email already exists on '
          'this device. Log in instead.');
    }
    final salt = _randomSalt();
    final account = Account(
      id: 'acct-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}',
      email: e,
      name: name.trim(),
      salt: salt,
      hash: derive(password, salt),
      createdAt: DateTime.now(),
      lastLoginAt: DateTime.now(),
    );
    accounts.add(account);
    currentId = account.id;
    await _save();
    await _kv.write(_kCurrent, account.id);
    return account;
  }

  Future<Account> logIn(String email, String password) async {
    final now = DateTime.now();
    if (_lockedUntil != null && now.isBefore(_lockedUntil!)) {
      final s = _lockedUntil!.difference(now).inSeconds + 1;
      throw AuthException('Too many attempts. Try again in $s seconds.');
    }
    final e = normaliseEmail(email);
    final matches = accounts.where((a) => a.email == e);
    final account = matches.isEmpty ? null : matches.first;
    final ok =
        account != null && _constantTimeEquals(derive(password, account.salt), account.hash);
    if (!ok) {
      _failures++;
      if (_failures >= maxFailures) {
        _lockedUntil = now.add(lockout);
        _failures = 0;
      }
      throw AuthException('Email or password is incorrect.');
    }
    _failures = 0;
    account.lastLoginAt = now;
    currentId = account.id;
    await _save();
    await _kv.write(_kCurrent, account.id);
    return account;
  }

  Future<void> logOut() async {
    currentId = null;
    await _kv.delete(_kCurrent);
  }

  Future<void> changePassword(String oldPassword, String newPassword) async {
    final a = current;
    if (a == null) throw AuthException('Not logged in.');
    if (!_constantTimeEquals(derive(oldPassword, a.salt), a.hash)) {
      throw AuthException('Current password is incorrect.');
    }
    final pwError = validatePassword(newPassword);
    if (pwError != null) throw AuthException(pwError);
    a.salt = _randomSalt();
    a.hash = derive(newPassword, a.salt);
    await _save();
  }

  Future<void> rename(String name) async {
    final a = current;
    if (a == null) return;
    a.name = name;
    await _save();
  }

  Future<void> deleteCurrent() async {
    final id = currentId;
    accounts.removeWhere((a) => a.id == id);
    await _save();
    await logOut();
  }

  static String _randomSalt() {
    final r = math.Random.secure();
    return base64UrlEncode(List.generate(16, (_) => r.nextInt(256)));
  }

  /// PBKDF2-HMAC-SHA256, 32-byte output, base64-encoded.
  static String derive(String password, String salt) {
    final hmac = Hmac(sha256, utf8.encode(password));
    final saltBytes = utf8.encode(salt);
    final block = Uint8List.fromList([...saltBytes, 0, 0, 0, 1]);
    var u = hmac.convert(block).bytes;
    final out = List<int>.from(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return base64Encode(out);
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
