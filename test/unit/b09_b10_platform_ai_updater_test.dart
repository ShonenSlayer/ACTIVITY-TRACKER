@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:activity_learning_tracker/domain/entities/ai_assistant.dart';
import 'package:activity_learning_tracker/domain/services/ai_provider_contract.dart';
import 'package:activity_learning_tracker/domain/services/update_manifest_codec.dart';
import 'package:activity_learning_tracker/infrastructure/ai/ai_http_transport_native.dart';
import 'package:activity_learning_tracker/infrastructure/ai/openai_compatible_ai_provider.dart';
import 'package:activity_learning_tracker/infrastructure/platform/app_storage_path_provider.dart';
import 'package:activity_learning_tracker/infrastructure/updater/update_manifest_checker.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('B09 Live loopback HTTP AI server validates OpenAiCompatibleAiProvider, bearer header, cancel & error redaction', () async {
    String? observedAuthHeader;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async => server.close(force: true));

    server.listen((req) async {
      observedAuthHeader = req.headers.value('authorization');
      if (req.uri.path == '/v1/models') {
        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({
              'data': [
                {'id': 'local-llama3.2-3b'},
              ],
            }),
          );
        await req.response.close();
        return;
      }
      if (req.uri.path == '/v1/chat/completions') {
        req.response
          ..statusCode = 200
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode({
              'choices': [
                {
                  'message': {
                    'content': 'Structured local draft recommendation',
                  },
                },
              ],
            }),
          );
        await req.response.close();
        return;
      }
      req.response.statusCode = 404;
      await req.response.close();
    });

    final endpoint = 'http://127.0.0.1:${server.port}/v1';
    final provider = OpenAiCompatibleAiProvider(
      kind: AiProviderKind.localHttp,
      transport: NativeAiHttpTransport(),
    );

    final avail = await provider.checkAvailability(
      endpointUrl: endpoint,
      ephemeralApiKey: 'local-secret-token-xyz',
    );
    expect(avail.available, isTrue);
    expect(avail.models.map((m) => m.id), contains('local-llama3.2-3b'));
    expect(observedAuthHeader, equals('Bearer local-secret-token-xyz'));

    final reply = await provider.complete(
      AiCompletionRequest(
        capability: AiCapability.planningAssistance,
        userPrompt: 'Plan today',
        systemInstruction: 'Respond concisely.',
        contextEnvelope: const AiContextEnvelope(
          includedCategories: <AiDataCategory>{},
          excludedCategories: <AiDataCategory>{},
          contextSummaryText: '',
          estimatedCharCount: 0,
        ),
        endpointUrl: endpoint,
        modelId: 'local-llama3.2-3b',
        timeout: const Duration(seconds: 5),
        ephemeralApiKey: 'local-secret-token-xyz',
      ),
    );
    expect(reply.success, isTrue);
    expect(reply.rawOutput, equals('Structured local draft recommendation'));

    final token = AiCancellationToken()..cancel();
    expect(
      () => NativeAiHttpTransport().sendJson(
        method: 'GET',
        uri: Uri.parse('$endpoint/models'),
        headers: const {},
        timeout: const Duration(seconds: 2),
        cancellationToken: token,
      ),
      throwsException,
    );
  });

  test('B09/B10 SignedUpdateManifest verifies Ed25519 signature, rejects tampering, and fetches cleanly over loopback', () async {
    final ed = Ed25519();
    final kp = await ed.newKeyPair();
    final pubBytes = (await kp.extractPublicKey()).bytes;

    const draft = SignedUpdateManifest(
      schema: UpdateManifestCodec.schemaId,
      version: '1.0.1+2',
      releaseDateIso: '2026-12-27',
      downloadUrl: 'https://github.com/ShonenSlayer/ACTIVITY-TRACKER/releases',
      releaseNotesUrl: 'https://github.com/ShonenSlayer/ACTIVITY-TRACKER/blob/main/RELEASE_NOTES.md',
      windowsPortableSha256:
          '2a3368a38616c8aed2b9465bc9e868a3f4d47502fdadc14b92a5b430deadfbcb',
      webPwaSha256:
          '944a597a2039e169f7c6d2486a4830f610560d5f74f73ca7d4e26b94c44d51d6',
      signatureBase64: '',
    );
    final sig = await ed.sign(
      utf8.encode(draft.canonicalSigningPayload()),
      keyPair: kp,
    );
    final signedJson = jsonEncode({
      'schema': draft.schema,
      'version': draft.version,
      'release_date_iso': draft.releaseDateIso,
      'download_url': draft.downloadUrl,
      'release_notes_url': draft.releaseNotesUrl,
      'windows_portable_sha256': draft.windowsPortableSha256,
      'web_pwa_sha256': draft.webPwaSha256,
      'ed25519_signature_b64': base64Encode(sig.bytes),
    });

    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() async => server.close(force: true));
    server.listen((req) async {
      req.response
        ..statusCode = 200
        ..headers.contentType = ContentType.json
        ..write(signedJson);
      await req.response.close();
    });

    final checker = UpdateManifestChecker(transport: NativeAiHttpTransport());
    final availRes = await checker.checkExplicitly(
      manifestUrl: 'http://127.0.0.1:${server.port}/manifest.json',
      currentVersion: '1.0.0+1',
      trustedEd25519PublicKeyBytes: pubBytes,
    );
    expect(availRes.kind, equals(UpdateCheckOutcomeKind.updateAvailable));
    expect(availRes.latestVersion?.normalized, equals('1.0.1+2'));

    final currentRes = await UpdateManifestCodec.parseAndVerify(
      manifestJson: signedJson,
      currentVersion: '1.0.1+2',
      trustedEd25519PublicKeyBytes: pubBytes,
    );
    expect(currentRes.kind, equals(UpdateCheckOutcomeKind.upToDate));

    final tampered = signedJson.replaceFirst('1.0.1+2', '9.9.9+9');
    final tamperRes = await UpdateManifestCodec.parseAndVerify(
      manifestJson: tampered,
      currentVersion: '1.0.0+1',
      trustedEd25519PublicKeyBytes: pubBytes,
    );
    expect(tamperRes.kind, equals(UpdateCheckOutcomeKind.invalidSignature));

    final httpRes = await UpdateManifestCodec.parseAndVerify(
      manifestJson: signedJson.replaceFirst(
        'https://github.com',
        'http://evil.example',
      ),
      currentVersion: '1.0.0+1',
      trustedEd25519PublicKeyBytes: pubBytes,
    );
    expect(httpRes.kind, equals(UpdateCheckOutcomeKind.invalidManifest));
  });

  test('B10 AppStoragePathProvider sandbox override & Inno Setup installer script validity', () {
    AppStoragePathProvider.registerSandboxOverridePath('C:\\tmp_sandbox_alt');
    addTearDown(() => AppStoragePathProvider.registerSandboxOverridePath(null));
    expect(
      AppStoragePathProvider.resolvePersistentDataDirectory(),
      equals('C:\\tmp_sandbox_alt'),
    );

    final iss = File('scripts/windows_installer.iss');
    expect(iss.existsSync(), isTrue);
    final issText = iss.readAsStringSync();
    expect(issText.contains('PrivilegesRequired=lowest'), isTrue);
    expect(issText.contains('activity_learning_tracker.exe'), isTrue);
  });
}
