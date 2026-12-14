import '../../../shared/widgets/lifepulse.dart';
import 'auth_surface.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../shared/models/enums.dart';
import '../../../shared/widgets/loading_overlay.dart';
import '../logic/auth_provider.dart';

/// For users who are signed in (OTP verified) but have no `users` row, e.g.
/// they tapped Login instead of Register. Previously they were sent back to
/// the login screen in a loop.
class CompleteProfileScreen extends StatefulWidget {
  final VoidCallback onCompleted;

  const CompleteProfileScreen({super.key, required this.onCompleted});

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  UserRole? _role;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_role == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please select your role')));
      return;
    }

    final email = _emailController.text.trim();
    final ok = await context.read<AuthProvider>().completeProfileForCurrentUser(
      name: _nameController.text.trim(),
      role: _role!,
      email: email.isEmpty ? null : email,
    );
    if (ok && mounted) widget.onCompleted();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return LoadingOverlay(
      isLoading: auth.isLoading,
      child: AuthSurface(
        eyebrow: 'Your next chapter',
        title: 'Make yourself at home.',
        description:
            'Your phone is verified. Add a few details so we can guide you to the right place.',
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const LpStatus(
                label: 'Phone verified',
                icon: Icons.check_circle_outline,
              ),
              const SizedBox(height: 20),
              Text(
                'Finish setting up',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Name is required' : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email (optional)',
                  prefixIcon: Icon(Icons.alternate_email),
                ),
              ),
              const SizedBox(height: 24),
              const Text('How would you like to join?'),
              const SizedBox(height: 12),
              AuthRoleCard(
                title: 'Blood donor',
                description: 'Support people near you.',
                icon: Icons.volunteer_activism_outlined,
                selected: _role == UserRole.donor,
                onTap: () => setState(() => _role = UserRole.donor),
              ),
              const SizedBox(height: 12),
              AuthRoleCard(
                title: 'Hospital',
                description: 'Coordinate lifesaving requests.',
                icon: Icons.local_hospital_outlined,
                selected: _role == UserRole.hospital,
                onTap: () => setState(() => _role = UserRole.hospital),
              ),
              AuthError(auth.error),
              const SizedBox(height: 24),
              LpButton(
                label: 'Continue',
                loading: auth.isLoading,
                onPressed: _submit,
                icon: Icons.arrow_forward,
              ),
              TextButton(
                onPressed: auth.isLoading
                    ? null
                    : () => context.read<AuthProvider>().signOut(),
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
