import 'dart:convert';

import 'package:activity_learning_tracker/core/security/sensitive_data_redactor.dart';

/// Builds a strictly non-sensitive, user-inspectable support diagnostics bundle
/// (`REQ-SUP-01`), passing every string through [SensitiveDataRedactor] and
/// never embedding private note titles, note bodies, passphrases, keys, or OS paths.
abstract final class SupportDiagnosticsBuilder {
  static Map<String, dynamic> buildPayload({
    required String applicationName,
    required String version,
    required int schemaVersion,
    required String storageBackend,
    required bool isDurable,
    required String encryptionMode,
    required bool encryptionActive,
    required String localeCode,
    required String themeMode,
    required String density,
    required double textScale,
    required bool reduceMotion,
    required Map<String, int> aggregateCounts,
    required List<String> platformCapabilities,
    String? recentStatusMessage,
    DateTime? generatedAtUtc,
  }) {
    final now = (generatedAtUtc ?? DateTime.now().toUtc()).toUtc();
    final safeStatus =
        recentStatusMessage == null || recentStatusMessage.trim().isEmpty
        ? 'none'
        : SensitiveDataRedactor.redactText(recentStatusMessage, maxLength: 320);

    final sanitizedCaps = platformCapabilities
        .map((c) => SensitiveDataRedactor.redactText(c, maxLength: 160))
        .toList(growable: false);

    return <String, dynamic>{
      'format': 'alt-support-diagnostics/v1',
      'generatedAtUtc': now.toIso8601String(),
      'app': <String, dynamic>{
        'name': SensitiveDataRedactor.redactText(
          applicationName,
          maxLength: 80,
        ),
        'version': SensitiveDataRedactor.redactText(version, maxLength: 40),
        'schemaVersion': schemaVersion,
      },
      'storage': <String, dynamic>{
        'backend': SensitiveDataRedactor.redactText(
          storageBackend,
          maxLength: 80,
        ),
        'isDurable': isDurable,
        'encryptionActive': encryptionActive,
        'encryptionMode': SensitiveDataRedactor.redactText(
          encryptionMode,
          maxLength: 60,
        ),
      },
      'appearance': <String, dynamic>{
        'localeCode': SensitiveDataRedactor.redactText(
          localeCode,
          maxLength: 20,
        ),
        'themeMode': SensitiveDataRedactor.redactText(themeMode, maxLength: 30),
        'density': SensitiveDataRedactor.redactText(density, maxLength: 30),
        'textScale': double.parse(textScale.toStringAsFixed(2)),
        'reduceMotion': reduceMotion,
      },
      'aggregateCounts': Map<String, int>.from(aggregateCounts),
      'platformCapabilities': sanitizedCaps,
      'recentStatusMessage': safeStatus,
      'privacyGuarantees': <String>[
        'Zero private note titles, journal entries, passphrases, or encryption keys included.',
        'Zero local OS user profile paths or telemetry identifiers included.',
      ],
    };
  }

  static String buildPrettyJson({
    required String applicationName,
    required String version,
    required int schemaVersion,
    required String storageBackend,
    required bool isDurable,
    required String encryptionMode,
    required bool encryptionActive,
    required String localeCode,
    required String themeMode,
    required String density,
    required double textScale,
    required bool reduceMotion,
    required Map<String, int> aggregateCounts,
    required List<String> platformCapabilities,
    String? recentStatusMessage,
    DateTime? generatedAtUtc,
  }) {
    final payload = buildPayload(
      applicationName: applicationName,
      version: version,
      schemaVersion: schemaVersion,
      storageBackend: storageBackend,
      isDurable: isDurable,
      encryptionMode: encryptionMode,
      encryptionActive: encryptionActive,
      localeCode: localeCode,
      themeMode: themeMode,
      density: density,
      textScale: textScale,
      reduceMotion: reduceMotion,
      aggregateCounts: aggregateCounts,
      platformCapabilities: platformCapabilities,
      recentStatusMessage: recentStatusMessage,
      generatedAtUtc: generatedAtUtc,
    );
    return const JsonEncoder.withIndent('  ').convert(payload);
  }
}
