import 'dart:io';

/// Enforces Clean Architecture layer boundaries for files under `lib/`.
///
/// Rules enforced (see `docs/adr/ADR-001-clean-architecture.md`):
/// 1. `domain/` (`features/*/domain/**`, `core/domain/**`, and any `core/**`
///    transitively imported by `domain/`) must remain Pure Dart:
///    - No `dart:io`, `dart:ui`, `dart:html`, `dart:js`, `dart:js_interop`,
///      `dart:ffi`, or `dart:mirrors`.
///    - No `flutter*`, `riverpod*`, `hooks_riverpod*`, `go_router`, `sqflite*`,
///      `sqlite3*`, `drift`, `path_provider`, `image_picker`, `file_picker`,
///      `permission_handler`, `share_plus`, or `printing` packages.
///    - No imports from `data/`, `presentation/`, `core/di/`, `core/router/`,
///      `main.dart`, or `app.dart`.
/// 2. `presentation/` (`features/*/presentation/**`, `core/presentation/**`,
///    and `core/router/**`) must depend only on `domain/` UseCases/entities and
///    UI/core presentation helpers:
///    - No imports from `data/` (`features/*/data/**`, `core/data/**`,
///      `core/database/**`).
///    - No imports from `domain/repositories/**`.
///    - No `sqflite*`, `sqlite3*`, or `drift` packages.
///    - No imports from `main.dart` or `app.dart`.
/// 3. `data/` (`features/*/data/**`, `core/data/**`, `core/database/**`) must not
///    import `presentation/`, `core/router/`, `main.dart`, `app.dart`,
///    `flutter/material.dart`, `flutter/widgets.dart`, `flutter/cupertino.dart`,
///    `flutter_riverpod`, `riverpod`, `hooks_riverpod`, or `go_router`.
/// 4. `core/` (except `core/di/` and `core/router/`) must not import
///    `features/**`.
void main(List<String> args) {
  final rootPath = args.isNotEmpty ? args.first : Directory.current.path;
  final result = checkArchitecture(Directory(rootPath));

  if (result.violations.isEmpty) {
    stdout.writeln(
      'Architecture check passed (${result.checkedFiles} Dart files scanned).',
    );
    return;
  }

  stderr.writeln(
    'Architecture check failed with ${result.violations.length} violation(s):',
  );
  for (final violation in result.violations) {
    stderr.writeln('  - ${violation.format()}');
  }
  exitCode = 1;
}

class ArchitectureResult {
  const ArchitectureResult({
    required this.checkedFiles,
    required this.violations,
  });

  final int checkedFiles;
  final List<ArchitectureViolation> violations;
}

class ArchitectureViolation {
  const ArchitectureViolation({
    required this.filePath,
    required this.targetUri,
    required this.reason,
  });

  final String filePath;
  final String targetUri;
  final String reason;

  String format() => '$filePath -> "$targetUri": $reason';
}

enum _Layer {
  featureDomain,
  featureData,
  featurePresentation,
  featureOther,
  coreDomain,
  coreData,
  corePresentation,
  coreRouter,
  coreDi,
  coreShared,
  appRoot,
}

const _pureDartForbiddenDartLibs = <String>{
  'dart:io',
  'dart:ui',
  'dart:html',
  'dart:js',
  'dart:js_interop',
  'dart:ffi',
  'dart:mirrors',
};

const _pureDartForbiddenPackages = <String>{
  'flutter',
  'riverpod',
  'hooks_riverpod',
  'go_router',
  'sqflite',
  'sqflite_common',
  'sqflite_common_ffi',
  'sqlite3',
  'drift',
  'path_provider',
  'image_picker',
  'file_picker',
  'permission_handler',
  'share_plus',
  'printing',
};

const _sqlitePackages = <String>{
  'sqflite',
  'sqflite_common',
  'sqflite_common_ffi',
  'sqlite3',
  'drift',
};

