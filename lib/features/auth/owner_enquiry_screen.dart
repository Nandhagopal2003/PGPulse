import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pgpulse/core/theme/app_colors.dart';
import 'package:pgpulse/data/models/owner_application.dart';
import 'package:pgpulse/data/providers.dart';
import 'package:pgpulse/features/auth/auth_provider.dart';
import 'package:url_launcher/url_launcher.dart';

class OwnerEnquiryScreen extends ConsumerStatefulWidget {
  const OwnerEnquiryScreen({super.key});

  @override
  ConsumerState<OwnerEnquiryScreen> createState() => _OwnerEnquiryScreenState();
}

class _OwnerEnquiryScreenState extends ConsumerState<OwnerEnquiryScreen> {
  static const _formUrl =
      'https://docs.google.com/forms/d/e/1FAIpQLSc_AaXpCL8520LOK--08L1Jj8iqfv5LYpim6vM1GBlphstC8Q/viewform';
  static const _whatsappUrl = 'https://wa.me/917904603620';
  static const _email = 'nandhagopal3710@gmail.com';
  final _picker = ImagePicker();
  final _controllers = <String, TextEditingController>{};
  final _sharingRents = <String, TextEditingController>{};
  final _facilities = <String>{};
  final _pgPhotos = <String>[];
  int _step = 0;
  bool _submitting = false;
  bool _agreed = false;
  String _pgType = 'Men';
  String _acType = 'AC';
  String _electricity = 'Included';
  String _licenceStatus = 'Have';
  String _ownerIdType = 'Masked Aadhaar';
  String? _ownerPhoto;
  String? _error;

  TextEditingController _controller(String key) =>
      _controllers.putIfAbsent(key, TextEditingController.new);

  @override
  void initState() {
    super.initState();
    for (final sharing in const ['1', '2', '3', '4']) {
      _sharingRents[sharing] = TextEditingController();
    }
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    for (final controller in _sharingRents.values) {
      controller.dispose();
    }
    super.dispose();
  }

  bool _validateStep() {
    final values = _controllers;
    bool required(String key) => (values[key]?.text.trim().isNotEmpty ?? false);
    bool phone(String key) =>
        RegExp(r'^\d{10}$').hasMatch(values[key]?.text.trim() ?? '');
    final valid = switch (_step) {
      0 =>
        required('ownerName') &&
            phone('ownerMobile') &&
            phone('whatsapp') &&
            required('ownerEmail') &&
            required('ownerAddress') &&
            required('emergencyName') &&
            phone('emergencyPhone'),
      1 =>
        required('pgName') &&
            required('pgAddress') &&
            required('area') &&
            required('city') &&
            required('pincode') &&
            (int.tryParse(values['buildings']?.text.trim() ?? '') ?? 0) > 0 &&
            (int.tryParse(values['floors']?.text.trim() ?? '') ?? 0) > 0,
      2 =>
        (int.tryParse(values['rooms']?.text.trim() ?? '') ?? 0) > 0 &&
            (int.tryParse(values['beds']?.text.trim() ?? '') ?? 0) > 0 &&
            (int.tryParse(values['vacantBeds']?.text.trim() ?? '') ?? -1) >=
                0 &&
            _sharingRents.values.every(
              (controller) => (int.tryParse(controller.text.trim()) ?? 0) > 0,
            ) &&
            (int.tryParse(values['advance']?.text.trim() ?? '') ?? -1) >= 0 &&
            (int.tryParse(values['notice']?.text.trim() ?? '') ?? -1) >= 0,
      _ => _pgPhotos.length >= 3 && _agreed,
    };
    setState(() => _error = valid ? null : 'Complete all required fields.');
    return valid;
  }

