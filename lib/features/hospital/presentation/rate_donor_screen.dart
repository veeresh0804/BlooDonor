import '../../../shared/widgets/lifepulse.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../config/theme/app_theme.dart';
import '../logic/hospital_provider.dart';

class RateDonorScreen extends StatefulWidget {
  final String donorId;
  final String donorName;
  final String requestId;

  const RateDonorScreen({
    super.key,
    required this.donorId,
    required this.donorName,
    required this.requestId,
  });

  @override
  State<RateDonorScreen> createState() => _RateDonorScreenState();
}

class _RateDonorScreenState extends State<RateDonorScreen> {
  int _stars = 5;
  bool _punctual = false;
  bool _professional = false;
  bool _helpful = false;
  bool _isSubmitting = false;
  final _commentController = TextEditingController();

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Rate Donor')),
      body: LifePulsePage(
        maxWidth: 760,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const LpHeader(
              eyebrow: 'Donor experience',
              title: 'Recognise their contribution.',
              subtitle:
                  'Share respectful feedback about this completed donation.',
            ),
            // Donor header
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.primary, AppColors.primaryDark],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.volunteer_activism,
                    size: 48,
                    color: Colors.white,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    widget.donorName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Thank you for donating!',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Star rating
            Text(
              'Overall Rating',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              children: List.generate(5, (index) {
                return Semantics(
                  label: 'Rate ${index + 1} out of 5',
                  selected: _stars == index + 1,
                  child: IconButton(
                    onPressed: _isSubmitting
                        ? null
                        : () => setState(() => _stars = index + 1),
                    iconSize: 32,
                    focusColor: scheme.primary.withValues(alpha: .22),
                    icon: Icon(
                      index < _stars ? Icons.star : Icons.star_border,
                      color: AppStatusColors.foreground(
                        scheme,
                        AppColors.urgent,
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 24),

            // Quick tags
            Text(
              'Quick Feedback',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _FeedbackChip(
                  label: '⏰ Punctual',
                  selected: _punctual,
                  onTap: () => setState(() => _punctual = !_punctual),
                ),
                _FeedbackChip(
                  label: '👔 Professional',
                  selected: _professional,
                  onTap: () => setState(() => _professional = !_professional),
                ),
                _FeedbackChip(
                  label: '🤝 Helpful',
                  selected: _helpful,
                  onTap: () => setState(() => _helpful = !_helpful),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Optional comment
            Text(
              'Additional Comments (Optional)',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _commentController,
              maxLines: 3,
              maxLength: 1000,
              decoration: InputDecoration(
                hintText: 'Feedback about the donation experience',
                helperText: 'Avoid patient, medical and contact information.',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 32),

            ElevatedButton(
              onPressed: _isSubmitting ? null : _submitRating,
              style: ElevatedButton.styleFrom(
                backgroundColor: scheme.secondary,
                foregroundColor: scheme.onSecondary,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: _isSubmitting
                  ? SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.onSecondary,
                      ),
                    )
                  : const Text(
                      'Submit Rating',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: _isSubmitting ? null : () => Navigator.pop(context),
              child: Text(
                'Skip',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitRating() async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    final comment = _commentController.text.trim();
    final result = await context.read<HospitalProvider>().submitRating(
      requestId: widget.requestId,
      donorId: widget.donorId,
      stars: _stars,
      punctual: _punctual,
      professional: _professional,
      helpful: _helpful,
      comment: comment.isEmpty ? null : comment,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    final messenger = ScaffoldMessenger.of(context);
    if (result != HospitalRatingResult.failed) Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(switch (result) {
          HospitalRatingResult.saved => 'Rating submitted. Thank you.',
          HospitalRatingResult.alreadyRated =>
            'This donation already has a rating.',
          HospitalRatingResult.failed =>
            'Could not confirm the rating was saved.',
        }),
      ),
    );
  }
}

class _FeedbackChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FeedbackChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LpChoiceSurface(
      selected: selected,
      accent: AppColors.eligible,
      onTap: onTap,
      child: Center(
        widthFactor: 1,
        child: Text(
          label,
          style: TextStyle(
            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            color: selected
                ? AppStatusColors.foreground(scheme, AppColors.eligible)
                : scheme.onSurface,
          ),
        ),
      ),
    );
  }
}
