import 'package:activity_learning_tracker/core/validation/safe_url_policy.dart';
import 'package:flutter/services.dart'
    show MissingPluginException, PlatformException;
import 'package:url_launcher/url_launcher.dart';

/// Platform boundary contract for launching validated external URLs.
abstract interface class SafeExternalLauncherAdapter {
  bool get supportsExternalLaunch;
  Future<bool> canLaunch(Uri uri);
  Future<bool> launchExternal(Uri uri);
}

/// Real OS/browser URL launcher backed by `url_launcher` with defense-in-depth
/// scheme validation at the adapter boundary.
final class PluginExternalLauncherAdapter
    implements SafeExternalLauncherAdapter {
  const PluginExternalLauncherAdapter();

  @override
  bool get supportsExternalLaunch => true;

  @override
  Future<bool> canLaunch(Uri uri) async {
    final check = SafeUrlPolicy.validateExternalUri(uri.toString());
    if (!check.isAllowed || check.normalizedUri == null) return false;
    try {
      return await canLaunchUrl(check.normalizedUri!);
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> launchExternal(Uri uri) async {
    final check = SafeUrlPolicy.validateExternalUri(uri.toString());
    if (!check.isAllowed || check.normalizedUri == null) return false;
    try {
      return await launchUrl(
        check.normalizedUri!,
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}

/// Safe fallback / test stub reporting unavailable OS launcher cleanly.
final class UnsupportedExternalLauncherAdapter
    implements SafeExternalLauncherAdapter {
  const UnsupportedExternalLauncherAdapter();

  @override
  bool get supportsExternalLaunch => false;

  @override
  Future<bool> canLaunch(Uri uri) async => false;

  @override
  Future<bool> launchExternal(Uri uri) async => false;
}
