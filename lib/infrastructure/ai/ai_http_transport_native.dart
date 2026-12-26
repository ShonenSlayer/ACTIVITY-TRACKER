import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/errors/domain_errors.dart';
import '../../domain/services/ai_provider_contract.dart';
import 'ai_http_transport.dart';

final class NativeAiHttpTransport implements AiHttpTransport {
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
    final client = HttpClient();
    client.connectionTimeout = timeout;
    cancellationToken?.addListener(() {
      try {
        client.close(force: true);
      } catch (_) {}
    });

    try {
      final req = await client.openUrl(method, uri).timeout(timeout);
      req.followRedirects = followRedirects;
      headers.forEach((k, v) {
        if (k.contains('\r') ||
            k.contains('\n') ||
            v.contains('\r') ||
            v.contains('\n')) {
          throw const ValidationException(
            'Rejected invalid HTTP header control character.',
          );
        }
        req.headers.set(k, v);
      });
      if (body != null) {
        req.add(utf8.encode(body));
      }
      final resp = await req.close().timeout(timeout);
      final chunks = <int>[];
      await for (final chunk in resp.timeout(timeout)) {
        if (cancellationToken?.isCancelled == true) {
          throw const ValidationException('Cancelled by user.');
        }
        chunks.addAll(chunk);
        if (chunks.length > maxResponseBytes) {
          throw const ValidationException(
            'HTTP endpoint response exceeded the safety size limit.',
          );
        }
      }
      return AiHttpResponse(
        statusCode: resp.statusCode,
        body: utf8.decode(chunks, allowMalformed: true),
      );
    } finally {
      try {
        client.close(force: true);
      } catch (_) {}
    }
  }
}

AiHttpTransport createAiHttpTransportImpl() => NativeAiHttpTransport();
