class RentPaymentAmount {
  const RentPaymentAmount({
    required this.monthlyRent,
    required this.billingMonth,
    required this.daysInMonth,
    required this.payableDays,
    required this.isProrated,
    required this.amount,
  });

  final int monthlyRent;
  final DateTime billingMonth;
  final int daysInMonth;
  final int payableDays;
  final bool isProrated;
  final int amount;
}

enum RentPaymentStatus { paid, pending, overdue, upcoming }

RentPaymentAmount calculateRentPayment({
  required int monthlyRent,
  required DateTime joiningDate,
  required DateTime billingMonth,
}) {
  final month = DateTime(billingMonth.year, billingMonth.month);
  final joiningMonth = DateTime(joiningDate.year, joiningDate.month);
  if (month.isBefore(joiningMonth)) {
    throw ArgumentError.value(
      billingMonth,
      'billingMonth',
      'Cannot calculate rent before the joining month.',
    );
  }

  final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
  final isJoiningMonth =
      month.year == joiningMonth.year && month.month == joiningMonth.month;
  final payableDays = isJoiningMonth
      ? daysInMonth - joiningDate.day + 1
      : daysInMonth;
  final isProrated = isJoiningMonth && joiningDate.day > 1;
  final amount = (monthlyRent / daysInMonth * payableDays).round();

  return RentPaymentAmount(
    monthlyRent: monthlyRent,
    billingMonth: month,
    daysInMonth: daysInMonth,
    payableDays: payableDays,
    isProrated: isProrated,
    amount: amount,
  );
}

RentPaymentStatus rentPaymentStatus({
  required bool isPaid,
  required bool isUpcoming,
  required DateTime dueDate,
  required DateTime today,
}) {
  if (isPaid) {
    return RentPaymentStatus.paid;
  }
  if (isUpcoming) {
    return RentPaymentStatus.upcoming;
  }
  final todayDate = DateTime(today.year, today.month, today.day);
  final dueDateOnly = DateTime(dueDate.year, dueDate.month, dueDate.day);
  return todayDate.isAfter(dueDateOnly)
      ? RentPaymentStatus.overdue
      : RentPaymentStatus.pending;
}

String? rentPaymentReminder({required DateTime today, required bool isPaid}) {
  if (isPaid) {
    return null;
  }
  return switch (today.day) {
    1 => 'Your monthly rent payment is due. Please complete your payment.',
    3 => 'Reminder: Your monthly rent payment is still pending.',
    5 => 'Final reminder: Please pay your rent today.',
    _ when today.day > 5 =>
      'Your rent payment is overdue. Please complete your payment.',
    _ => null,
  };
}