ArchitectureResult checkArchitecture(Directory rootDir) {
  final libDir = Directory(_joinPath(rootDir.path, 'lib'));
  if (!libDir.existsSync()) {
    return const ArchitectureResult(checkedFiles: 0, violations: []);
  }

  final packageName = _readPackageName(rootDir);
  final libRootNormalized = _normalizeSlashes(libDir.absolute.path);
  final dartFiles =
      libDir
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  final filesByRelPath = <String, File>{};
  final directivesByRelPath = <String, List<String>>{};

  for (final file in dartFiles) {
    final relPath = _toLibRelativePath(
      _normalizeSlashes(file.absolute.path),
      libRootNormalized,
    );
    filesByRelPath[relPath] = file;
    directivesByRelPath[relPath] = _extractDirectiveUris(
      file.readAsStringSync(),
    );
  }

  final violations = <ArchitectureViolation>[];

  for (final relPath in filesByRelPath.keys) {
    final layer = _classifyLayer(relPath);
    final directives = directivesByRelPath[relPath] ?? const <String>[];

    for (final uri in directives) {
      _checkDirectRule(
        sourceRelPath: relPath,
        sourceLayer: layer,
        rawUri: uri,
        packageName: packageName,
        violations: violations,
      );
    }
  }

  // Ensure any `core/` module transitively imported by a `domain/` file
  // also obeys Pure-Dart constraints.
  _checkTransitiveDomainCorePurity(
    directivesByRelPath: directivesByRelPath,
    packageName: packageName,
    violations: violations,
  );

  return ArchitectureResult(
    checkedFiles: dartFiles.length,
    violations: violations,
  );
}

void _checkDirectRule({
  required String sourceRelPath,
  required _Layer sourceLayer,
  required String rawUri,
  required String packageName,
  required List<ArchitectureViolation> violations,
}) {
  if (rawUri.startsWith('dart:')) {
    if (_isDomainLayer(sourceLayer) &&
        _pureDartForbiddenDartLibs.contains(rawUri)) {
      violations.add(
        ArchitectureViolation(
          filePath: sourceRelPath,
          targetUri: rawUri,
          reason: 'domain/ must be Pure Dart and cannot import $rawUri.',
        ),
      );
    }
    return;
  }

  final externalPkg = _externalPackageName(rawUri, packageName);
  if (externalPkg != null) {
    _checkExternalPackage(
      sourceRelPath: sourceRelPath,
      sourceLayer: sourceLayer,
      rawUri: rawUri,
      externalPkg: externalPkg,
      violations: violations,
    );
    return;
  }

  final targetRelPath = _resolveInternalTarget(
    sourceRelPath: sourceRelPath,
    rawUri: rawUri,
    packageName: packageName,
  );
  if (targetRelPath == null) {
    violations.add(
      ArchitectureViolation(
        filePath: sourceRelPath,
        targetUri: rawUri,
        reason: 'Import escapes lib/ directory.',
      ),
    );
    return;
  }

  final targetLayer = _classifyLayer(targetRelPath);

  if (_isDomainLayer(sourceLayer)) {
    if (_isDataLayer(targetLayer) ||
        _isPresentationLayer(targetLayer) ||
        targetLayer == _Layer.coreDi ||
        targetLayer == _Layer.coreRouter ||
        targetLayer == _Layer.appRoot) {
      violations.add(
        ArchitectureViolation(
          filePath: sourceRelPath,
          targetUri: rawUri,
          reason:
              'domain/ may only depend on domain/ and pure core/ modules, not $targetRelPath.',
        ),
      );
    }
    return;
  }

  if (_isPresentationLayer(sourceLayer)) {
    if (_isDataLayer(targetLayer)) {
      violations.add(
        ArchitectureViolation(
          filePath: sourceRelPath,
          targetUri: rawUri,
          reason: 'presentation/ must never import data/ ($targetRelPath).',
        ),
      );
    } else if (_isDomainRepositoryPath(targetRelPath)) {
      violations.add(
        ArchitectureViolation(
          filePath: sourceRelPath,
          targetUri: rawUri,
          reason:
              'presentation/ must depend on domain/ UseCases rather than '
              'domain/repositories/ (wire repositories in lib/core/di/ or lib/app/).',
        ),
      );
    } else if (targetLayer == _Layer.appRoot) {
      violations.add(
        ArchitectureViolation(
          filePath: sourceRelPath,
          targetUri: rawUri,
          reason:
              'presentation/ must not import root entry file $targetRelPath.',
        ),
      );
    }
    return;
  }

  if (_isDataLayer(sourceLayer)) {
    if (_isPresentationLayer(targetLayer) || targetLayer == _Layer.appRoot) {
      violations.add(
        ArchitectureViolation(
          filePath: sourceRelPath,
          targetUri: rawUri,
          reason: 'data/ must never import presentation/ ($targetRelPath).',
        ),
      );
    }
    if (sourceLayer == _Layer.coreData && _isFeaturePath(targetRelPath)) {
      violations.add(
        ArchitectureViolation(
          filePath: sourceRelPath,
          targetUri: rawUri,
          reason:
              'core/data/ must not import feature modules ($targetRelPath).',
        ),
      );
    }
    return;
  }

  if (sourceLayer == _Layer.coreShared && _isFeaturePath(targetRelPath)) {
    violations.add(
      ArchitectureViolation(
        filePath: sourceRelPath,
        targetUri: rawUri,
        reason: 'core/ must not import feature modules ($targetRelPath).',
      ),
    );
  }
}

