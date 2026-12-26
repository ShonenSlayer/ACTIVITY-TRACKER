import '../../domain/services/ai_provider_contract.dart';
import 'ai_http_transport.dart';

final class _UnsupportedAiHttpTransport implements AiHttpTransport {
  @override
  Future<AiHttpResponse> sendJson({
    required String method,
    required Uri uri,
    required Map<String, String> headers,
    required Duration timeout,
    String? body,
    AiCancellationToken? cancellationToken,
    int maxResponseBytes = AiHttpTransport.maxResponseBytes,
    bool followRedirects = true,
  }) {
    throw UnsupportedError(
      'HTTP AI transport is unavailable on this platform.',
    );
  }
}

AiHttpTransport createAiHttpTransportImpl() => _UnsupportedAiHttpTransport();
