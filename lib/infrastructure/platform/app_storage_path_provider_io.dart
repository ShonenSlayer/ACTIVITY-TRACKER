import 'dart:io';

import 'package:activity_learning_tracker/core/errors/domain_errors.dart';
import 'package:path/path.dart' as p;

String? _sandboxOverridePath;

void registerSandboxOverridePathImpl(String? path) {
  final clean = path?.trim();
  _sandboxOverridePath = (clean == null || clean.isEmpty)
      ? null
      : p.normalize(clean);
}

String? currentSandboxOverridePathImpl() => _sandboxOverridePath;

String resolvePersistentDataDirectoryImpl() {
  final registered = _sandboxOverridePath;
  if (registered != null && registered.isNotEmpty) {
    return registered;
  }
  if (Platform.isAndroid || Platform.isIOS) {
    final home = Platform.environment['HOME']?.trim();
    if (home != null && home.isNotEmpty) {
      return p.join(home, 'activity_learning_tracker');
    }
    throw const PersistenceFailureException(
      'Mobile platform sandbox directory was not registered at startup; refusing temp fallback.',
    );
  }
  if (Platform.isWindows) {
    final localAppData = Platform.environment['LOCALAPPDATA']?.trim();
    final appData = Platform.environment['APPDATA']?.trim();
    final userProfile = Platform.environment['USERPROFILE']?.trim();
    final base = (localAppData != null && localAppData.isNotEmpty)
        ? localAppData
        : ((appData != null && appData.isNotEmpty)
              ? appData
              : ((userProfile != null && userProfile.isNotEmpty)
                    ? userProfile
                    : null));
    if (base == null) {
      throw const PersistenceFailureException(
        'Unable to resolve a durable Windows local data directory from environment variables; refusing temp fallback.',
      );
    }
    return p.join(base, 'ActivityLearningTracker');
  }
  final home = Platform.environment['HOME']?.trim();
  if (Platform.isMacOS && home != null && home.isNotEmpty) {
    return p.join(
      home,
      'Library',
      'Application Support',
      'ActivityLearningTracker',
    );
  }
  final xdg = Platform.environment['XDG_DATA_HOME']?.trim();
  if (xdg != null && xdg.isNotEmpty) {
    return p.join(xdg, 'activity_learning_tracker');
  }
  if (home != null && home.isNotEmpty) {
    return p.join(home, '.local', 'share', 'activity_learning_tracker');
  }
  throw const PersistenceFailureException(
    'Unable to resolve a durable local application data directory from environment variables; refusing temp fallback.',
  );
}