void _checkExternalPackage({
  required String sourceRelPath,
  required _Layer sourceLayer,
  required String rawUri,
  required String externalPkg,
  required List<ArchitectureViolation> violations,
}) {
  if (_isDomainLayer(sourceLayer)) {
    if (externalPkg == 'flutter' ||
        externalPkg.startsWith('flutter_') ||
        _pureDartForbiddenPackages.contains(externalPkg)) {
      violations.add(
        ArchitectureViolation(
          filePath: sourceRelPath,
          targetUri: rawUri,
          reason:
              'domain/ must be Pure Dart and cannot import package:$externalPkg.',
        ),
      );
    }
    return;
  }

  if (_isPresentationLayer(sourceLayer)) {
    if (_sqlitePackages.contains(externalPkg)) {
      violations.add(
        ArchitectureViolation(
          filePath: sourceRelPath,
          targetUri: rawUri,
          reason:
              'presentation/ must not depend on database package:$externalPkg.',
        ),
      );
    }
    return;
  }

  if (_isDataLayer(sourceLayer)) {
    if (rawUri == 'package:flutter/material.dart' ||
        rawUri == 'package:flutter/widgets.dart' ||
        rawUri == 'package:flutter/cupertino.dart' ||
        externalPkg == 'flutter_riverpod' ||
        externalPkg == 'riverpod' ||
        externalPkg == 'hooks_riverpod' ||
        externalPkg == 'go_router') {
      violations.add(
        ArchitectureViolation(
          filePath: sourceRelPath,
          targetUri: rawUri,
          reason: 'data/ must not depend on UI/routing/state package $rawUri.',
        ),
      );
    }
  }
}

void _checkTransitiveDomainCorePurity({
  required Map<String, List<String>> directivesByRelPath,
  required String packageName,
  required List<ArchitectureViolation> violations,
}) {
  final queue = <String>[];
  final visitedCore = <String>{};

  for (final relPath in directivesByRelPath.keys) {
    final layer = _classifyLayer(relPath);
    if (!_isDomainLayer(layer)) continue;

    for (final uri in directivesByRelPath[relPath]!) {
      final target = _resolveInternalTarget(
        sourceRelPath: relPath,
        rawUri: uri,
        packageName: packageName,
      );
      if (target != null &&
          target.startsWith('core/') &&
          _classifyLayer(target) == _Layer.coreShared &&
          visitedCore.add(target)) {
        queue.add(target);
      }
    }
  }

  while (queue.isNotEmpty) {
    final current = queue.removeLast();
    final uris = directivesByRelPath[current] ?? const <String>[];

    for (final uri in uris) {
      if (uri.startsWith('dart:')) {
        if (_pureDartForbiddenDartLibs.contains(uri)) {
          violations.add(
            ArchitectureViolation(
              filePath: current,
              targetUri: uri,
              reason:
                  'core/ file imported by domain/ must remain Pure Dart (no $uri).',
            ),
          );
        }
        continue;
      }

      final externalPkg = _externalPackageName(uri, packageName);
      if (externalPkg != null) {
        if (externalPkg == 'flutter' ||
            externalPkg.startsWith('flutter_') ||
            _pureDartForbiddenPackages.contains(externalPkg)) {
          violations.add(
            ArchitectureViolation(
              filePath: current,
              targetUri: uri,
              reason:
                  'core/ file imported by domain/ must remain Pure Dart (no package:$externalPkg).',
            ),
          );
        }
        continue;
      }

      final target = _resolveInternalTarget(
        sourceRelPath: current,
        rawUri: uri,
        packageName: packageName,
      );
      if (target == null) continue;

      final targetLayer = _classifyLayer(target);
      if (_isDataLayer(targetLayer) ||
          _isPresentationLayer(targetLayer) ||
          _isFeaturePath(target)) {
        violations.add(
          ArchitectureViolation(
            filePath: current,
            targetUri: uri,
            reason: 'core/ file imported by domain/ cannot depend on $target.',
          ),
        );
      } else if (target.startsWith('core/') && visitedCore.add(target)) {
        queue.add(target);
      }
    }
  }
}

