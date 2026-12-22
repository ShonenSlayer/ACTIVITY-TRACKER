@TestOn('vm')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('architecture rule: lib/core and lib/domain never import Flutter, Drift, dart:io, or dart:ffi', () {
    final dirs = [Directory('lib/core'), Directory('lib/domain')];
    for (final dir in dirs) {
      expect(dir.existsSync(), isTrue);
      for (final entity in dir.listSync(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          final content = entity.readAsStringSync();
          expect(
            content.contains('package:flutter/'),
            isFalse,
            reason: entity.path,
          );
          expect(
            content.contains('package:drift/'),
            isFalse,
            reason: entity.path,
          );
          expect(
            content.contains("import 'dart:io'"),
            isFalse,
            reason: entity.path,
          );
          expect(
            content.contains("import 'dart:ffi'"),
            isFalse,
            reason: entity.path,
          );
        }
      }
    }
  });
}
