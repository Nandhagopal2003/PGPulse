import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:pgpulse/app.dart';
import 'package:pgpulse/data/models/app_user.dart';
import 'package:pgpulse/data/models/booking.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/features/auth/app_onboarding_screen.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:pgpulse/features/owner/tenant_requests_page.dart';
import 'package:pgpulse/features/tenant/tenant_experience.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('tenant booking profile requires verified contact and ID details', () {
    const incomplete = TenantProfile(
      fullName: 'Arun',
      preferredCity: 'Chennai',
      accommodation: 'No preference',
      occupation: 'Student',
      roomSharing: 'No preference',
      foodPreference: 'No preference',
    );
    expect(incomplete.bookingProfileComplete, isFalse);

    const complete = TenantProfile(
      fullName: 'Arun',
      preferredCity: 'Chennai',
      accommodation: 'No preference',
      occupation: 'Student',
      roomSharing: 'No preference',
      foodPreference: 'No preference',
      workplaceLocation: 'College',
      photoPath: '/tmp/photo.jpg',
      permanentAddress: 'Chennai',
      emergencyContactName: 'Parent',
      emergencyContactPhone: '9876543210',
      idType: 'Masked Aadhaar',
    );
    expect(complete.bookingProfileComplete, isTrue);
  });

  test('booking details are visible only to the owner of that PG', () {
    const ownerPgIds = {'pg_owner'};
    final ownBooking = Booking(
      id: 'own',
      pgId: 'pg_owner',
      pgName: 'Owner PG',
      guestName: 'Arun',
      phone: '2',
      sharing: SharingType.two,
      ac: false,
      status: BookingStatus.requested,
      moveIn: DateTime(2027),
      rent: 6000,
    );
    final otherBooking = Booking(
      id: 'other',
      pgId: 'pg_other',
      pgName: 'Other PG',
      guestName: 'Arun',
      phone: '2',
      sharing: SharingType.two,
      ac: false,
      status: BookingStatus.requested,
      moveIn: DateTime(2027),
      rent: 6000,
    );
    expect(bookingBelongsToOwnerPg(ownBooking, ownerPgIds), isTrue);
    expect(bookingBelongsToOwnerPg(otherBooking, ownerPgIds), isFalse);
  });
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  test('tenant profile and completion persist per local account', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final overrides = [
      sharedPreferencesProvider.overrideWithValue(preferences),
    ];
    final first = ProviderContainer(overrides: overrides);
    await first
        .read(authProvider.notifier)
        .login(
          const AppUser(
            name: 'Taylor Tenant',
            phone: '9876543210',
            role: UserRole.tenant,
          ),
        );
    const profile = TenantProfile(
      fullName: 'Taylor Tenant',
      preferredCity: 'Chennai',
      accommodation: 'No preference',
      occupation: 'Student',
      roomSharing: 'No preference',
      foodPreference: 'Both',
      facilities: {'Wi-Fi', 'Laundry'},
    );

    await first.read(tenantExperienceProvider.notifier).saveProfile(profile);
    await first.read(tenantExperienceProvider.notifier).completeOnboarding();
    first.dispose();

    final restored = ProviderContainer(overrides: overrides);
    addTearDown(restored.dispose);
    expect(
      restored.read(tenantExperienceProvider).profile?.preferredCity,
      'Chennai',
    );
    expect(restored.read(tenantExperienceProvider).isComplete, isTrue);

    await restored.read(authProvider.notifier).logout();
    await restored
        .read(authProvider.notifier)
        .login(
          const AppUser(
            name: 'Another Tenant',
            phone: '9876543211',
            role: UserRole.tenant,
          ),
        );
    expect(restored.read(tenantExperienceProvider).profile, isNull);
    expect(restored.read(tenantExperienceProvider).isComplete, isFalse);
  });

  testWidgets('owner session bypasses tenant onboarding', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({
      SessionKeys.phone: '1',
      SessionKeys.name: 'Ramesh',
      SessionKeys.role: 'owner',
      AppOnboardingKeys.complete: true,
    });
    final preferences = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
        child: const PgPulseApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PG Occupancy'), findsOneWidget);
    expect(find.text("Let's set up your profile"), findsNothing);
  });
}
