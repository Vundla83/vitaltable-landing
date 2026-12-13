final Map<String, String> _memory = {};

/// Files "saved" outside a browser, newest last, so tests can check them.
final List<({String name, String text})> savedFiles = [];

String? storageRead(String key) => _memory[key];

void storageWrite(String key, String value) => _memory[key] = value;

void storageClear() => _memory.clear();

void saveTextFile(String name, String text) =>
    savedFiles.add((name: name, text: text));

/// The address the page was opened with.
Uri pageUri() => Uri.parse('http://localhost/');

/// Scheme, host and port, with no trailing slash.
String pageOrigin() => 'http://localhost';

/// Whether the browser believes it has a network connection.
bool isOnline() => true;

/// Removes sign-in tokens from the address bar without reloading.
void replaceAddress(String path) {}

/// Whether the page's own focus is in a text field. Always true outside a
/// browser, where Flutter's focus is the only one.
bool typingTargetHasFocus() => true;
