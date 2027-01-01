import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pgpulse/data/remote/supabase_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('features see no client unless the app connected one', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(supabaseClientProvider), isNull);
  });

  test('a failed start is reported and does not stop the app', () async {
    final errors = <FlutterErrorDetails>[];
    final previousHandler = FlutterError.onError;
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = previousHandler);

    final client = await connectSupabase(
      start: () async => throw StateError('no backend'),
    );

    expect(client, isNull);
    expect(errors.single.library, 'supabase');
  });

  test('connects without a signed-in user', () async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => Supabase.instance.dispose());

    final client = await connectSupabase();

    expect(client, isNotNull);
    expect(client!.auth.currentUser, isNull);
  });
}
