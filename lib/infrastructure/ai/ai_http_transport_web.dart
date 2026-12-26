import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import '../../core/errors/domain_errors.dart';
import '../../domain/services/ai_provider_contract.dart';
import 'ai_http_transport.dart';

@JS('AbortController')
extension type _AbortController._(JSObject _) implements JSObject {
  external factory _AbortController();
  external JSObject get signal;
  external void abort();
}

@JS('fetch')
external JSPromise<_JsResponse> _jsFetch(String url, JSObject init);

extension type _JsResponse._(JSObject _) implements JSObject {
  external int get status;
  external JSPromise<JSString> text();
}

/// Web `fetch` transport respecting browser CORS and Content-Security-Policy cleanly.
final class WebAiHttpTransport implements AiHttpTransport {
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
  }) async {
    if (cancellationToken?.isCancelled == true) {
      throw const ValidationException('Cancelled by user.');
    }
    final controller = _AbortController();
    cancellationToken?.addListener(() {
      try {
        controller.abort();
      } catch (_) {}
    });

    final jsHeaders = JSObject();
    headers.forEach((k, v) {
      jsHeaders[k] = v.toJS;
    });
    final init = JSObject();
    init['method'] = method.toJS;
    init['headers'] = jsHeaders;
    init['signal'] = controller.signal;
    init['redirect'] = (followRedirects ? 'follow' : 'error').toJS;
    if (body != null) {
      init['body'] = body.toJS;
    }

    final resp = await _jsFetch(uri.toString(), init).toDart.timeout(
      timeout,
      onTimeout: () {
        controller.abort();
        throw TimeoutException('AI Web fetch request timed out.', timeout);
      },
    );
    final text = (await resp.text().toDart).toDart;
    if (text.length > maxResponseBytes) {
      throw const ValidationException(
        'HTTP endpoint response exceeded the safety size limit.',
      );
    }
    return AiHttpResponse(statusCode: resp.status, body: text);
  }
}

AiHttpTransport createAiHttpTransportImpl() => WebAiHttpTransport();
