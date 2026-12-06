import 'package:flutter/foundation.dart';

/// Build-time settings, passed with --dart-define (see README).
class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Public website, used for the privacy policy link.
  static const siteUrl =
      String.fromEnvironment('SITE_URL', defaultValue: 'https://shetribe.example.com');

  /// Where the app lives; used in ticket links.
  static const appUrl =
      String.fromEnvironment('APP_URL', defaultValue: 'https://app.shetribe.in');

  /// Set true for App Store / Play Store builds. Store rules generally require
  /// their own billing for in-app digital memberships (and Apple names QR codes
  /// specifically), so in store builds the app does not sell memberships.
  /// Event tickets (a real-world event) are not affected.
  static const storeBuild = bool.fromEnvironment('STORE_BUILD');

  /// With no Supabase keys the app runs on sample data so you can click through it.
  static bool get isDemo => supabaseUrl.isEmpty || supabaseAnonKey.isEmpty;

  /// Archived sections (Dec 2026): hidden from the app, code kept so they can be switched back on.
  static const showCommunity = false;
  static const showMembership = false;

  static bool get membershipPurchaseAllowed => kIsWeb || !storeBuild;

  /// Dummy sign-in code used in demo mode (and for test numbers on the server).
  static const demoCode = '123456';

  static const privacyUrl =
      'https://shetribe.vercel.app/#:~:text=agree%20to%20our-,Privacy%20Policy';
}
