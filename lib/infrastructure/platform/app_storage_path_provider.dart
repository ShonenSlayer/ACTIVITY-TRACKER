import 'app_storage_path_provider_stub.dart'
    if (dart.library.io) 'app_storage_path_provider_io.dart'
    as impl;

/// Platform-aware persistent application data directory resolver supporting
/// OS-sandboxed overrides (e.g., Android `Context.getFilesDir()`, iOS/macOS
/// Application Support containers) and desktop OS-standard locations.
abstract final class AppStoragePathProvider {
  static void registerSandboxOverridePath(String? path) =>
      impl.registerSandboxOverridePathImpl(path);

  static String? currentSandboxOverridePath() =>
      impl.currentSandboxOverridePathImpl();

  static String resolvePersistentDataDirectory() =>
      impl.resolvePersistentDataDirectoryImpl();
}
