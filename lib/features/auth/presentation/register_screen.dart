import '../../../shared/widgets/lifepulse.dart';
import 'auth_surface.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../shared/models/enums.dart';
import '../../../shared/widgets/loading_overlay.dart';
import '../../../core/utils/phone_utils.dart';
import '../logic/auth_provider.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  UserRole? _selectedRole;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _proceed() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedRole == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please select your role')));
      return;
    }

    final authProvider = context.read<AuthProvider>();
    authProvider.setRole(_selectedRole!);

    final phone = normalizeIndianPhone(_phoneController.text);
    final success = await authProvider.sendOtp(phone);

    if (success && mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RegisterOtpScreen(
            phone: phone,
            name: _nameController.text.trim(),
            email: _emailController.text.trim().isEmpty
                ? null
                : _emailController.text.trim(),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return LoadingOverlay(
      isLoading: auth.isLoading,
      child: AuthSurface(
        back: true,
        eyebrow: 'Find your place',
        title: 'More care. More connection.',
        description:
            'Join as a donor or connect your hospital to the people ready to help.',
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Create your account',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text('First, choose how you’ll make a difference.'),
              const SizedBox(height: 24),
              AuthRoleCard(
                title: 'Blood donor',
                description: 'Be there when your community needs you.',
                icon: Icons.volunteer_activism_outlined,
                selected: _selectedRole == UserRole.donor,
                onTap: () => setState(() => _selectedRole = UserRole.donor),
              ),
              const SizedBox(height: 12),
              AuthRoleCard(
                title: 'Hospital',
                description: 'Coordinate requests and donation journeys.',
                icon: Icons.local_hospital_outlined,
                selected: _selectedRole == UserRole.hospital,
                onTap: () => setState(() => _selectedRole = UserRole.hospital),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(
                  labelText: 'Full Name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Name is required' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                decoration: const InputDecoration(
                  labelText: 'Phone Number',
                  prefixText: '+91 ',
                  prefixIcon: Icon(Icons.phone_outlined),
                ),
                validator: validateIndianPhone,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Email (optional)',
                  prefixIcon: Icon(Icons.alternate_email),
                ),
              ),
              AuthError(auth.error),
              const SizedBox(height: 24),
              LpButton(
                label: 'Continue',
                loading: auth.isLoading,
                onPressed: _proceed,
                icon: Icons.arrow_forward,
              ),
              const SizedBox(height: 16),
              const Text(
                'Hospital accounts require verification before creating blood requests.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// OTP screen for registration (stores name + email for after verification)
class RegisterOtpScreen extends StatefulWidget {
  final String phone;
  final String name;
  final String? email;

  const RegisterOtpScreen({
    super.key,
    required this.phone,
    required this.name,
    this.email,
  });

  @override
  State<RegisterOtpScreen> createState() => _RegisterOtpScreenState();
}

class _RegisterOtpScreenState extends State<RegisterOtpScreen> {
  final _otpController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _verifyAndRegister() async {
    if (!_formKey.currentState!.validate()) return;

    final authProvider = context.read<AuthProvider>();
    final success = await authProvider.verifyOtp(_otpController.text.trim());

    if (success && mounted) {
      final profileCreated = await authProvider.completeRegistration(
        widget.name,
        email: widget.email,
      );

      if (profileCreated && mounted) {
        // AuthGate will handle routing
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return LoadingOverlay(
      isLoading: auth.isLoading,
      child: AuthSurface(
        back: true,
        eyebrow: 'One small step',
        title: 'Let’s make it you.',
        description:
            'Verify your phone to continue to your donation community.',
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(
                Icons.mark_email_read_outlined,
                size: 40,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 20),
              Text(
                'Check your messages',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              const Text('Enter the 6-digit code sent to'),
              const SizedBox(height: 4),
              Text(
                widget.phone,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 28),
              TextFormField(
                controller: _otpController,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) {
                  if (!auth.isLoading) _verifyAndRegister();
                },
                textAlign: TextAlign.center,
                maxLength: 6,
                style: const TextStyle(
                  fontSize: 24,
                  letterSpacing: 8,
                  fontWeight: FontWeight.w700,
                ),
                decoration: const InputDecoration(
                  labelText: 'Verification code',
                  hintText: '000000',
                  counterText: '',
                ),
                validator: (v) => v == null || v.isEmpty
                    ? 'Enter OTP'
                    : !RegExp(r'^[0-9]{6}$').hasMatch(v)
                    ? 'OTP must be 6 digits'
                    : null,
              ),
              AuthError(auth.error),
              const SizedBox(height: 20),
              LpButton(
                label: 'Verify & Create Account',
                loading: auth.isLoading,
                onPressed: _verifyAndRegister,
                icon: Icons.arrow_forward,
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: auth.isLoading
                    ? null
                    : () async {
                        final ok = await auth.sendOtp(widget.phone);
                        if (ok && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('A new code has been sent'),
                            ),
                          );
                        }
                      },
                child: const Text('Resend OTP'),
              ),
              const Text(
                'Wrong number? Go back to change it.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