  Future<void> _pickOwnerPhoto() async {
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file != null && mounted) setState(() => _ownerPhoto = file.path);
  }

  Future<void> _pickPgPhotos() async {
    final files = await _picker.pickMultiImage();
    if (!mounted) return;
    setState(() => _pgPhotos.addAll(files.map((file) => file.path)));
  }

  Future<void> _submit() async {
    if (!_validateStep() || _submitting) return;
    final mobile = _controller('ownerMobile').text.trim();
    final existing = ref
        .read(ownerApplicationsProvider)
        .any((item) => item.ownerId == mobile || item.mobile == mobile);
    final accountExists = ref
        .read(demoAccountsProvider)
        .any((item) => item.phone == mobile);
    if (existing || accountExists) {
      setState(
        () => _error = 'An application or account already uses this phone.',
      );
      return;
    }
    setState(() => _submitting = true);
    final now = DateTime.now();
    final application = OwnerApplication(
      id: 'owner_application_${now.microsecondsSinceEpoch}',
      ownerId: mobile,
      ownerName: _controller('ownerName').text.trim(),
      mobile: mobile,
      email: _controller('ownerEmail').text.trim(),
      whatsapp: _controller('whatsapp').text.trim(),
      homeAddress: _controller('ownerAddress').text.trim(),
      emergencyContactName: _controller('emergencyName').text.trim(),
      emergencyContactPhone: _controller('emergencyPhone').text.trim(),
      ownerPhotoPath: _ownerPhoto,
      businessName: _controller('pgName').text.trim(),
      pgType: _pgType,
      address: _controller('pgAddress').text.trim(),
      fullAddress: _controller('pgAddress').text.trim(),
      area: _controller('area').text.trim(),
      city: _controller('city').text.trim(),
      pincode: _controller('pincode').text.trim(),
      nearbyLandmark: _controller('landmark').text.trim(),
      buildingCount: int.parse(_controller('buildings').text.trim()),
      floors: int.parse(_controller('floors').text.trim()),
      yearStarted: int.tryParse(_controller('yearStarted').text.trim()),
      managerName: _controller('managerName').text.trim(),
      managerPhone: _controller('managerPhone').text.trim(),
      totalRooms: int.parse(_controller('rooms').text.trim()),
      totalBeds: int.parse(_controller('beds').text.trim()),
      vacantBeds: int.parse(_controller('vacantBeds').text.trim()),
      sharingRents: {
        for (final entry in _sharingRents.entries)
          entry.key: int.parse(entry.value.text.trim()),
      },
      acType: _acType,
      advanceAmount: int.parse(_controller('advance').text.trim()),
      noticePeriodDays: int.parse(_controller('notice').text.trim()),
      electricity: _electricity,
      facilities: _facilities.toList(),
      houseRules: _controller('houseRules').text.trim(),
      gateClosingTime: _controller('gateTime').text.trim(),
      licenceStatus: _licenceStatus,
      ownerIdType: _ownerIdType,
      agreedToContact: _agreed,
      verificationDetails: 'In-app owner application',
      photoPaths: _pgPhotos,
      documentPaths: const [],
      status: OwnerApplicationStatus.pending,
      submittedAt: now,
      history: [
        OwnerApplicationHistory(
          status: OwnerApplicationStatus.pending,
          at: now,
        ),
      ],
    );
    final submitted = ref
        .read(ownerApplicationsProvider.notifier)
        .submit(application);
    if (mounted) setState(() => _submitting = false);
    if (!submitted) {
      setState(() => _error = 'An owner application already exists.');
      return;
    }
    if (mounted) setState(() => _step = 4);
  }

  @override
  Widget build(BuildContext context) {
    if (_step == 4) {
      return Scaffold(
        appBar: AppBar(title: const Text('Application sent')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Sent. Waiting for admin approval.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Are you a PG Owner?')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Text('Step ${_step + 1} of 4'),
          const SizedBox(height: 12),
          _stepFields(),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: AppColors.vacant)),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              if (_step > 0)
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => setState(() {
                      _step--;
                      _error = null;
                    }),
                    child: const Text('Back'),
                  ),
                ),
              if (_step > 0) const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _submitting
                      ? null
                      : () {
                          if (_validateStep()) {
                            if (_step == 3) {
                              _submit();
                            } else {
                              setState(() => _step++);
                            }
                          }
                        },
                  child: Text(_step == 3 ? 'Submit' : 'Next'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => _open(
              context,
              Uri.parse(_formUrl),
              'Could not open the demo request.',
            ),
            icon: const Icon(Icons.assignment_outlined),
            label: const Text('Request a demo'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _open(
              context,
              Uri.parse(_whatsappUrl),
              'Could not open WhatsApp.',
            ),
            icon: const Icon(Icons.chat_outlined),
            label: const Text('Contact via WhatsApp'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => _open(
              context,
              Uri(scheme: 'mailto', path: _email),
              'Could not open your email app.',
            ),
            icon: const Icon(Icons.email_outlined),
            label: const Text('Contact via Email'),
          ),
        ],
      ),
    );
  }

  Widget _stepFields() => switch (_step) {
    0 => _section([
      _field('ownerName', 'Full name *'),
      _field('ownerMobile', 'Mobile number *', phone: true),
      _field('whatsapp', 'WhatsApp number *', phone: true),
      _field('ownerEmail', 'Email *', email: true),
      _field('ownerAddress', 'Owner home address *', multiline: true),
      _field('emergencyName', 'Emergency contact name *'),
      _field('emergencyPhone', 'Emergency contact phone *', phone: true),
      OutlinedButton(
        onPressed: _pickOwnerPhoto,
        child: Text(_ownerPhoto == null ? 'Owner photo' : 'Owner photo added'),
      ),
    ]),
    1 => _section([
      _field('pgName', 'PG name *'),
      _dropdown(
        'PG type *',
        ['Men', 'Women', 'Co-living'],
        _pgType,
        (v) => _pgType = v,
      ),
      _field('pgAddress', 'Full address *', multiline: true),
      _field('area', 'Area *'),
      _field('city', 'City *'),
      _field('pincode', 'Pincode *', number: true),
      _field('landmark', 'Nearby landmark'),
      _field('buildings', 'Number of buildings *', number: true),
      _field('floors', 'Floors *', number: true),
      _field('yearStarted', 'Year started', number: true),
      _field('managerName', 'Manager / warden name'),
      _field('managerPhone', 'Manager / warden phone', phone: true),
    ]),
    2 => _section([
      _field('rooms', 'Total rooms *', number: true),
      _field('beds', 'Total beds *', number: true),
      _field('vacantBeds', 'Vacant beds *', number: true),
      const Text('Sharing type monthly rent *'),
      for (final sharing in _sharingRents.entries)
        _fieldController(
          '${sharing.key} sharing rent',
          sharing.value,
          number: true,
        ),
      _dropdown('AC / Non-AC *', ['AC', 'Non-AC'], _acType, (v) => _acType = v),
      _field('advance', 'Advance / deposit amount *', number: true),
      _field('notice', 'Notice period in days *', number: true),
      _dropdown(
        'Electricity *',
        ['Included', 'Extra'],
        _electricity,
        (v) => _electricity = v,
      ),
    ]),
    _ => _section([
      const Text('Facilities'),
      Wrap(
        children: [
          for (final facility in const [
            'WiFi',
            'Food',
            'Washing machine',
            'Hot water',
            'CCTV',
            'Parking',
            'Power backup',
          ])
            FilterChip(
              label: Text(facility),
              selected: _facilities.contains(facility),
              onSelected: (selected) => setState(() {
                selected
                    ? _facilities.add(facility)
                    : _facilities.remove(facility);
              }),
            ),
        ],
      ),
      _field('houseRules', 'House rules', multiline: true),
      _field('gateTime', 'Gate closing time'),
      OutlinedButton(
        onPressed: _pickPgPhotos,
        child: Text('${_pgPhotos.length} PG photo(s) selected (minimum 3)'),
      ),
      _dropdown(
        'PG licence status *',
        ['Have', 'Applied', 'Not yet'],
        _licenceStatus,
        (v) => _licenceStatus = v,
      ),
      _dropdown(
        'Owner ID type *',
        ['Passport', 'Voter ID', 'Masked Aadhaar'],
        _ownerIdType,
        (v) => _ownerIdType = v,
      ),
      CheckboxListTile(
        value: _agreed,
        onChanged: (value) => setState(() => _agreed = value ?? false),
        title: const Text('These details are true and I agree to be contacted'),
      ),
    ]),
  };

  Widget _section(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );

  Widget _field(
    String key,
    String label, {
    bool phone = false,
    bool email = false,
    bool number = false,
    bool multiline = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: _controller(key),
      keyboardType: phone
          ? TextInputType.phone
          : email
          ? TextInputType.emailAddress
          : number
          ? TextInputType.number
          : TextInputType.text,
      inputFormatters: phone || number
          ? [FilteringTextInputFormatter.digitsOnly]
          : null,
      maxLines: multiline ? 3 : 1,
      decoration: InputDecoration(labelText: label),
    ),
  );

  Widget _fieldController(
    String label,
    TextEditingController controller, {
    bool number = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      keyboardType: number ? TextInputType.number : TextInputType.text,
      inputFormatters: number ? [FilteringTextInputFormatter.digitsOnly] : null,
      decoration: InputDecoration(labelText: label),
    ),
  );

  Widget _dropdown(
    String label,
    List<String> values,
    String value,
    ValueChanged<String> onChanged,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String>(
      value: value,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final item in values)
          DropdownMenuItem(value: item, child: Text(item)),
      ],
      onChanged: (item) {
        if (item != null) setState(() => onChanged(item));
      },
    ),
  );

  Future<void> _open(BuildContext context, Uri uri, String errorMessage) async {
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage)));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage)));
      }
    }
  }
}
