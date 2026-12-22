import 'dart:io';

import 'package:path/path.dart' as p;

Future<void> main(List<String> args) async {
  final root = args.isNotEmpty ? args[0] : 'build/web';
  final port = args.length > 1 ? int.parse(args[1]) : 8787;
  final rootDir = Directory(root).absolute;

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  // ignore: avoid_print
  print('Serving ${rootDir.path} at http://127.0.0.1:$port');

  await for (final request in server) {
    var relPath = request.uri.path;
    if (relPath == '/' || relPath.isEmpty) {
      relPath = '/index.html';
    }
    // Prevent path traversal.
    final normalized = p.normalize(relPath.substring(1));
    final file = File(p.join(rootDir.path, normalized));
    if (!p.isWithin(rootDir.path, file.path) || !await file.exists()) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      continue;
    }

    final ext = p.extension(file.path).toLowerCase();
    request.response.headers.contentType = switch (ext) {
      '.html' => ContentType.html,
      '.js' ||
      '.mjs' => ContentType('application', 'javascript', charset: 'utf-8'),
      '.wasm' => ContentType('application', 'wasm'),
      '.json' => ContentType.json,
      '.png' => ContentType('image', 'png'),
      '.css' => ContentType('text', 'css', charset: 'utf-8'),
      '.otf' || '.ttf' => ContentType('font', 'opentype'),
      _ => ContentType.binary,
    };

    // Enable COOP/COEP headers to test SharedArrayBuffer / OPFS worker support in Chrome.
    request.response.headers.set('Cross-Origin-Opener-Policy', 'same-origin');
    request.response.headers.set(
      'Cross-Origin-Embedder-Policy',
      'require-corp',
    );
    request.response.headers.set('Cache-Control', 'no-cache');

    await request.response.addStream(file.openRead());
    await request.response.close();
  }
}
