import '../../../shared/widgets/lifepulse.dart';
import 'auth_surface.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../shared/widgets/loading_overlay.dart';
import '../logic/auth_provider.dart';

class OtpScreen extends StatefulWidget {
  final String phone;

  const OtpScreen({super.key, required this.phone});

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final _otpController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _verifyOtp() async {
    if (!_formKey.currentState!.validate()) return;

    final authProvider = context.read<AuthProvider>();
    final success = await authProvider.verifyOtp(_otpController.text.trim());

    if (success && mounted) {
      // AuthGate decides what to show next: the role's home, or the
      // "finish setting up" screen if this account has no profile yet.
      Navigator.of(context).popUntil((route) => route.isFirst);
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
                  if (!auth.isLoading) _verifyOtp();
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
                label: 'Verify',
                loading: auth.isLoading,
                onPressed: _verifyOtp,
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
