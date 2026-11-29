import 'dart:io' show Platform;

import 'models.dart';
import 'updates.dart' show appVersion;

/// All the app tells the core for the diagnostics: its version and the
/// system's locale. The core keeps only the language of the locale, and
/// reads everything else itself, the system it runs on included.
DiagnosticContext diagnosticContext({String? locale}) {
  return DiagnosticContext(
    appVersion: appVersion,
    language: locale ?? Platform.localeName,
  );
}
