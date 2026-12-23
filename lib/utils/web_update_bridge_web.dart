import 'dart:js_interop';

// Defined in web/flutter_bootstrap.js.
@JS('msmUpdate.check')
external JSPromise<JSString> _check();

@JS('msmUpdate.reload')
external JSPromise<JSAny?> _reload();

/// Id of the deployed web build when it differs from the running one, else null.
/// Throws when the site cannot be reached.
Future<String?> fetchNewWebBuildId() async {
  final id = (await _check().toDart).toDart;
  return id.isEmpty ? null : id;
}

/// Reloads the page. Throws, without reloading, when the site is unreachable.
Future<void> reloadWebApp() async {
  await _reload().toDart;
}
