import 'package:flutter_riverpod/flutter_riverpod.dart';

final demoOwnerPaymentsProvider =
    NotifierProvider<DemoOwnerPaymentsNotifier, Map<String, DemoOwnerPayment>>(
      DemoOwnerPaymentsNotifier.new,
    );

enum DemoPaymentStatus { pending, successful, failed }

extension DemoPaymentStatusX on DemoPaymentStatus {
  String get label => switch (this) {
    DemoPaymentStatus.pending => 'Payment Pending (Demo)',
    DemoPaymentStatus.successful => 'Demo Payment Successful',
    DemoPaymentStatus.failed => 'Payment Failed (Demo)',
  };
}

enum DemoPaymentMethod { googlePay, phonePe, paytm, upiId, other }

extension DemoPaymentMethodX on DemoPaymentMethod {
  String get label => switch (this) {
    DemoPaymentMethod.googlePay => 'Google Pay',
    DemoPaymentMethod.phonePe => 'PhonePe',
    DemoPaymentMethod.paytm => 'Paytm',
    DemoPaymentMethod.upiId => 'UPI ID',
    DemoPaymentMethod.other => 'Other payment options',
  };
}

class DemoOwnerPayment {
  const DemoOwnerPayment({
    required this.ownerId,
    required this.billingMonth,
    required this.amount,
    required this.method,
    required this.status,
    required this.transactionReference,
    required this.updatedAt,
    required this.pgNames,
  });

  final String ownerId;
  final DateTime billingMonth;
  final int amount;
  final DemoPaymentMethod method;
  final DemoPaymentStatus status;
  final String transactionReference;
  final DateTime updatedAt;
  final List<String> pgNames;

  DemoOwnerPayment copyWith({
    int? amount,
    DemoPaymentMethod? method,
    DemoPaymentStatus? status,
    DateTime? updatedAt,
    List<String>? pgNames,
  }) => DemoOwnerPayment(
    ownerId: ownerId,
    billingMonth: billingMonth,
    amount: amount ?? this.amount,
    method: method ?? this.method,
    status: status ?? this.status,
    transactionReference: transactionReference,
    updatedAt: updatedAt ?? this.updatedAt,
    pgNames: pgNames == null ? this.pgNames : List.unmodifiable(pgNames),
  );
}

class DemoOwnerPaymentsNotifier
    extends Notifier<Map<String, DemoOwnerPayment>> {
  @override
  Map<String, DemoOwnerPayment> build() => const {};

  static String keyFor(String ownerId, DateTime billingMonth) =>
      '$ownerId|${billingMonth.year}-${billingMonth.month.toString().padLeft(2, '0')}';

  DemoOwnerPayment selectMethod({
    required String ownerId,
    required DateTime billingMonth,
    required int amount,
    required DemoPaymentMethod method,
    required List<String> pgNames,
  }) {
    final normalizedMonth = DateTime(billingMonth.year, billingMonth.month);
    final key = keyFor(ownerId, normalizedMonth);
    final existing = state[key];
    if (existing?.status == DemoPaymentStatus.successful) {
      return existing!;
    }

    final payment =
        existing?.copyWith(
          amount: amount,
          method: method,
          status: DemoPaymentStatus.pending,
          updatedAt: DateTime.now(),
          pgNames: pgNames,
        ) ??
        DemoOwnerPayment(
          ownerId: ownerId,
          billingMonth: normalizedMonth,
          amount: amount,
          method: method,
          status: DemoPaymentStatus.pending,
          transactionReference:
              'DEMO-${normalizedMonth.year}'
              '${normalizedMonth.month.toString().padLeft(2, '0')}-'
              '${DateTime.now().microsecondsSinceEpoch}',
          updatedAt: DateTime.now(),
          pgNames: List.unmodifiable(pgNames),
        );
    state = {...state, key: payment};
    return payment;
  }

  DemoOwnerPayment setOutcome({
    required String ownerId,
    required DateTime billingMonth,
    required DemoPaymentStatus status,
  }) {
    final key = keyFor(ownerId, billingMonth);
    final existing = state[key];
    if (existing == null) {
      throw StateError('Select a demo payment method first.');
    }
    if (existing.status == DemoPaymentStatus.successful &&
        status != DemoPaymentStatus.successful) {
      return existing;
    }
    final payment = existing.copyWith(
      status: status,
      updatedAt: DateTime.now(),
    );
    state = {...state, key: payment};
    return payment;
  }
}