_Layer _classifyLayer(String relPath) {
  final parts = relPath.split('/');
  if (parts.length >= 3 && parts[0] == 'features') {
    switch (parts[2]) {
      case 'domain':
        return _Layer.featureDomain;
      case 'data':
        return _Layer.featureData;
      case 'presentation':
        return _Layer.featurePresentation;
      default:
        return _Layer.featureOther;
    }
  }

  if (parts.length >= 2 && parts[0] == 'core') {
    switch (parts[1]) {
      case 'domain':
        return _Layer.coreDomain;
      case 'data':
      case 'database':
        return _Layer.coreData;
      case 'presentation':
        return _Layer.corePresentation;
      case 'router':
        return _Layer.coreRouter;
      case 'di':
        return _Layer.coreDi;
      default:
        return _Layer.coreShared;
    }
  }

  return _Layer.appRoot;
}

bool _isDomainLayer(_Layer layer) =>
    layer == _Layer.featureDomain || layer == _Layer.coreDomain;

bool _isDataLayer(_Layer layer) =>
    layer == _Layer.featureData || layer == _Layer.coreData;

bool _isPresentationLayer(_Layer layer) =>
    layer == _Layer.featurePresentation ||
    layer == _Layer.corePresentation ||
    layer == _Layer.coreRouter;

bool _isFeaturePath(String relPath) => relPath.startsWith('features/');

bool _isDomainRepositoryPath(String relPath) {
  final parts = relPath.split('/');
  return parts.length >= 4 &&
      parts[0] == 'features' &&
      parts[2] == 'domain' &&
      (parts[3] == 'repositories' || parts[3] == 'repository');
}

String? _externalPackageName(String uri, String ownPackageName) {
  if (!uri.startsWith('package:')) return null;
  final slashIndex = uri.indexOf('/');
  if (slashIndex == -1) return null;
  final pkg = uri.substring('package:'.length, slashIndex);
  return pkg == ownPackageName ? null : pkg;
}

String? _resolveInternalTarget({
  required String sourceRelPath,
  required String rawUri,
  required String packageName,
}) {
  final packagePrefix = 'package:$packageName/';
  if (rawUri.startsWith(packagePrefix)) {
    return _cleanPosixPath(rawUri.substring(packagePrefix.length));
  }
  if (rawUri.contains(':')) {
    return null;
  }

  final lastSlash = sourceRelPath.lastIndexOf('/');
  final baseDir = lastSlash == -1 ? '' : sourceRelPath.substring(0, lastSlash);
  final combined = baseDir.isEmpty ? rawUri : '$baseDir/$rawUri';
  return _cleanPosixPath(combined);
}

String? _cleanPosixPath(String path) {
  final stack = <String>[];
  for (final segment in path.split('/')) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') {
      if (stack.isEmpty) return null;
      stack.removeLast();
    } else {
      stack.add(segment);
    }
  }
  return stack.join('/');
}

String _readPackageName(Directory rootDir) {
  final pubspec = File(_joinPath(rootDir.path, 'pubspec.yaml'));
  if (!pubspec.existsSync()) return 'stock_sales_management_system';
  for (final line in pubspec.readAsLinesSync()) {
    final match = RegExp(r'^name:\s*([a-zA-Z0-9_]+)\s*$').firstMatch(line);
    if (match != null) return match.group(1)!;
  }
  return 'stock_sales_management_system';
}

String _toLibRelativePath(String absFile, String libRootNormalized) {
  final prefix = libRootNormalized.endsWith('/')
      ? libRootNormalized
      : '$libRootNormalized/';
  if (absFile.startsWith(prefix)) {
    return absFile.substring(prefix.length);
  }
  return absFile;
}

String _normalizeSlashes(String path) => path.replaceAll('\\', '/');

String _joinPath(String a, String b) => a.endsWith(Platform.pathSeparator)
    ? '$a$b'
    : '$a${Platform.pathSeparator}$b';

