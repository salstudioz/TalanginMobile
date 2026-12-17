/// Controls edition-specific features while keeping v1 and v2 selectable from
/// the same codebase via `--dart-define=TALANGIN_EDITION=v1` (or `v2`).
abstract final class AppEdition {
  static const String edition = String.fromEnvironment(
    'TALANGIN_EDITION',
    defaultValue: 'v2',
  );

  static bool get isV2 => edition.trim().toLowerCase() != 'v1';

  static String get versionLabel => isV2 ? 'Versi 2.0' : 'Versi 1.0';
}

