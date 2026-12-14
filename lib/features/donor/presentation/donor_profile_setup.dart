import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/utils/city_name.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../../../config/constants/app_constants.dart';
import '../../../shared/models/donor_profile.dart';
import '../../../shared/models/enums.dart';
import '../../../shared/widgets/loading_overlay.dart';
import '../../../shared/widgets/location_fields.dart';
import '../../emergency_contact/presentation/emergency_contact_consent_screen.dart';
import '../logic/donor_provider.dart';

class DonorProfileSetup extends StatefulWidget {
  const DonorProfileSetup({super.key, this.initialProfile});

  final DonorProfile? initialProfile;

  @override
  State<DonorProfileSetup> createState() => _DonorProfileSetupState();
}

class _DonorProfileSetupState extends State<DonorProfileSetup> {
  final _emergencyNameController = TextEditingController();
  final _emergencyPhoneController = TextEditingController();
  final _latitudeController = TextEditingController();
  final _longitudeController = TextEditingController();
  final _cityController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  BloodGroup _bloodGroup = BloodGroup.o;
  RhFactor _rhFactor = RhFactor.positive;
  int _radiusKm = 10;

  @override
  void initState() {
    super.initState();
    final profile = widget.initialProfile;
    if (profile == null) return;
    _bloodGroup = profile.bloodGroup;
    _rhFactor = profile.rhFactor;
    _cityController.text = profile.city;
    _radiusKm = profile.radiusKm.clamp(5, 30).toInt();
    _emergencyNameController.text = profile.emergencyContactName ?? '';
    _emergencyPhoneController.text = profile.emergencyContactPhone ?? '';
    if (profile.matchingLocationConfirmed) {
      _latitudeController.text = profile.lat?.toString() ?? '';
      _longitudeController.text = profile.lng?.toString() ?? '';
    }
  }

  @override
  void dispose() {
    _emergencyNameController.dispose();
    _emergencyPhoneController.dispose();
    _latitudeController.dispose();
    _longitudeController.dispose();
    _cityController.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null ||
        (widget.initialProfile != null &&
            widget.initialProfile!.userId != userId)) {
      return;
    }

    final provider = context.read<DonorProvider>();
    final success = await provider.saveProfile(
      userId: userId,
      bloodGroup: _bloodGroup,
      rhFactor: _rhFactor,
      city: _cityController.text.trim(),
      lat: double.parse(_latitudeController.text.trim()),
      lng: double.parse(_longitudeController.text.trim()),
      radiusKm: _radiusKm,
      emergencyContactName: _emergencyNameController.text.trim().isEmpty
          ? null
          : _emergencyNameController.text.trim(),
      emergencyContactPhone: _emergencyPhoneController.text.trim().isEmpty
          ? null
          : _emergencyPhoneController.text.trim(),
    );

    if (success && mounted) {
      if (widget.initialProfile != null) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DonorProvider>();
    final scheme = Theme.of(context).colorScheme;

    return LoadingOverlay(
      isLoading: provider.isLoading,
      child: Scaffold(
        appBar: AppBar(
          actions: const [EmergencyContactConsentAction()],
          title: Text(
            widget.initialProfile == null
                ? 'Donor profile'
                : 'Edit donor profile',
          ),
        ),
        body: LifePulsePage(
          maxWidth: 760,
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LpHeader(
                  eyebrow: '01 / YOUR PROFILE',
                  title: 'Start with what makes you, you.',
                  subtitle:
                      'A few details help hospitals find the right match.',
                ),
                const SizedBox(height: 24),
                const LpJourney(
                  labels: ['Blood type', 'Preferences', 'Contact'],
                  currentIndex: 0,
                ),
                const SizedBox(height: 24),
                Icon(Icons.bloodtype, size: 64, color: scheme.primary),
                const SizedBox(height: 16),
                Text(
                  widget.initialProfile == null
                      ? 'Set up your donor profile'
                      : 'Update your donor profile',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'This helps us match you with nearby hospitals when someone needs blood.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 32),

                // Blood group
                Text(
                  'Blood Group',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: AppConstants.bloodGroups.map((group) {
                    final isSelected = _bloodGroup.name == group.toLowerCase();
                    return ChoiceChip(
                      label: Text(group),
                      selected: isSelected,
                      onSelected: (selected) {
                        if (selected) {
                          setState(() {
                            _bloodGroup = BloodGroup.values.byName(
                              group.toLowerCase(),
                            );
                          });
                        }
                      },
                      selectedColor: scheme.primaryContainer,
                      labelStyle: TextStyle(
                        color: isSelected
                            ? scheme.onPrimaryContainer
                            : scheme.onSurface,
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),

                // Rh factor
                Text(
                  'Rh Factor',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<RhFactor>(
                  segments: const [
                    ButtonSegment(
                      value: RhFactor.positive,
                      label: Text('Positive (+)'),
                    ),
                    ButtonSegment(
                      value: RhFactor.negative,
                      label: Text('Negative (-)'),
                    ),
                  ],
                  selected: {_rhFactor},
                  onSelectionChanged: (selected) {
                    setState(() => _rhFactor = selected.first);
                  },
                ),
                const SizedBox(height: 24),

                // Radius preference
                Text(
                  'Alert Radius: $_radiusKm km',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'The farthest away you want to receive a matching request.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Slider(
                  value: _radiusKm.toDouble(),
                  min: 5,
                  max: 30,
                  divisions: 25,
                  label: '$_radiusKm km',
                  onChanged: (value) {
                    setState(() => _radiusKm = value.round());
                  },
                ),
                const SizedBox(height: 8),

                TextFormField(
                  controller: _cityController,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 100,
                  decoration: const InputDecoration(
                    labelText: 'City',
                    prefixIcon: Icon(Icons.location_city_outlined),
                  ),
                  validator: (value) {
                    if (normalizeCityName(value) == null) {
                      return 'Enter a valid city name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                const LpSection(
                  title: 'Matching location',
                  subtitle:
                      'Use your device location or enter coordinates from a nearby map pin. Your saved location is used to find requests within your alert radius.',
                ),
                LocationFields(
                  latitude: _latitudeController,
                  longitude: _longitudeController,
                ),
                const SizedBox(height: 24),

                // Emergency contact
                Text(
                  'Emergency Contact (optional)',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Add a contact only with their permission. You can choose whether to send them an update during a donation journey.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _emergencyNameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Contact Name',
                    prefixIcon: const Icon(Icons.person),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emergencyPhoneController,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'Contact Phone',
                    prefixText: '+91 ',
                    prefixIcon: const Icon(Icons.phone),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                if (provider.error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      provider.error!,
                      style: TextStyle(color: scheme.error),
                    ),
                  ),

                const SizedBox(height: 24),

                ElevatedButton(
                  onPressed: provider.isLoading ? null : _saveProfile,
                  child: const Text('Save Profile'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