/// Extracts URI strings from top-level `import` and `export` directives while
/// ignoring comments, declarations, and string literals inside code bodies.
List<String> _extractDirectiveUris(String source) {
  final uris = <String>[];
  var index = 0;
  final length = source.length;
  var depth = 0;
  var expectDirectiveUri = false;
  var inConditionalDirective = false;
  var expectConditionalUri = false;

  while (index < length) {
    final ch = source.codeUnitAt(index);

    // Skip whitespace.
    if (ch == 0x20 || ch == 0x09 || ch == 0x0D || ch == 0x0A) {
      index++;
      continue;
    }

    // Skip single-line comments.
    if (ch == 0x2F &&
        index + 1 < length &&
        source.codeUnitAt(index + 1) == 0x2F) {
      index += 2;
      while (index < length && source.codeUnitAt(index) != 0x0A) {
        index++;
      }
      continue;
    }

    // Skip nested block comments.
    if (ch == 0x2F &&
        index + 1 < length &&
        source.codeUnitAt(index + 1) == 0x2A) {
      index += 2;
      var commentDepth = 1;
      while (index < length && commentDepth > 0) {
        if (source.codeUnitAt(index) == 0x2F &&
            index + 1 < length &&
            source.codeUnitAt(index + 1) == 0x2A) {
          commentDepth++;
          index += 2;
        } else if (source.codeUnitAt(index) == 0x2A &&
            index + 1 < length &&
            source.codeUnitAt(index + 1) == 0x2F) {
          commentDepth--;
          index += 2;
        } else {
          index++;
        }
      }
      continue;
    }

    // Track brace/paren depth.
    if (ch == 0x7B || ch == 0x28 || ch == 0x5B) {
      depth++;
      expectDirectiveUri = false;
      index++;
      continue;
    }
    if (ch == 0x7D || ch == 0x29 || ch == 0x5D) {
      if (depth > 0) depth--;
      expectDirectiveUri = false;
      index++;
      continue;
    }

    if (ch == 0x3B) {
      if (depth == 0) {
        expectDirectiveUri = false;
        inConditionalDirective = false;
        expectConditionalUri = false;
      }
      index++;
      continue;
    }

    // Check raw string literals: r'...' / r"..."
    if (ch == 0x72 &&
        index + 1 < length &&
        (source.codeUnitAt(index + 1) == 0x27 ||
            source.codeUnitAt(index + 1) == 0x22)) {
      final parsed = _readStringLiteral(source, index + 1, isRaw: true);
      if (depth == 0 && (expectDirectiveUri || expectConditionalUri)) {
        uris.add(parsed.value);
        if (expectDirectiveUri) {
          inConditionalDirective = true;
        }
        expectDirectiveUri = false;
        expectConditionalUri = false;
      }
      index = parsed.nextIndex;
      continue;
    }

    // Check string literals: '...' / "..." / '''...''' / """..."""
    if (ch == 0x27 || ch == 0x22) {
      final parsed = _readStringLiteral(source, index, isRaw: false);
      if (depth == 0 && (expectDirectiveUri || expectConditionalUri)) {
        uris.add(parsed.value);
        if (expectDirectiveUri) {
          inConditionalDirective = true;
        }
        expectDirectiveUri = false;
        expectConditionalUri = false;
      }
      index = parsed.nextIndex;
      continue;
    }

    // Read identifiers.
    if (_isIdentStart(ch)) {
      final start = index;
      index++;
      while (index < length && _isIdentPart(source.codeUnitAt(index))) {
        index++;
      }
      final ident = source.substring(start, index);
      if (depth == 0) {
        expectDirectiveUri = false;
        if (ident == 'import' || ident == 'export') {
          expectDirectiveUri = true;
          inConditionalDirective = false;
          expectConditionalUri = false;
        } else if (ident == 'if' && inConditionalDirective) {
          expectConditionalUri = true;
        } else {
          expectConditionalUri = false;
        }
      }
      continue;
    }

    if (depth == 0) {
      expectDirectiveUri = false;
      expectConditionalUri = false;
    }
    index++;
  }

  return uris;
}

({String value, int nextIndex}) _readStringLiteral(
  String source,
  int quoteStart, {
  required bool isRaw,
}) {
  final quote = source.codeUnitAt(quoteStart);
  final isTriple =
      quoteStart + 2 < source.length &&
      source.codeUnitAt(quoteStart + 1) == quote &&
      source.codeUnitAt(quoteStart + 2) == quote;
  var i = quoteStart + (isTriple ? 3 : 1);
  final buffer = StringBuffer();

  while (i < source.length) {
    final c = source.codeUnitAt(i);
    if (!isRaw && c == 0x5C && i + 1 < source.length) {
      buffer.writeCharCode(source.codeUnitAt(i + 1));
      i += 2;
      continue;
    }
    if (c == quote) {
      if (isTriple) {
        if (i + 2 < source.length &&
            source.codeUnitAt(i + 1) == quote &&
            source.codeUnitAt(i + 2) == quote) {
          return (value: buffer.toString(), nextIndex: i + 3);
        }
      } else {
        return (value: buffer.toString(), nextIndex: i + 1);
      }
    }
    buffer.writeCharCode(c);
    i++;
  }

  return (value: buffer.toString(), nextIndex: source.length);
}

bool _isIdentStart(int c) =>
    (c >= 0x41 && c <= 0x5A) ||
    (c >= 0x61 && c <= 0x7A) ||
    c == 0x5F ||
    c == 0x24;

bool _isIdentPart(int c) => _isIdentStart(c) || (c >= 0x30 && c <= 0x39);
