/// Build-time settings, passed with --dart-define.
class Config {
  static const googleClientId = String.fromEnvironment('GOOGLE_CLIENT_ID');
  static const googleClientSecret = String.fromEnvironment(
    'GOOGLE_CLIENT_SECRET',
  );

  /// The crsphy-lifelog folder in Google Drive.
  static const driveRootFolderId = String.fromEnvironment(
    'DRIVE_ROOT_FOLDER_ID',
    defaultValue: '1g1IqPcXA8DlwPNxqoyaJpse6SdBPlTvH',
  );

  static const appVersion = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: 'dev',
  );

  static bool get hasGoogleClient => googleClientId.isNotEmpty;
}
