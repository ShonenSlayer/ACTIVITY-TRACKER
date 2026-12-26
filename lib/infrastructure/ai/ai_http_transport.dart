import '../../domain/services/ai_provider_contract.dart';
import 'ai_http_transport_stub.dart'
    if (dart.library.io) 'ai_http_transport_native.dart'
    if (dart.library.js_interop) 'ai_http_transport_web.dart';

/// Normalized response from a bounded local/external HTTP JSON call.
final class AiHttpResponse {
  const AiHttpResponse({required this.statusCode, required this.body});

  final int statusCode;
  final String body;
}

/// Platform-neutral transport abstraction implemented natively via `dart:io`
/// and on Web via `dart:js_interop` `fetch` + `AbortController`.
abstract interface class AiHttpTransport {
  static const int maxResponseBytes = 512 * 1024; // 512 KiB defensive limit

  Future<AiHttpResponse> sendJson({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    required Duration timeout,
    String? body,
    AiCancellationToken? cancellationToken,
    int maxResponseBytes = maxResponseBytes,
    bool followRedirects = true,
  });
}

AiHttpTransport createPlatformAiHttpTransport() => createAiHttpTransportImpl();
