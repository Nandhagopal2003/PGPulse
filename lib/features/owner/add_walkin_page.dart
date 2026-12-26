import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/core/utils/formatters.dart';
import 'package:pgpulse/data/models/bed.dart';
import 'package:pgpulse/data/models/enums.dart';
import 'package:pgpulse/data/models/room.dart';
import 'package:pgpulse/data/models/tenant.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';

class AddWalkinPage extends ConsumerStatefulWidget {
  const AddWalkinPage({super.key, required this.bedId});

  final String bedId;

  @override
  ConsumerState<AddWalkinPage> createState() => _AddWalkinPageState();
}

class _AddWalkinPageState extends ConsumerState<AddWalkinPage> {
  final _formKey = GlobalKey<FormState>();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  DateTime _walkinDate = DateUtils.dateOnly(DateTime.now());
  String? _error;

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bed = ref
        .watch(ownerBedsProvider)
        .where((item) => item.id == widget.bedId)
        .firstOrNull;
    final room = bed == null
        ? null
        : ref
              .watch(roomsProvider)
              .where((item) => item.id == bed.roomId)
              .firstOrNull;
    final pg = room == null
        ? null
        : ref
              .watch(currentOwnerPgsProvider)
              .where((item) => item.id == room.pgId)
              .firstOrNull;

    if (bed == null || room == null || pg == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Add Walkin')),
        body: const Center(child: Text('This bed is no longer available.')),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Add Walkin')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth > 640
              ? 640.0
              : constraints.maxWidth;
          return Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: width,
              height: constraints.maxHeight,
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    Text(
                      'Floor ${room.floor} · Room ${room.number} · '
                      'Bed ${bed.code}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const ValueKey('walkin_first_name'),
                      controller: _firstName,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'First Name *',
                        hintText: 'Enter First Name',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Enter the first name.'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const ValueKey('walkin_last_name'),
                      controller: _lastName,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Last Name',
                        hintText: 'Enter Last Name',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const ValueKey('walkin_mobile'),
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                      maxLength: 10,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Mobile Number *',
                        hintText: 'Enter Mobile Number',
                        prefixText: '+91 ',
                        counterText: '',
                      ),
                      validator: (value) {
                        final phone = value?.trim() ?? '';
                        return RegExp(r'^[6-9]\d{9}$').hasMatch(phone)
                            ? null
                            : 'Enter a valid 10-digit mobile number.';
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      key: const ValueKey('walkin_email'),
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Email ID',
                        hintText: 'Enter Email ID',
                      ),
                      validator: (value) {
                        final email = value?.trim() ?? '';
                        if (email.isEmpty ||
                            RegExp(
                              r'^[^@\s]+@[^@\s]+\.[^@\s]+$',
                            ).hasMatch(email)) {
                          return null;
                        }
                        return 'Enter a valid email address.';
                      },
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      key: const ValueKey('walkin_date'),
                      borderRadius: BorderRadius.circular(14),
                      onTap: _pickWalkinDate,
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Walkin Date',
                          suffixIcon: Icon(Icons.calendar_month_outlined),
                        ),
                        child: Text(
                          DateFormat('dd-MM-yyyy').format(_walkinDate),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Starting monthly rent: ${formatInr(pg.priceFrom)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                      ),
                    ),
                    if (pg.priceFrom <= 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'Set a starting rent in the PG profile before adding '
                          'a walk-in tenant.',
                          style: Theme.of(
                            context,
                          ).textTheme.bodySmall?.copyWith(color: AppColors.due),
                        ),
                      ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(color: AppColors.due),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => _addTenant(bed, room, pg.priceFrom),
                  child: const Text('Add'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickWalkinDate() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _walkinDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(today.year, today.month, today.day),
    );
    if (picked != null) {
      setState(() {
        _walkinDate = DateTime(picked.year, picked.month, picked.day);
      });
    }
  }

  void _addTenant(Bed bed, Room room, int rent) {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    if (bed.status != BedStatus.vacant || bed.tenantId != null) {
      setState(() => _error = 'This bed is no longer available.');
      return;
    }
    if (rent <= 0) {
      setState(
        () => _error = 'The PG starting rent must be greater than zero.',
      );
      return;
    }

    final firstName = _firstName.text.trim();
    final lastName = _lastName.text.trim();
    final tenant = Tenant(
      id: 'walkin_${bed.id}_${DateTime.now().microsecondsSinceEpoch}',
      name: [firstName, lastName].where((name) => name.isNotEmpty).join(' '),
      phone: _phone.text.trim(),
      email: _email.text.trim().isEmpty ? null : _email.text.trim(),
      rent: rent,
      ebShare: 0,
      checkIn: _walkinDate,
      bedId: bed.id,
      pgId: room.pgId,
      roomNumber: room.number,
      bedCode: bed.code,
    );
    final assigned = ref.read(ownerBedsProvider.notifier).assignTenant(tenant);
    if (!assigned) {
      setState(() => _error = 'This bed is no longer available.');
      return;
    }
    Navigator.of(context).pop(true);
  }
}
