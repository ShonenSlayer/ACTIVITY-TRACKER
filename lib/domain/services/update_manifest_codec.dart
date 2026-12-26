import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Parsed semantic + build version (`major.minor.patch+build`).
final class SemanticBuildVersion implements Comparable<SemanticBuildVersion> {
  const SemanticBuildVersion({
    required this.major,
    required this.minor,
    required this.patch,
    required this.build,
  });

  final int major;
  final int minor;
  final int patch;
  final int build;

  static SemanticBuildVersion? tryParse(String raw) {
    final m = RegExp(r'^(\d+)\.(\d+)\.(\d+)(?:\+(\d+))?$')
        .firstMatch(raw.trim());
    if (m == null) return null;
    return SemanticBuildVersion(
      major: int.parse(m.group(1)!),
      minor: int.parse(m.group(2)!),
      patch: int.parse(m.group(3)!),
      build: int.tryParse(m.group(4) ?? '0') ?? 0,
    );
  }

  @override
  int compareTo(SemanticBuildVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    if (patch != other.patch) return patch.compareTo(other.patch);
    return build.compareTo(other.build);
  }

  String get normalized => '$major.$minor.$patch+$build';
}

enum UpdateCheckOutcomeKind {
  upToDate,
  updateAvailable,
  invalidSignature,
  invalidManifest,
}

final class SignedUpdateManifest {
  const SignedUpdateManifest({
    required this.schema,
    required this.version,
    required this.releaseDateIso,
    required this.downloadUrl,
    required this.releaseNotesUrl,
    required this.windowsPortableSha256,
    required this.webPwaSha256,
    required this.signatureBase64,
  });

  final String schema;
  final String version;
  final String releaseDateIso;
  final String downloadUrl;
  final String releaseNotesUrl;
  final String windowsPortableSha256;
  final String webPwaSha256;
  final String signatureBase64;

  String canonicalSigningPayload() => [
    schema,
    version,
    releaseDateIso,
    downloadUrl,
    releaseNotesUrl,
    windowsPortableSha256.toLowerCase(),
    webPwaSha256.toLowerCase(),
  ].join('|');
}

final class UpdateManifestVerificationResult {
  const UpdateManifestVerificationResult({
    required this.kind,
    required this.message,
    this.manifest,
    this.latestVersion,
  });

  final UpdateCheckOutcomeKind kind;
  final String message;
  final SignedUpdateManifest? manifest;
  final SemanticBuildVersion? latestVersion;
}

/// Pure-Dart Ed25519 signed update-manifest parser and verifier (`alt-update-manifest/v1`).
/// Update checking is strictly opt-in (default OFF) and verifies cryptographic
/// signatures and HTTPS release links offline before advising the user.
abstract final class UpdateManifestCodec {
  static const String schemaId = 'alt-update-manifest/v1';
  static const int maxManifestBytes = 64 * 1024; // 64 KiB bound

  static final RegExp _sha256Hex = RegExp(r'^[a-fA-F0-9]{64}$');

