import 'dart:convert';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:poc_harness/poc01_db.dart';
import 'package:poc_harness/poc02_connection.dart';
import 'package:poc_harness/poc02_connection_stub.dart'
    if (dart.library.js_interop) 'package:poc_harness/poc02_connection_web.dart'
    if (dart.library.io) 'package:poc_harness/poc02_connection_native.dart';
import 'package:uuid/uuid.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SemanticsBinding.instance.ensureSemantics();
  runApp(const PocHarnessApp());
}

class PocHarnessApp extends StatelessWidget {
  const PocHarnessApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Phase 01 PoC Harness',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1F6E6C)),
      ),
      home: const PocHomeScreen(),
    );
  }
}

class PocHomeScreen extends StatefulWidget {
  const PocHomeScreen({super.key});

  @override
  State<PocHomeScreen> createState() => _PocHomeScreenState();
}

class _PocHomeScreenState extends State<PocHomeScreen> {
  static const _uuid = Uuid();

  Poc01Database? _db;
  StorageOpenReport? _report;
  String? _error;
  bool _loading = true;
  bool _simulateNonDurable = false;
  int _navIndex = 0;
  List<Activity> _activities = const [];
  String? _exportedJson;

  @override
  void initState() {
    super.initState();
    _initDb();
  }

  Future<void> _initDb() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final report = await openPlatformPocDatabase('poc02_tracker_db');
      final db = Poc01Database(report.executor);
      final rows = await db.select(db.activities).get();
      if (!mounted) return;
      setState(() {
        _report = report;
        _db = db;
        _activities = rows;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _addSampleActivity() async {
    final db = _db;
    if (db == null) return;
    final id = _uuid.v4();
    await db
        .into(db.activities)
        .insert(
          ActivitiesCompanion.insert(
            id: id,
            title: 'Study Session #${_activities.length + 1}',
            createdAtUtcMs: DateTime.now().toUtc().millisecondsSinceEpoch,
          ),
        );
    await _refreshRows();
  }

  Future<void> _refreshRows() async {
    final db = _db;
    if (db == null) return;
    final rows = await db.select(db.activities).get();
    if (!mounted) return;
    setState(() {
      _activities = rows;
    });
  }

  Future<void> _exportJsonRecovery() async {
    final db = _db;
    if (db == null) return;
    final rows = await db.select(db.activities).get();
    final payload = {
      'exportedAtUtc': DateTime.now().toUtc().toIso8601String(),
      'storageImpl': _report?.implementationName,
      'activities': rows
          .map(
            (r) => {
              'id': r.id,
              'title': r.title,
              'createdAtUtcMs': r.createdAtUtcMs,
            },
          )
          .toList(),
    };
    setState(() {
      _exportedJson = const JsonEncoder.withIndent('  ').convert(payload);
    });
  }

  @override
  void dispose() {
    _db?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final useRail = width >= 600;
    final showNonDurableWarning =
        _simulateNonDurable || (_report != null && !_report!.isDurable);

    final body = _loading
        ? const Center(child: CircularProgressIndicator())
        : _error != null
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Database open error: $_error'),
            ),
          )
        : ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (showNonDurableWarning)
                Semantics(
                  liveRegion: true,
                  child: Card(
                    color: const Color(0xFFFFF3CD),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'WARNING: Durable Storage Unavailable (In-Memory Only)',
                            style: TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Data will be lost when this tab closes. Export a JSON recovery backup now.',
                          ),
                          const SizedBox(height: 8),
                          FilledButton(
                            onPressed: _exportJsonRecovery,
                            child: const Text('Export Recovery JSON'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Storage Engine: ${_report?.implementationName ?? 'unknown'}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text('Durable: ${_report?.isDurable}'),
                      Text(
                        'Missing Features: ${_report?.missingFeatures.isEmpty ?? true ? 'none' : _report!.missingFeatures.join(', ')}',
                      ),
                      Text(
                        'Persisted Permission: ${_report?.persistedGranted ?? 'n/a'}',
                      ),
                      Text(
                        'Quota: ${_report?.quotaBytes ?? 'n/a'} bytes | Usage: ${_report?.usageBytes ?? 'n/a'} bytes',
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton(
                            onPressed: _addSampleActivity,
                            child: const Text('Add Activity'),
                          ),
                          OutlinedButton(
                            onPressed: _refreshRows,
                            child: const Text('Reload Rows'),
                          ),
                          OutlinedButton(
                            onPressed: _exportJsonRecovery,
                            child: const Text('Export JSON'),
                          ),
                          OutlinedButton(
                            onPressed: () => setState(
                              () => _simulateNonDurable = !_simulateNonDurable,
                            ),
                            child: Text(
                              _simulateNonDurable
                                  ? 'Clear Fallback Simulation'
                                  : 'Simulate Non-Durable Warning',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (_exportedJson != null) ...[
                const Text('JSON Recovery Export:'),
                SelectableText(_exportedJson!),
                const Divider(),
              ],
              Text(
                'Persisted Activities (${_activities.length})',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              for (final act in _activities)
                ListTile(
                  title: Text(act.title),
                  subtitle: Text('id=${act.id}'),
                ),
            ],
          );

    return Scaffold(
      appBar: AppBar(title: const Text('Phase 01 PoC — Storage & Offline')),
      body: useRail
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _navIndex,
                  onDestinationSelected: (i) => setState(() => _navIndex = i),
                  labelType: NavigationRailLabelType.all,
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.storage),
                      label: Text('Storage'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.security),
                      label: Text('Diagnostics'),
                    ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
      bottomNavigationBar: useRail
          ? null
          : NavigationBar(
              selectedIndex: _navIndex,
              onDestinationSelected: (i) => setState(() => _navIndex = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.storage),
                  label: 'Storage',
                ),
                NavigationDestination(
                  icon: Icon(Icons.security),
                  label: 'Diagnostics',
                ),
              ],
            ),
    );
  }
}
