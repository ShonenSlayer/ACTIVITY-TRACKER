import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Connects to an isolated headless Chrome 158 instance via CDP to verify
/// POC-02 (Drift Wasm storage, reload persistence, multi-tab, fallback UI)
/// and POC-06 (Service Worker cache & offline reload).
Future<void> main() async {
  const chromePath = r'C:\Program Files\Google\Chrome\Application\chrome.exe';
  const baseUrl = 'http://127.0.0.1:8787/';
  const cdpPort = 9229;

  final userDataDir = await Directory.systemTemp.createTemp('poc_chrome_prof_');
  Process? chrome;
  try {
    chrome = await Process.start(chromePath, [
      '--headless=new',
      '--disable-gpu',
      '--no-first-run',
      '--no-default-browser-check',
      '--remote-debugging-port=$cdpPort',
      '--user-data-dir=${userDataDir.path}',
      '--window-size=1280,800',
      baseUrl,
    ]);

    final targets = await _waitForCdpTargets(cdpPort);
    final pageTarget = targets.firstWhere(
      (t) => t['type'] == 'page',
      orElse: () => throw StateError('No Chrome page target found.'),
    );
    final tab1Id = pageTarget['id'] as String;
    final cdp = await _CdpClient.connect(
      pageTarget['webSocketDebuggerUrl'] as String,
    );
    await cdp.send('Runtime.enable');
    await cdp.send('Page.enable');
    await cdp.send('Network.enable');

    final consoleLogs1 = <String>[];
    cdp.events.listen((msg) => _collectConsole(msg, 'tab1', consoleLogs1));

    // 1. Initial load & metadata.
    await _waitForText(cdp, 'Storage Engine:');
    final initialText = await _readSemanticsText(cdp);
    // ignore: avoid_print
    print('=== POC-02 INITIAL RENDER ===\n$initialText');

    // 2. Add 2 activities and verify reload persistence.
    await _clickSemanticsButton(cdp, 'Add Activity');
    await _waitForText(cdp, 'Persisted Activities (1)');
    await _clickSemanticsButton(cdp, 'Add Activity');
    await _waitForText(cdp, 'Persisted Activities (2)');

    await cdp.send('Page.reload', {'ignoreCache': false});
    await _waitForText(cdp, 'Persisted Activities (2)');
    // ignore: avoid_print
    print('POC02_RELOAD_PERSISTENCE=PASS (Persisted Activities (2) retained)');

    // 3. Multi-tab test: open Tab 2, add 1 activity, then inspect Tab 1 Reload Rows AND Tab 1 full page reload.
    final browserWs = await _getBrowserWsUrl(cdpPort);
    final browserCdp = await _CdpClient.connect(browserWs);
    final createRes = await browserCdp.send('Target.createTarget', {
      'url': baseUrl,
    });
    final tab2Id = createRes['targetId'] as String;
    final targets2 = await _waitForCdpTargets(cdpPort);
    final tab2Target = targets2.firstWhere((t) => t['id'] == tab2Id);
    final cdp2 = await _CdpClient.connect(
      tab2Target['webSocketDebuggerUrl'] as String,
    );
    await cdp2.send('Runtime.enable');
    final consoleLogs2 = <String>[];
    cdp2.events.listen((msg) => _collectConsole(msg, 'tab2', consoleLogs2));

    await _waitForText(cdp2, 'Persisted Activities (2)');
    // ignore: avoid_print
    print('POC02_MULTITAB_TAB2_INITIAL=PASS (Tab 2 loaded 2 rows)');

    await _clickSemanticsButton(cdp2, 'Add Activity');
    await _waitForText(cdp2, 'Persisted Activities (3)');
    // ignore: avoid_print
    print('POC02_MULTITAB_TAB2_WRITE=PASS (Tab 2 added row -> 3)');

    // Bring Tab 1 back to foreground and test Reload Rows (without page reload).
    await browserCdp.send('Target.activateTarget', {'targetId': tab1Id});
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await _clickSemanticsButton(cdp, 'Reload Rows');
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    final tab1AfterReloadRows = await _readSemanticsText(cdp);
    final saw3InMemory = tab1AfterReloadRows.contains(
      'Persisted Activities (3)',
    );
    // ignore: avoid_print
    print('POC02_MULTITAB_TAB1_LIVE_QUERY_SEES_3=$saw3InMemory');

    // Close Tab 2 and reload Tab 1 to check whether Tab 2 write persisted to OPFS.
    await browserCdp.send('Target.closeTarget', {'targetId': tab2Id});
    await cdp2.close();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await cdp.send('Page.reload', {'ignoreCache': false});
    await _waitForText(cdp, 'Persisted Activities (');
    final tab1AfterPageReload = await _readSemanticsText(cdp);
    final saw3AfterReload = tab1AfterPageReload.contains(
      'Persisted Activities (3)',
    );
    // ignore: avoid_print
    print('POC02_MULTITAB_TAB1_AFTER_RELOAD_SEES_3=$saw3AfterReload');
    await browserCdp.close();

    // 4. Non-durable fallback warning & JSON recovery export.
    await _clickSemanticsButton(cdp, 'Simulate Non-Durable Warning');
    await _waitForText(
      cdp,
      'WARNING: Durable Storage Unavailable (In-Memory Only)',
    );
    await _clickSemanticsButton(cdp, 'Export Recovery JSON');
    await _waitForText(cdp, 'JSON Recovery Export:');
    // ignore: avoid_print
    print('POC02_FALLBACK_WARNING_AND_EXPORT=PASS');

    // 5. Service Worker + CacheStorage + StorageManager + OPFS inspection.
    final swInfo = await _evalJson(cdp, '''
      (async () => {
        await navigator.serviceWorker.ready;
        const regs = await navigator.serviceWorker.getRegistrations();
        const cacheKeys = await caches.keys();
        const cacheEntries = {};
        for (const k of cacheKeys) {
          const c = await caches.open(k);
          const reqs = await c.keys();
          cacheEntries[k] = reqs.map(r => new URL(r.url).pathname);
        }
        const est = await navigator.storage.estimate();
        const idbDbs = indexedDB.databases ? await indexedDB.databases() : [];
        let opfsFiles = [];
        try {
          const root = await navigator.storage.getDirectory();
          for await (const [name, handle] of root.entries()) {
            opfsFiles.push(name + ':' + handle.kind);
          }
        } catch (e) { opfsFiles = ['err:' + e]; }
        return JSON.stringify({
          swCount: regs.length,
          swActive: regs.map(r => r.active && r.active.scriptURL),
          cacheEntries,
          quota: est.quota,
          usage: est.usage,
          idbDbs,
          opfsFiles,
          crossOriginIsolated: window.crossOriginIsolated
        });
      })()
    ''');
    // ignore: avoid_print
    print('=== POC-02/06 STORAGE & SW ===\n$swInfo');

    // 6. POC-06 Offline reload test.
    await cdp.send('Network.emulateNetworkConditions', {
      'offline': true,
      'latency': 0,
      'downloadThroughput': 0,
      'uploadThroughput': 0,
    });
    await cdp.send('Page.reload', {'ignoreCache': false});
    await _waitForText(cdp, 'Persisted Activities (', timeoutSeconds: 25);
    final offlineText = await _readSemanticsText(cdp);
    // ignore: avoid_print
    print(
      'POC06_OFFLINE_RELOAD=PASS (offline_has_activities=${offlineText.contains('Study Session #1')})',
    );

    // 7. Restore online & test mobile responsive viewport (390x844).
    await cdp.send('Network.emulateNetworkConditions', {
      'offline': false,
      'latency': 0,
      'downloadThroughput': -1,
      'uploadThroughput': -1,
    });
    await cdp.send('Emulation.setDeviceMetricsOverride', {
      'width': 390,
      'height': 844,
      'deviceScaleFactor': 1,
      'mobile': true,
    });
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final mobileSemantics = await _readSemanticsText(cdp);
    // ignore: avoid_print
    print(
      'MOBILE_VIEWPORT_BOTTOM_NAV_PRESENT=${mobileSemantics.contains('Storage') && mobileSemantics.contains('Diagnostics')}',
    );
    // ignore: avoid_print
    print('TAB1_CONSOLE_LOGS=${jsonEncode(consoleLogs1)}');
    // ignore: avoid_print
    print('TAB2_CONSOLE_LOGS=${jsonEncode(consoleLogs2)}');

    await cdp.close();
  } finally {
    chrome?.kill();
    await Future<void>.delayed(const Duration(milliseconds: 500));
    if (await userDataDir.exists()) {
      try {
        await userDataDir.delete(recursive: true);
      } catch (_) {}
    }
  }
}

