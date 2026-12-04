import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads real fonts before snapshot tests run, so text in the generated images
/// renders as glyphs instead of the solid-block test font.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fontsDir = _materialFontsDir();
  if (fontsDir != null) {
    await _loadFont('Roboto', [
      '${fontsDir.path}/Roboto-Regular.ttf',
      '${fontsDir.path}/Roboto-Medium.ttf',
      '${fontsDir.path}/Roboto-Bold.ttf',
    ]);
    await _loadFont('MaterialIcons', ['${fontsDir.path}/MaterialIcons-Regular.otf']);
  }
  await testMain();
}

/// `<flutter>/bin/cache/artifacts/material_fonts`, located via FLUTTER_ROOT or
/// by walking up from the flutter_tester executable.
Directory? _materialFontsDir() {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root != null) {
    final dir = Directory('$root/bin/cache/artifacts/material_fonts');
    if (dir.existsSync()) return dir;
  }
  var dir = File(Platform.resolvedExecutable).parent;
  while (dir.path != dir.parent.path) {
    final candidate = Directory('${dir.path}/material_fonts');
    if (candidate.existsSync()) return candidate;
    dir = dir.parent;
  }
  return null;
}

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    final file = File(path);
    if (file.existsSync()) {
      loader.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    }
  }
  await loader.load();
}
