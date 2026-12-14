import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/utils/phone_utils.dart';
import '../../../shared/models/enums.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../../donor/presentation/donor_home.dart';
import '../../hospital/presentation/hospital_home.dart';
import '../logic/demo_provider.dart';
import 'auth_surface.dart';

/// Explicit local preview mode; never substitutes for Supabase authentication.
class TemporaryPhoneLoginScreen extends StatefulWidget {
  const TemporaryPhoneLoginScreen({super.key});

  static const enabled =
      kDebugMode &&
      bool.fromEnvironment('TEMPORARY_PHONE_LOGIN', defaultValue: false);

  @override
  State<TemporaryPhoneLoginScreen> createState() =>
      _TemporaryPhoneLoginScreenState();
}

class _TemporaryPhoneLoginScreenState extends State<TemporaryPhoneLoginScreen> {
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _form = GlobalKey<FormState>();
  String? _nationalNumber;
  String? _error;
  UserRole _role = UserRole.donor;

  @override
  void dispose() {
    _phone.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _continue() async {
    if (!_form.currentState!.validate()) return;
    if (_nationalNumber == null) {
      setState(() {
        _nationalNumber = indianNationalNumber(_phone.text)!;
        _error = null;
      });
      return;
    }
    if (_code.text.trim() != _nationalNumber!.substring(0, 6)) {
      setState(
        () => _error =
            'Incorrect code. Use the first six digits of your mobile number.',
      );
      return;
    }
    final demo = context.read<DemoProvider>();
    demo.enterDemoMode(role: _role);
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _role == UserRole.donor
              ? const DonorHome()
              : const HospitalHome(),
        ),
      );
    } finally {
      demo.exitDemoMode();
      if (mounted) {
        setState(() {
          _nationalNumber = null;
          _code.clear();
          _error = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AuthSurface(
    eyebrow: 'BlooDonor · Temporary login',
    title: 'Your community starts here.',
    description: 'Local preview access while SMS login is being configured.',
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LpStatus(
            label: 'LOCAL DEMO · NO SMS',
            icon: Icons.science_outlined,
          ),
          const SizedBox(height: 20),
          Text(
            _nationalNumber == null ? 'Sign in' : 'Enter your code',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          const Text(
            'Use the first six digits of your 10-digit mobile number. For 1234567890, the code is 123456. This opens a demo without access to real accounts.',
          ),
          const SizedBox(height: 24),
          if (_nationalNumber == null) ...[
            TextFormField(
              key: const ValueKey('temporary-phone'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone Number',
                prefixText: '+91 ',
              ),
              validator: validateIndianPhone,
              onFieldSubmitted: (_) => _continue(),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<UserRole>(
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Preview role'),
              items: const [
                DropdownMenuItem(value: UserRole.donor, child: Text('Donor')),
                DropdownMenuItem(
                  value: UserRole.hospital,
                  child: Text('Hospital'),
                ),
              ],
              onChanged: (role) => setState(() => _role = role!),
            ),
          ] else ...[
            Text('+91$_nationalNumber'),
            const SizedBox(height: 16),
            TextFormField(
              key: const ValueKey('temporary-code'),
              controller: _code,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'Verification code',
                counterText: '',
              ),
              validator: (value) => RegExp(r'^[0-9]{6}$').hasMatch(value ?? '')
                  ? null
                  : 'Enter a 6-digit code',
              onFieldSubmitted: (_) => _continue(),
            ),
          ],
          AuthError(_error),
          const SizedBox(height: 20),
          LpButton(
            label: _nationalNumber == null ? 'Continue' : 'Verify',
            onPressed: _continue,
          ),
          if (_nationalNumber != null)
            TextButton(
              onPressed: () => setState(() {
                _nationalNumber = null;
                _code.clear();
                _error = null;
              }),
              child: const Text('Change number'),
            ),
        ],
      ),
    ),
  );
}
