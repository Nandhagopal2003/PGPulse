import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pgpulse/data/models/complaint.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('resolving a complaint saves a persistent resolution timestamp', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final startedAt = DateTime.now();

    container
        .read(complaintsProvider.notifier)
        .setStatus('cmp_wifi', ComplaintStatus.resolved);
    final complaint = container
        .read(complaintsProvider)
        .singleWhere((item) => item.id == 'cmp_wifi');

    expect(complaint.resolvedAt, isNotNull);
    expect(complaint.resolvedAt!.isBefore(startedAt), isFalse);
    expect(
      complaint.isVisibleAt(
        complaint.resolvedAt!.add(const Duration(hours: 24)),
      ),
      isFalse,
    );
    expect(
      complaint.isVisibleAt(
        complaint.resolvedAt!.add(const Duration(hours: 23, minutes: 59)),
      ),
      isTrue,
    );
    final restored = Complaint.fromJson(complaint.toJson());
    expect(restored.resolvedAt, complaint.resolvedAt);
  });

  test('owner response can resolve and timestamp a complaint', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    container
        .read(complaintsProvider.notifier)
        .respond('cmp_wifi', ComplaintStatus.resolved, 'The issue is fixed.');
    final complaint = container
        .read(complaintsProvider)
        .singleWhere((item) => item.id == 'cmp_wifi');

    expect(complaint.status, ComplaintStatus.resolved);
    expect(complaint.resolvedAt, isNotNull);
    expect(complaint.respondedAt, isNotNull);
    expect(
      container
          .read(activeComplaintsProvider)
          .any((item) => item.id == complaint.id),
      isTrue,
    );
  });

  testWidgets('resolved complaints disappear automatically after 24 hours', (
    tester,
  ) async {
    var clock = DateTime.now();
    final container = ProviderContainer(
      overrides: [complaintClockProvider.overrideWithValue(() => clock)],
    );
    addTearDown(container.dispose);
    container
        .read(complaintsProvider.notifier)
        .setStatus('cmp_wifi', ComplaintStatus.inProgress);
    container
        .read(complaintsProvider.notifier)
        .setStatus('cmp_wifi', ComplaintStatus.resolved);

    expect(
      container
          .read(activeComplaintsProvider)
          .any((complaint) => complaint.id == 'cmp_wifi'),
      isTrue,
    );
    final resolvedAt = container
        .read(complaintsProvider)
        .singleWhere((complaint) => complaint.id == 'cmp_wifi')
        .resolvedAt!;
    clock = resolvedAt;
    container.invalidate(activeComplaintsProvider);
    expect(
      container
          .read(activeComplaintsProvider)
          .any((complaint) => complaint.id == 'cmp_wifi'),
      isTrue,
    );

    clock = resolvedAt.add(const Duration(hours: 24));
    await tester.pump(const Duration(hours: 24));
    await tester.pump();

    expect(
      container
          .read(activeComplaintsProvider)
          .any((complaint) => complaint.id == 'cmp_wifi'),
      isFalse,
    );
    expect(
      container
          .read(complaintsProvider)
          .any((complaint) => complaint.id == 'cmp_wifi'),
      isTrue,
    );
  });
}
