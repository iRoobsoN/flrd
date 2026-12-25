/// Donation/support endpoints in FLRD. Paid plans do not exist yet;
/// never add checkout URLs here until billing is real end to end.
class MonetizationConfig {
  const MonetizationConfig._();

  /// Direct Pix key for Brazilian donations.
  static const String pixKey = 'robson.dv14@gmail.com';

  /// PayPal donation URL for international contributors.
  static const String payPalUrl =
      'https://www.paypal.com/cgi-bin/webscr?cmd=_donations&business=robson.dv14@gmail.com&currency_code=USD';

  /// GitHub Sponsors profile link for Robson David.
  static const String githubSponsorsUrl =
      'https://github.com/sponsors/iRoobsoN';

  /// Free Google AI Studio API key creation URL.
  static const String googleAiStudioUrl =
      'https://aistudio.google.com/app/apikey';
}
