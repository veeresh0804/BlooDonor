import '../../../shared/widgets/lifepulse.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/utils/city_name.dart';
import '../../../config/theme/app_theme.dart';
import '../../../shared/models/hospital_profile.dart';
import '../../../shared/widgets/loading_overlay.dart';
import '../../../shared/widgets/location_fields.dart';
import '../../emergency_contact/presentation/emergency_contact_consent_screen.dart';
import '../logic/hospital_provider.dart';

class HospitalProfileSetup extends StatefulWidget {
  const HospitalProfileSetup({super.key, this.initialProfile});

  final HospitalProfile? initialProfile;

  @override
  State<HospitalProfileSetup> createState() => _HospitalProfileSetupState();
}

class _HospitalProfileSetupState extends State<HospitalProfileSetup> {
  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final _cityController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  final _latController = TextEditingController();
  final _lngController = TextEditingController();

  @override
  void initState() {
    super.initState();
    final profile = widget.initialProfile;
    if (profile == null) return;
    _nameController.text = profile.hospitalName;
    _addressController.text = profile.address;
    _cityController.text = profile.city;
    _latController.text = profile.lat?.toString() ?? '';
    _lngController.text = profile.lng?.toString() ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _addressController.dispose();
    _cityController.dispose();
    _latController.dispose();
    _lngController.dispose();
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

    final provider = context.read<HospitalProvider>();
    final verified = widget.initialProfile?.verified ?? false;
    final success = await provider.saveProfile(
      userId: userId,
      hospitalName: verified
          ? widget.initialProfile!.hospitalName
          : _nameController.text.trim(),
      address: verified
          ? widget.initialProfile!.address
          : _addressController.text.trim(),
      city: verified
          ? widget.initialProfile!.city
          : _cityController.text.trim(),
      lat: double.parse(_latController.text.trim()),
      lng: double.parse(_lngController.text.trim()),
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
    final provider = context.watch<HospitalProvider>();
    final scheme = Theme.of(context).colorScheme;
    final information = AppStatusColors.foreground(scheme, AppColors.normal);
    final verified = widget.initialProfile?.verified ?? false;

    return LoadingOverlay(
      isLoading: provider.isLoading,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Hospital Profile'),
          actions: const [EmergencyContactConsentAction()],
        ),
        body: LifePulsePage(
          maxWidth: 760,
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.initialProfile == null)
                  const LpHeader(
                    eyebrow: 'Hospital onboarding',
                    title: 'Start with a trusted identity.',
                    subtitle:
                        'Create your hospital profile. Verification is required before requesting blood.',
                  ),
                Icon(Icons.local_hospital, size: 64, color: scheme.primary),
                const SizedBox(height: 16),
                Text(
                  widget.initialProfile == null
                      ? 'Set up your hospital profile'
                      : 'Update your hospital profile',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'This information will be shown to donors when they receive your blood requests.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 32),

                if (verified) ...[
                  const Text(
                    'Contact a reviewer before changing your verified hospital name or address. '
                    'You can update the map pin below.',
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _nameController,
                  readOnly: verified,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Hospital Name',
                    prefixIcon: const Icon(Icons.local_hospital),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Hospital name is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _addressController,
                  readOnly: verified,
                  maxLines: 2,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Address',
                    prefixIcon: const Icon(Icons.location_on),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Address is required';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                TextFormField(
                  controller: _cityController,
                  readOnly: verified,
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
                  title: 'Hospital location',
                  subtitle:
                      'Use your device location if you are at the hospital, or enter coordinates from its map pin. Future requests will use this location.',
                ),
                LocationFields(
                  latitude: _latController,
                  longitude: _lngController,
                  devicePrecision: 6,
                ),
                const SizedBox(height: 16),
                // Location info
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.normal.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.normal.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline, color: information),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Verify these coordinates against your hospital address before saving.',
                          style: TextStyle(color: information),
                        ),
                      ),
                    ],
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
