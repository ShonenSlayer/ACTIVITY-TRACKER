String? _overridePath;

void registerSandboxOverridePathImpl(String? path) {
  final clean = path?.trim();
  _overridePath = (clean == null || clean.isEmpty) ? null : clean;
}

String? currentSandboxOverridePathImpl() => _overridePath;

String resolvePersistentDataDirectoryImpl() =>
    _overridePath ?? 'web_opfs_indexeddb_storage';
