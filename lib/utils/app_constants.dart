/// Global constants for the New Yummy application.
class AppConstants {
  // App Info
  static const String appName = 'New Yummy';
  static const String appTagline = 'Food Products Distribution & Sales';

  // Supabase Configuration
  // Note: Only the public URL and Anon (Publishable) key are used here.
  // NEVER put the service_role key into the mobile application.
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://gthvsmkawzqmlkxlcmlx.supabase.co',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_UjJKqF2JHChYQjsoqTbJ-Q_z_Jwv0MA',
  );

  // User Roles
  static const String roleAdmin = 'admin';
  static const String roleSalesman = 'salesman';

  // Currency
  static const String currency = 'Rs.';

  // Storage / Session Keys
  static const String keyUserRole = 'user_role';
  static const String keyUserId = 'user_id';

  // Validation Limits
  static const int minPasswordLength = 6;
}
