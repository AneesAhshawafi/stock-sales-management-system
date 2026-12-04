import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Abstraction for resolving the temporary directory used to stage unposted
/// document scans before operation commit.
abstract interface class DocumentTempDirectoryProvider {
  Future<Directory> getTempDirectory();
}

/// Default [DocumentTempDirectoryProvider] backed by `path_provider`'s
/// `getTemporaryDirectory()`.
class PathProviderTempDirectoryProvider
    implements DocumentTempDirectoryProvider {
  const PathProviderTempDirectoryProvider();

  @override
  Future<Directory> getTempDirectory() => getTemporaryDirectory();
}

/// Fixed-directory [DocumentTempDirectoryProvider] useful in tests.
class FixedTempDirectoryProvider implements DocumentTempDirectoryProvider {
  const FixedTempDirectoryProvider(this.directory);

  final Directory directory;

  @override
  Future<Directory> getTempDirectory() async => directory;
}
