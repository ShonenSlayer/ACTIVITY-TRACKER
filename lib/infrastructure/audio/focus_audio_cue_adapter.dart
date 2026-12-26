import 'dart:async' show TimeoutException;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart'
    show MissingPluginException, PlatformException, ServicesBinding;

/// Platform adapter playing a calm unobtrusive audio cue when Focus sessions complete.
abstract interface class FocusAudioCueAdapter {
  bool get supportsAudioPlayback;
  Future<bool> playCompletionChime({double volume = 0.55});
  Future<void> dispose();
}

/// Cross-platform audio chime player backed by `audioplayers` playing the
/// bundled copyright-free `assets/audio/focus_chime.wav` asset.
final class PluginFocusAudioCueAdapter implements FocusAudioCueAdapter {
  PluginFocusAudioCueAdapter({AudioPlayer? initialPlayer})
    : _player = initialPlayer;

  AudioPlayer? _player;
  bool _disposed = false;

  @override
  bool get supportsAudioPlayback => true;

  bool _hasServicesBinding() {
    try {
      ServicesBinding.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> playCompletionChime({double volume = 0.55}) async {
    if (_disposed) return false;
    final clampedVolume = volume.isFinite ? volume.clamp(0.0, 1.0) : 0.55;
    if (clampedVolume <= 0.0) return false;
    if (_player == null && !_hasServicesBinding()) return false;
    try {
      final p = _player ??= AudioPlayer();
      await p
          .setReleaseMode(ReleaseMode.stop)
          .timeout(const Duration(seconds: 2));
      await p.setVolume(clampedVolume).timeout(const Duration(seconds: 2));
      await p
          .play(AssetSource('audio/focus_chime.wav'))
          .timeout(const Duration(seconds: 3));
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } on UnimplementedError {
      return false;
    } on TimeoutException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    final p = _player;
    _player = null;
    if (p != null) {
      try {
        await p.dispose();
      } catch (_) {}
    }
  }
}

/// Quiet fallback used in headless test bindings or unsupported environments.
final class NoOpFocusAudioCueAdapter implements FocusAudioCueAdapter {
  const NoOpFocusAudioCueAdapter({this.simulatedSuccess = false});

  final bool simulatedSuccess;

  @override
  bool get supportsAudioPlayback => false;

  @override
  Future<bool> playCompletionChime({double volume = 0.55}) async =>
      simulatedSuccess && volume > 0.0;

  @override
  Future<void> dispose() async {}
}
