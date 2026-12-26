import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Async OS keystore / keychain bridge supplementing synchronous Win32 DPAPI.
///
/// Explicitly reports `isHardwareOrOsKeystore == false` on Web so browser
/// storage is never equated with hardware-backed OS key protection.
abstract interface class SecureKeyStorageAdapter {
  bool get isHardwareOrOsKeystore;
  String get storageBackendName;
  Future<bool> isAvailable();
  Future<String?> readSecret(String key);
  Future<void> writeSecret(String key, String value);
  Future<void> deleteSecret(String key);
}

/// Real cross-OS secure keystore adapter backed by `flutter_secure_storage`
/// (Android Keystore, Apple Keychain, Linux libsecret, Windows Credential Vault).
final class PluginSecureKeyStorageAdapter implements SecureKeyStorageAdapter {
  PluginSecureKeyStorageAdapter({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
            aOptions: AndroidOptions(),
            mOptions: MacOsOptions(usesDataProtectionKeychain: true),
            lOptions: LinuxOptions(),
            wOptions: WindowsOptions(),
          );

  final FlutterSecureStorage _storage;

  @override
  bool get isHardwareOrOsKeystore => !kIsWeb;

  @override
  String get storageBackendName =>
      kIsWeb ? 'web_no_os_keystore' : 'flutter_secure_storage';

  @override
  Future<bool> isAvailable() async {
    if (kIsWeb) return false;
    try {
      await _storage.containsKey(key: '_alt_keystore_probe');
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> readSecret(String key) async {
    if (kIsWeb) return null;
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeSecret(String key, String value) async {
    if (kIsWeb) {
      throw UnsupportedError(
        'Browser storage does not provide an OS hardware keystore.',
      );
    }
    await _storage.write(key: key, value: value);
  }

  @override
  Future<void> deleteSecret(String key) async {
    if (kIsWeb) return;
    try {
      await _storage.delete(key: key);
    } catch (_) {}
  }
}

/// Fallback adapter for platforms or headless test contexts without OS vaults.
final class UnavailableSecureKeyStorageAdapter
    implements SecureKeyStorageAdapter {
  const UnavailableSecureKeyStorageAdapter();

  @override
  bool get isHardwareOrOsKeystore => false;

  @override
  String get storageBackendName => 'unavailable';

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<String?> readSecret(String key) async => null;

  @override
  Future<void> writeSecret(String key, String value) async {
    throw UnsupportedError('OS secure key storage is unavailable.');
  }

  @override
  Future<void> deleteSecret(String key) async {}
}
