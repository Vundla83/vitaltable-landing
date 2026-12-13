import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../platform/browser.dart' as browser;

/// Hands a text file to the person's browser as a download.
///
/// The one implementation, [BrowserFileSaver], uses the console's browser
/// layer (`lib/platform/`, built on `package:web`). Tests override
/// [fileSaverProvider] with a fake that records what was saved.
abstract class FileSaver {
  void save(String name, String text);
}

class BrowserFileSaver implements FileSaver {
  const BrowserFileSaver();

  @override
  void save(String name, String text) => browser.saveTextFile(name, text);
}

final fileSaverProvider = Provider<FileSaver>(
  (ref) => const BrowserFileSaver(),
);
