import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Servicio de bloqueo de la app, exclusivamente con PIN.
///
/// El PIN NUNCA se guarda en texto plano: se almacena un SHA-256 con sal
/// aleatoria dentro del almacenamiento seguro del sistema (KeyStore en Android).
class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();

  static const _saltKey = 'pin_salt';
  static const _pinHashKey = 'pin_hash';
  // Clave que usó la versión con huella. Se borra al quitar el PIN para no
  // dejar preferencias antiguas, pero ya no se lee ni se escribe.
  static const _legacyBiometricKey = 'use_biometric';

  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  /// Longitudes permitidas para el PIN.
  static const minPinLength = 4;
  static const maxPinLength = 6;

  static bool isValidPin(String pin) =>
      pin.length >= minPinLength &&
      pin.length <= maxPinLength &&
      RegExp(r'^\d+$').hasMatch(pin);

  Future<bool> isPinConfigured() async {
    final hash = await _storage.read(key: _pinHashKey);
    return hash != null && hash.isNotEmpty;
  }

  /// Crea o cambia el PIN. Si se pasa el actual, se verifica antes.
  Future<void> setPin(String pin, {String? currentPin}) async {
    if (!isValidPin(pin)) {
      throw const AuthException('El PIN debe tener entre 4 y 6 números.');
    }
    if (currentPin != null && !await verifyPin(currentPin)) {
      throw const AuthException('El PIN actual no es correcto.');
    }

    final salt = _randomSalt();
    await _storage.write(key: _saltKey, value: salt);
    await _storage.write(key: _pinHashKey, value: _hash(pin, salt));
  }

  Future<bool> verifyPin(String pin) async {
    final salt = await _storage.read(key: _saltKey);
    final hash = await _storage.read(key: _pinHashKey);
    if (salt == null || hash == null) return false;
    return _hash(pin, salt) == hash;
  }

  /// Borra el PIN y cualquier preferencia antigua. No toca archivos ni BD.
  Future<void> clearPin() async {
    await _storage.delete(key: _saltKey);
    await _storage.delete(key: _pinHashKey);
    await _storage.delete(key: _legacyBiometricKey);
  }

  String _randomSalt() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64.encode(bytes);
  }

  String _hash(String pin, String salt) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();
}

class AuthException implements Exception {
  const AuthException(this.message);

  final String message;

  @override
  String toString() => message;
}
