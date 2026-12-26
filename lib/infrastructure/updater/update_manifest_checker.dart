import '../../domain/services/update_manifest_codec.dart';
import '../ai/ai_http_transport.dart';

/// Opt-in HTTPS/loopback release update manifest checker (`REQ-NFR-12`).
/// Background update checks are disabled by default; network calls happen only
/// on explicit user trigger, carry zero telemetry/cookies, and enforce 64 KiB cap
/// plus Ed25519 signature verification before surfacing results.
final class UpdateManifestChecker {
  UpdateManifestChecker({AiHttpTransport? transport})
    : _transport = transport ?? createPlatformAiHttpTransport();

  final AiHttpTransport _transport;

  Future<UpdateManifestVerificationResult> checkExplicitly({
    required String manifestUrl,
    required String currentVersion,
    required List<int> trustedEd25519PublicKeyBytes,
    Duration timeout = const Duration(seconds: 6),
  }) async {
    final uri = Uri.tryParse(manifestUrl.trim());
    if (uri == null ||
        !uri.isAbsolute ||
        (uri.scheme.toLowerCase() != 'https' &&
            !(uri.scheme.toLowerCase() == 'http' &&
                (uri.host == '127.0.0.1' || uri.host == 'localhost'))) ||
        uri.userInfo.isNotEmpty) {
      return const UpdateManifestVerificationResult(
        kind: UpdateCheckOutcomeKind.invalidManifest,
        message: 'Update manifest URL must be clean HTTPS (or localhost test endpoint) without embedded credentials.',
      );
    }

    final resp = await _transport.sendJson(
      method: 'GET',
      uri: uri,
      headers: const {'Accept': 'application/json'},
      timeout: timeout,
      maxResponseBytes: UpdateManifestCodec.maxManifestBytes,
      followRedirects: false,
    );
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      return UpdateManifestVerificationResult(
        kind: UpdateCheckOutcomeKind.invalidManifest,
        message: 'Update server returned HTTP ${resp.statusCode}.',
      );
    }

    return UpdateManifestCodec.parseAndVerify(
      manifestJson: resp.body,
      currentVersion: currentVersion,
      trustedEd25519PublicKeyBytes: trustedEd25519PublicKeyBytes,
    );
  }
}