void _collectConsole(Map<String, dynamic> msg, String tag, List<String> out) {
  if (msg['method'] == 'Runtime.consoleAPICalled') {
    final params = msg['params'] as Map<String, dynamic>;
    final type = params['type'];
    final args = (params['args'] as List<dynamic>)
        .map((a) => (a as Map<String, dynamic>)['value'] ?? a['description'])
        .join(' ');
    if (type == 'error' || type == 'warning') {
      out.add('[$tag:$type] $args');
    }
  } else if (msg['method'] == 'Runtime.exceptionThrown') {
    out.add('[$tag:exception] ${msg['params']}');
  }
}

Future<List<Map<String, dynamic>>> _waitForCdpTargets(int port) async {
  final client = HttpClient();
  for (var i = 0; i < 30; i++) {
    try {
      final req = await client.get('127.0.0.1', port, '/json');
      final res = await req.close();
      final body = await utf8.decodeStream(res);
      final list = (jsonDecode(body) as List<dynamic>)
          .cast<Map<String, dynamic>>();
      if (list.isNotEmpty) {
        client.close();
        return list;
      }
    } catch (_) {}
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
  client.close();
  throw TimeoutException('Timed out waiting for Chrome CDP on port $port');
}

Future<String> _getBrowserWsUrl(int port) async {
  final client = HttpClient();
  final req = await client.get('127.0.0.1', port, '/json/version');
  final res = await req.close();
  final body = await utf8.decodeStream(res);
  client.close();
  return (jsonDecode(body) as Map<String, dynamic>)['webSocketDebuggerUrl']
      as String;
}

Future<String> _readSemanticsText(_CdpClient cdp) async {
  return _evalJson(cdp, '''
    (() => {
      const nodes = Array.from(document.querySelectorAll('flt-semantics'));
      return nodes.map(n => (n.getAttribute('aria-label') || n.textContent || '').trim()).filter(Boolean).join('\\n');
    })()
  ''');
}

Future<void> _waitForText(
  _CdpClient cdp,
  String needle, {
  int timeoutSeconds = 20,
}) async {
  final deadline = DateTime.now().add(Duration(seconds: timeoutSeconds));
  while (DateTime.now().isBefore(deadline)) {
    final text = await _readSemanticsText(cdp);
    if (text.contains(needle)) return;
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }
  final last = await _readSemanticsText(cdp);
  throw TimeoutException('Timed out waiting for "$needle". Last text:\n$last');
}

Future<void> _clickSemanticsButton(_CdpClient cdp, String label) async {
  final res = await _evalJson(cdp, '''
    (() => {
      const nodes = Array.from(document.querySelectorAll('flt-semantics'));
      const target = nodes.find(n => n.getAttribute('role') === 'button' && ((n.getAttribute('aria-label') || n.textContent || '').trim() === ${jsonEncode(label)}));
      if (!target) return 'NOT_FOUND';
      target.click();
      return 'CLICKED';
    })()
  ''');
  if (res != 'CLICKED') {
    throw StateError('Failed to click button "$label": $res');
  }
}

Future<String> _evalJson(_CdpClient cdp, String expression) async {
  final res = await cdp.send('Runtime.evaluate', {
    'expression': expression,
    'awaitPromise': true,
    'returnByValue': true,
  });
  final result = res['result'] as Map<String, dynamic>;
  if (res['exceptionDetails'] != null) {
    throw StateError('JS evaluation error: ${res['exceptionDetails']}');
  }
  return result['value']?.toString() ?? '';
}

final class _CdpClient {
  _CdpClient(this._ws) {
    _sub = _ws.listen((raw) {
      final map = jsonDecode(raw as String) as Map<String, dynamic>;
      final id = map['id'];
      if (id is int && _pending.containsKey(id)) {
        final c = _pending.remove(id)!;
        if (map['error'] != null) {
          c.completeError(StateError('CDP error: ${map['error']}'));
        } else {
          c.complete((map['result'] as Map<String, dynamic>?) ?? const {});
        }
      } else {
        _events.add(map);
      }
    });
  }

  final WebSocket _ws;
  late final StreamSubscription<dynamic> _sub;
  final _pending = <int, Completer<Map<String, dynamic>>>{};
  final _events = StreamController<Map<String, dynamic>>.broadcast();
  int _nextId = 1;

  Stream<Map<String, dynamic>> get events => _events.stream;

  static Future<_CdpClient> connect(String wsUrl) async {
    final ws = await WebSocket.connect(wsUrl);
    return _CdpClient(ws);
  }

  Future<Map<String, dynamic>> send(
    String method, [
    Map<String, dynamic>? params,
  ]) {
    final id = _nextId++;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    _ws.add(jsonEncode({'id': id, 'method': method, 'params': ?params}));
    return completer.future;
  }

  Future<void> close() async {
    await _sub.cancel();
    await _events.close();
    await _ws.close();
  }
}
