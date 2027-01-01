/// Connection details for the ColivPulse Supabase project (Mumbai).
///
/// Both values are public by design and ship inside the app. Access to data is
/// controlled by Row Level Security in `supabase/migrations`. Never put an
/// `sb_secret_...` or `service_role` key in this app.
abstract final class SupabaseConfig {
  static const url = 'https://itmbhkxhpjvtiwbkbtaa.supabase.co';
  static const publishableKey =
      'sb_publishable_emrenWaSJ_1eVezlu57_fw_SeaOX8J4';
}
