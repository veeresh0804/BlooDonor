import '../../../shared/widgets/lifepulse.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../config/theme/app_theme.dart';
import '../../../config/constants/app_constants.dart';
import '../../../shared/models/enums.dart';
import '../../../shared/widgets/loading_overlay.dart';
import '../logic/hospital_provider.dart';
import 'hospital_profile_setup.dart';

class CreateRequestScreen extends StatefulWidget {
  const CreateRequestScreen({super.key});

  @override
  State<CreateRequestScreen> createState() => _CreateRequestScreenState();
}

class _CreateRequestScreenState extends State<CreateRequestScreen> {
  final _storyController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _unitsController = TextEditingController(text: '1');
  final _formKey = GlobalKey<FormState>();

  BloodGroup _bloodGroup = BloodGroup.o;
  RhFactor _rhFactor = RhFactor.positive;
  Urgency _urgency = Urgency.urgent;

  @override
  void dispose() {
    _storyController.dispose();
    _descriptionController.dispose();
    _unitsController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final provider = context.read<HospitalProvider>();
    final success = await provider.createRequest(
      bloodGroup: _bloodGroup,
      rhFactor: _rhFactor,
      units: int.parse(_unitsController.text.trim()),
      urgency: _urgency,
      patientStory: _storyController.text.trim().isEmpty
          ? null
          : _storyController.text.trim(),
      description: _descriptionController.text.trim().isEmpty
          ? null
          : _descriptionController.text.trim(),
    );

    if (success && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Request saved. Follow donor responses in your tracker.',
          ),
          backgroundColor: AppColors.eligible,
        ),
      );
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<HospitalProvider>();
    final scheme = Theme.of(context).colorScheme;
    final hospital = provider.profile;
    final latitude = hospital?.lat;
    final longitude = hospital?.lng;
    final locationReady =
        hospital?.matchingLocationConfirmed == true &&
        latitude != null &&
        longitude != null &&
        latitude.isFinite &&
        longitude.isFinite &&
        latitude.abs() <= 90 &&
        longitude.abs() <= 180;

    return LoadingOverlay(
      isLoading: provider.isLoading,
      child: Scaffold(
        appBar: AppBar(title: const Text('New Blood Request')),
        body: LifePulsePage(
          maxWidth: 760,
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LpHeader(
                  eyebrow: 'Request composer',
                  title: 'Bring the right donors closer.',
                  subtitle:
                      'Choose the recipient blood group and urgency. Notifications are sent only after the server accepts your request.',
                ),
                if (hospital != null && !locationReady) ...[
                  const LpSection(
                    title: 'Set your hospital location first',
                    subtitle:
                        'Donor matching uses the coordinates saved on your hospital profile.',
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.edit_location_alt_outlined),
                    label: const Text('Add hospital location'),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) =>
                            HospitalProfileSetup(initialProfile: hospital),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
                // Blood group selection
                Text(
                  'Blood Group Needed',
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
                    ButtonSegment(value: RhFactor.positive, label: Text('+')),
                    ButtonSegment(value: RhFactor.negative, label: Text('-')),
                  ],
                  selected: {_rhFactor},
                  onSelectionChanged: (selected) {
                    setState(() => _rhFactor = selected.first);
                  },
                ),
                const SizedBox(height: 16),

                // Units
                TextFormField(
                  controller: _unitsController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Units Needed',
                    prefixIcon: const Icon(Icons.water_drop),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) return 'Required';
                    final n = int.tryParse(value);
                    if (n == null || n < 1 || n > 100) {
                      return 'Enter 1 to 100 units';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Urgency
                Text(
                  'Urgency Level',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<Urgency>(
                  segments: const [
                    ButtonSegment(
                      value: Urgency.critical,
                      label: Text('Critical'),
                      icon: Icon(Icons.warning, size: 18),
                    ),
                    ButtonSegment(
                      value: Urgency.urgent,
                      label: Text('Urgent'),
                      icon: Icon(Icons.priority_high, size: 18),
                    ),
                    ButtonSegment(
                      value: Urgency.normal,
                      label: Text('Normal'),
                      icon: Icon(Icons.info_outline, size: 18),
                    ),
                  ],
                  selected: {_urgency},
                  onSelectionChanged: (selected) {
                    setState(() => _urgency = selected.first);
                  },
                ),
                const SizedBox(height: 24),

                // Patient story
                Text(
                  "Patient context (optional)",
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Share only consented, essential context. Do not include patient names or contact details.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _storyController,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText:
                        'e.g., "A 7-year-old boy needs O+ for emergency surgery tonight. Please help."',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Additional description
                TextFormField(
                  controller: _descriptionController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: 'Additional Details (optional)',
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
                  onPressed: provider.isLoading || !locationReady
                      ? null
                      : _submit,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  child: const Text(
                    'Create blood request',
                    style: TextStyle(fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
