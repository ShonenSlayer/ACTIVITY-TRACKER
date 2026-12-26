import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

/// Honest runtime & build capability snapshot for platform OS bridges (B04 / ADR-0013).
enum CapabilitySupportState {
  nativeActive,
  pluginCompiledViaCi,
  webSupported,
  inAppFallbackOnly,
  unavailable,
}

final class PlatformFeatureCapability {
  const PlatformFeatureCapability({
    required this.featureName,
    required this.state,
    required this.detail,
  });

  final String featureName;
  final CapabilitySupportState state;
  final String detail;
}

final class PlatformCapabilityReport {
  const PlatformCapabilityReport({
    required this.platformLabel,
    required this.notifications,
    required this.secureKeystore,
    required this.filePicker,
    required this.audioChime,
    required this.externalLauncher,
  });

  final String platformLabel;
  final PlatformFeatureCapability notifications;
  final PlatformFeatureCapability secureKeystore;
  final PlatformFeatureCapability filePicker;
  final PlatformFeatureCapability audioChime;
  final PlatformFeatureCapability externalLauncher;

  List<PlatformFeatureCapability> get all => [
    notifications,
    secureKeystore,
    filePicker,
    audioChime,
    externalLauncher,
  ];

  factory PlatformCapabilityReport.current({
    bool notificationGranted = false,
    bool osKeyProtectorAvailable = false,
  }) {
    if (kIsWeb) {
      return PlatformCapabilityReport(
        platformLabel: 'Web / PWA',
        notifications: PlatformFeatureCapability(
          featureName: 'Notifications',
          state: notificationGranted
              ? CapabilitySupportState.webSupported
              : CapabilitySupportState.inAppFallbackOnly,
          detail: notificationGranted
              ? 'Browser Web Notifications granted (best-effort foreground/active tab; background push unguaranteed).'
              : 'In-app reminders active in IndexedDB/OPFS; optional browser Notifications API available on request.',
        ),
        secureKeystore: const PlatformFeatureCapability(
          featureName: 'Secure Keystore',
          state: CapabilitySupportState.unavailable,
          detail: 'Browser origin sandbox (OPFS / IndexedDB) has no hardware OS keystore; user-supplied backup passphrase protects exported .altbak.enc files.',
        ),
        filePicker: const PlatformFeatureCapability(
          featureName: 'File Picker',
          state: CapabilitySupportState.webSupported,
          detail: 'HTML <input type="file"> via file_picker_web (metadata persisted; raw attachment binary persistence remains native-disk only).',
        ),
        audioChime: const PlatformFeatureCapability(
          featureName: 'Focus Audio Chime',
          state: CapabilitySupportState.webSupported,
          detail: 'Offline WAV chime cached by Service Worker (plays when enabled & permitted by browser autoplay policy).',
        ),
        externalLauncher: const PlatformFeatureCapability(
          featureName: 'External URL Launcher',
          state: CapabilitySupportState.webSupported,
          detail: 'Opens scheme-validated HTTPS/HTTP URLs via explicit confirmation dialog into a new browser tab.',
        ),
      );
    }

    final plat = switch (defaultTargetPlatform) {
      TargetPlatform.windows => 'Windows Desktop',
      TargetPlatform.linux => 'Linux Desktop',
      TargetPlatform.macOS => 'macOS Desktop',
      TargetPlatform.android => 'Android',
      TargetPlatform.iOS => 'iOS / iPadOS',
      TargetPlatform.fuchsia => 'Fuchsia',
    };

    return PlatformCapabilityReport(
      platformLabel: plat,
      notifications: PlatformFeatureCapability(
        featureName: 'Notifications',
        state: !notificationGranted
            ? CapabilitySupportState.inAppFallbackOnly
            : (defaultTargetPlatform == TargetPlatform.windows
                  ? CapabilitySupportState.pluginCompiledViaCi
                  : CapabilitySupportState.nativeActive),
        detail: !notificationGranted
            ? 'In-app fallback active until OS notification permission is granted.'
            : (defaultTargetPlatform == TargetPlatform.windows
                  ? 'flutter_local_notifications (v23.2.0) wired; Windows plugin linkage builds on CI (ADR-0013, Dev Mode OFF locally), with deterministic in-app fallback active.'
                  : 'OS local notifications adapter granted and wired with deterministic in-app fallback.'),
      ),
      secureKeystore: PlatformFeatureCapability(
        featureName: 'Secure Keystore',
        state: osKeyProtectorAvailable
            ? CapabilitySupportState.nativeActive
            : CapabilitySupportState.pluginCompiledViaCi,
        detail: defaultTargetPlatform == TargetPlatform.windows
            ? 'Win32 DPAPI FFI active locally without Developer Mode, plus flutter_secure_storage adapter wired for cross-OS vaults.'
            : 'OS keychain/keystore via flutter_secure_storage + fail-closed passphrase envelope.',
      ),
      filePicker: const PlatformFeatureCapability(
        featureName: 'File Picker',
        state: CapabilitySupportState.pluginCompiledViaCi,
        detail: 'Native OS file explorer (file_picker v13.6.3) reading <= 25 MiB validated bytes into sandboxed storage with SHA-256 verification.',
      ),
      audioChime: const PlatformFeatureCapability(
        featureName: 'Focus Audio Chime',
        state: CapabilitySupportState.pluginCompiledViaCi,
        detail: 'Bundled soft harmonic WAV chime via audioplayers (respects explicit user sound preference).',
      ),
      externalLauncher: const PlatformFeatureCapability(
        featureName: 'External URL Launcher',
        state: CapabilitySupportState.pluginCompiledViaCi,
        detail: 'Confirmed HTTPS/HTTP launcher (url_launcher v6.3.3) blocking unsafe javascript:/file:/data: schemes.',
      ),
    );
  }
}
