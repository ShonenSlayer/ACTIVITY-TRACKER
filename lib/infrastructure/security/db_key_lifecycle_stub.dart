import 'package:activity_learning_tracker/domain/services/db_key_envelope_codec.dart';

/// Current at-rest database encryption & lock status surfaced safely to UI.
/// Never contains raw keys, salts, or passphrases.
enum DbStartupStatus {
  /// Unlocked & ready to open with `hexKey256` (`encryptionActive == true`).
  readyEncrypted,

  /// Pre-existing unencrypted Phase 14-25 database detected without `.keymeta.json`.
  readyLegacyUnencrypted,

  /// Non-native platform (e.g. Web/Wasm) where origin sandbox governs storage.
  notApplicable,

  /// Database uses passphrase protection and requires user unlock.
  passphraseRequired,

  /// User supplied an incorrect database passphrase.
  wrongPassphrase,

  /// Brand-new native DB on a host without an OS keystore; passphrase setup required.
  passphraseSetupRequired,

  /// Encrypted DB metadata exists for OS protection, but OS keystore failed/unavailable.
  osKeyUnavailable,

  /// Encrypted `.sqlite` file exists, but `.keymeta.json` is missing.
  missingKeyMetadata,

  /// `.keymeta.json` is present but malformed or failed validation.
  corruptedKeyMetadata,
}

final class DbStartupResolution {
  const DbStartupResolution({
    required this.status,
    required this.mode,
    required this.osKeyProtectorAvailable,
    this.hexKey256,
    this.keyId,
    this.message,
  });

  final DbStartupStatus status;
  final DbProtectionMode mode;
  final bool osKeyProtectorAvailable;
  final String? hexKey256;
  final String? keyId;
  final String? message;

  bool get canOpenDatabase =>
      status == DbStartupStatus.readyEncrypted ||
      status == DbStartupStatus.readyLegacyUnencrypted ||
      status == DbStartupStatus.notApplicable;

  bool get isEncrypted => status == DbStartupStatus.readyEncrypted;

  /// Safe printable status copy without secrets or full host paths.
  DatabaseSecuritySummary toSafeSummary({String? cipherName}) =>
      DatabaseSecuritySummary(
        supportedOnPlatform: status != DbStartupStatus.notApplicable,
        encryptionActive: isEncrypted,
        mode: mode,
        osKeyProtectorAvailable: osKeyProtectorAvailable,
        cipherName: cipherName,
        keyId: keyId,
        status: status,
        statusMessage: message,
      );
}

final class DatabaseSecuritySummary {
  const DatabaseSecuritySummary({
    this.supportedOnPlatform = false,
    this.encryptionActive = false,
    this.mode = DbProtectionMode.legacyUnencrypted,
    this.osKeyProtectorAvailable = false,
    this.cipherName,
    this.keyId,
    this.status = DbStartupStatus.notApplicable,
    this.statusMessage,
  });

  final bool supportedOnPlatform;
  final bool encryptionActive;
  final DbProtectionMode mode;
  final bool osKeyProtectorAvailable;
  final String? cipherName;
  final String? keyId;
  final DbStartupStatus status;
  final String? statusMessage;
}

abstract interface class DbKeyLifecycleManager {
  bool get isPlatformSupported;
  bool get isOsProtectorSupported;

  Future<DbStartupResolution> resolveStartupOpen({
    required String databaseName,
    String? nativeDirectoryPath,
    String? passphrase,
    String? recoveryHexKey256,
  });

  Future<DbStartupResolution> switchProtectionMode({
    required String databaseName,
    required String currentHexKey256,
    required DbProtectionMode targetMode,
    String? nativeDirectoryPath,
    String? newPassphrase,
  });

  Future<String> encryptPlaintextDatabase({
    required String databaseName,
    required DbProtectionMode targetMode,
    String? nativeDirectoryPath,
    String? passphrase,
  });
}

DbKeyLifecycleManager createDbKeyLifecycleManager() =>
    const _StubDbKeyLifecycleManager();

final class _StubDbKeyLifecycleManager implements DbKeyLifecycleManager {
  const _StubDbKeyLifecycleManager();

  @override
  bool get isPlatformSupported => false;

  @override
  bool get isOsProtectorSupported => false;

  @override
  Future<DbStartupResolution> resolveStartupOpen({
    required String databaseName,
    String? nativeDirectoryPath,
    String? passphrase,
    String? recoveryHexKey256,
  }) async {
    return const DbStartupResolution(
      status: DbStartupStatus.notApplicable,
      mode: DbProtectionMode.legacyUnencrypted,
      osKeyProtectorAvailable: false,
      message:
          'Web storage relies on browser origin sandboxing (OPFS/IndexedDB).',
    );
  }

  @override
  Future<DbStartupResolution> switchProtectionMode({
    required String databaseName,
    required String currentHexKey256,
    required DbProtectionMode targetMode,
    String? nativeDirectoryPath,
    String? newPassphrase,
  }) {
    throw UnsupportedError(
      'Native database encryption key lifecycle is unavailable on this platform.',
    );
  }

  @override
  Future<String> encryptPlaintextDatabase({
    required String databaseName,
    required DbProtectionMode targetMode,
    String? nativeDirectoryPath,
    String? passphrase,
  }) {
    throw UnsupportedError(
      'Native database encryption is unavailable on this platform.',
    );
  }
}
