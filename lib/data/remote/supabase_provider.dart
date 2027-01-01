import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pgpulse/core/config/supabase_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The connected Supabase client, or null when it could not start (and in
/// tests). Features must keep working on local data when this is null.
final supabaseClientProvider = Provider<SupabaseClient?>((ref) => null);

/// Starts Supabase without blocking the app if it fails.
Future<SupabaseClient?> connectSupabase({
  @visibleForTesting Future<SupabaseClient> Function() start = _start,
}) async {
  try {
    return await start();
  } catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'supabase',
        context: ErrorDescription(
          'while connecting to Supabase; continuing with local data only',
        ),
      ),
    );
    return null;
  }
}

Future<SupabaseClient> _start() async {
  final supabase = await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
    // Warden invitation links are handled in app.dart. Turn this on when a
    // browser-based sign-in needs to return to the app.
    authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
  );
  return supabase.client;
}