  static bool isTrustedHttpsUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    return uri != null &&
        uri.isAbsolute &&
        uri.scheme.toLowerCase() == 'https' &&
        uri.host.trim().isNotEmpty &&
        !uri.hasAuthority == false &&
        uri.userInfo.isEmpty;
  }

  static Future<UpdateManifestVerificationResult> parseAndVerify({
    required String manifestJson,
    required String currentVersion,
    required List<int> trustedEd25519PublicKeyBytes,
  }) async {
    if (utf8.encode(manifestJson).length > maxManifestBytes) {
      return const UpdateManifestVerificationResult(
        kind: UpdateCheckOutcomeKind.invalidManifest,
        message: 'Manifest exceeds 64 KiB safety size limit.',
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(manifestJson);
    } catch (_) {
      return const UpdateManifestVerificationResult(
        kind: UpdateCheckOutcomeKind.invalidManifest,
        message: 'Invalid JSON syntax in update manifest.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      return const UpdateManifestVerificationResult(
        kind: UpdateCheckOutcomeKind.invalidManifest,
        message: 'Update manifest root must be a JSON object.',
      );
    }

    final schema = decoded['schema']?.toString() ?? '';
    final versionStr = decoded['version']?.toString() ?? '';
    final dateIso = decoded['release_date_iso']?.toString() ?? '';
    final downloadUrl = decoded['download_url']?.toString() ?? '';
    final notesUrl = decoded['release_notes_url']?.toString() ?? '';
    final winHash = decoded['windows_portable_sha256']?.toString() ?? '';
    final webHash = decoded['web_pwa_sha256']?.toString() ?? '';
    final sigB64 = decoded['ed25519_signature_b64']?.toString() ?? '';

    if (schema != schemaId) {
      return const UpdateManifestVerificationResult(
        kind: UpdateCheckOutcomeKind.invalidManifest,
        message: 'Unsupported update manifest schema.',
      );
    }

    final latestVer = SemanticBuildVersion.tryParse(versionStr);
    final currentVer = SemanticBuildVersion.tryParse(currentVersion);
    if (latestVer == null || currentVer == null) {
      return const UpdateManifestVerificationResult(
        kind: UpdateCheckOutcomeKind.invalidManifest,
        message: 'Malformed semantic version in update manifest.',
      );
    }

    if (!isTrustedHttpsUrl(downloadUrl) || !isTrustedHttpsUrl(notesUrl)) {
      return const UpdateManifestVerificationResult(
        kind: UpdateCheckOutcomeKind.invalidManifest,
        message:
            'Manifest URLs must use clean HTTPS origins without credentials.',
      );
    }

    if (!_sha256Hex.hasMatch(winHash) || !_sha256Hex.hasMatch(webHash)) {
      return const UpdateManifestVerificationResult(
        kind: UpdateCheckOutcomeKind.invalidManifest,
        message:
            'Manifest SHA-256 package digests must be 64-char hex strings.',
      );
    }

    Uint8List sigBytes;
    try {
      sigBytes = Uint8List.fromList(base64Decode(sigB64.trim()));
    } catch (_) {
      return const UpdateManifestVerificationResult(
        kind: UpdateCheckOutcomeKind.invalidSignature,
        message: 'Malformed base64 Ed25519 signature.',
      );
    }
    if (sigBytes.length != 64 || trustedEd25519PublicKeyBytes.length != 32) {
      return const UpdateManifestVerificationResult(
        kind: UpdateCheckOutcomeKind.invalidSignature,
        message: 'Invalid Ed25519 signature or public-key length.',
      );
    }

    final manifest = SignedUpdateManifest(
      schema: schema,
      version: latestVer.normalized,
      releaseDateIso: dateIso,
      downloadUrl: downloadUrl,
      releaseNotesUrl: notesUrl,
      windowsPortableSha256: winHash.toLowerCase(),
      webPwaSha256: webHash.toLowerCase(),
      signatureBase64: sigB64.trim(),
    );

    final alg = Ed25519();
    final ok = await alg.verify(
      utf8.encode(manifest.canonicalSigningPayload()),
      signature: Signature(
        sigBytes,
        publicKey: SimplePublicKey(
          trustedEd25519PublicKeyBytes,
          type: KeyPairType.ed25519,
        ),
      ),
    );
    if (!ok) {
      return UpdateManifestVerificationResult(
        kind: UpdateCheckOutcomeKind.invalidSignature,
        message: 'Ed25519 manifest signature check failed — manifest rejected for safety.',
        manifest: manifest,
      );
    }

    if (latestVer.compareTo(currentVer) > 0) {
      return UpdateManifestVerificationResult(
        kind: UpdateCheckOutcomeKind.updateAvailable,
        message:
            'Verified signed update ${latestVer.normalized} is available (current: ${currentVer.normalized}).',
        manifest: manifest,
        latestVersion: latestVer,
      );
    }

    return UpdateManifestVerificationResult(
      kind: UpdateCheckOutcomeKind.upToDate,
      message:
          'Application ${currentVer.normalized} is up to date (verified manifest ${latestVer.normalized}).',
      manifest: manifest,
      latestVersion: latestVer,
    );
  }
}
