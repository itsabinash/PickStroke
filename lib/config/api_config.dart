class ApiConfig {
  static const String getSongBpmApiKey =
      String.fromEnvironment('GET_SONG_BPM_API_KEY');
  static const String getSongBpmBaseUrl = 'https://api.getsong.co';
  static const String getSongBpmAttributionUrl = 'https://getsongbpm.com';

  static const String appVersion = '1.0.0';

  // Official Pickstroke Website & Legal Links (Single source of truth)
  static const String websiteUrl = 'https://itsabinash.github.io/PickStroke/';
  static const String privacyPolicyUrl =
      'https://itsabinash.github.io/PickStroke/#privacy';
  static const String termsUrl =
      'https://itsabinash.github.io/PickStroke/#terms';
}
