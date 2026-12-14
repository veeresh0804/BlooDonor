import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/link.dart';
import '../../../config/theme/app_theme.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../../../shared/models/enums.dart';
import '../data/certificate_print_stub.dart'
    if (dart.library.js_interop) '../data/certificate_print_web.dart';

class CertificateScreen extends StatefulWidget {
  final String? certificateId;
  final String? donorName;
  final String bloodGroup;
  final String hospitalName;
  final String city;
  final DateTime? donatedAt;
  final DonationType? donationType;

  const CertificateScreen({
    super.key,
    this.certificateId,
    this.donorName,
    required this.bloodGroup,
    required this.hospitalName,
    required this.city,
    required this.donatedAt,
    required this.donationType,
  });

  @override
  State<CertificateScreen> createState() => _CertificateScreenState();
}

class _CertificateScreenState extends State<CertificateScreen> {
  Uri? _download;
  bool _printView = false;
  Timer? _linkExpiry;
  bool _preparing = false;
  String? _downloadError;

  @override
  void dispose() {
    _linkExpiry?.cancel();
    if (_download case final url?) releaseCertificatePrintUrl(url);
    super.dispose();
  }

  Future<void> _prepareExport({bool printView = false}) async {
    final id = widget.certificateId;
    if (id == null || _preparing) return;
    _linkExpiry?.cancel();
    if (_download case final url?) releaseCertificatePrintUrl(url);
    setState(() {
      _preparing = true;
      _download = null;
      _downloadError = null;
    });
    try {
      final client = Supabase.instance.client;
      final session = client.auth.currentSession;
      final userId = session?.user.id;
      if (userId == null) throw StateError('Sign-in required');
      final response = await client.functions.invoke(
        'generate-certificate',
        body: {'certificate_id': id, 'format': printView ? 'print' : 'pdf'},
      );
      final data = response.data;
      if (!mounted || client.auth.currentSession != session) return;
      if (data is! Map) throw const FormatException('Invalid export response');
      final Uri download;
      if (printView) {
        final record = data['record'];
        if (record is! Map || record['certificateId'] != id) {
          throw const FormatException('Invalid certificate record');
        }
        download = certificatePrintUrl(record);
      } else {
        final path = '$userId/$id.pdf';
        if (data['path'] != path) throw StateError('Missing certificate path');
        final signed = Uri.parse(
          await client.storage
              .from('donation-certificate-pdfs')
              .createSignedUrl(path, 60),
        );
        if (!mounted || client.auth.currentSession != session) return;
        download = signed.replace(
          queryParameters: {
            ...signed.queryParameters,
            'download': 'BlooDonor-certificate.pdf',
          },
        );
      }
      setState(() {
        _download = download;
        _printView = printView;
      });
      _linkExpiry = Timer(const Duration(seconds: 55), () {
        releaseCertificatePrintUrl(download);
        if (mounted) setState(() => _download = null);
      });
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _downloadError = 'Could not prepare the certificate. Try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _preparing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final date = widget.donatedAt;
    final type = widget.donationType;
    final download = _download;
    return Scaffold(
      appBar: AppBar(title: const Text('Certificate')),
      body: LifePulsePage(
        maxWidth: 760,
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            LpHeader(
              eyebrow: 'A MOMENT OF GRATITUDE',
              title: 'Thank you for giving.',
              subtitle: widget.certificateId == null
                  ? 'A personal keepsake for your recorded donation.'
                  : 'Download a private copy of your recorded donation.',
            ),
            if (widget.certificateId != null) ...[
              const SizedBox(height: 16),
              if (download == null)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    LpButton(
                      label: _preparing ? 'Preparing…' : 'Prepare PDF',
                      icon: Icons.picture_as_pdf_outlined,
                      onPressed: _preparing ? null : _prepareExport,
                    ),
                    if (kIsWeb)
                      LpButton(
                        label: 'Prepare print view',
                        secondary: true,
                        icon: Icons.print_outlined,
                        onPressed: _preparing
                            ? null
                            : () => _prepareExport(printView: true),
                      ),
                  ],
                )
              else
                Link(
                  uri: download,
                  target: LinkTarget.blank,
                  builder: (context, followLink) => LpButton(
                    label: _printView ? 'Open print view' : 'Download PDF',
                    icon: _printView
                        ? Icons.print_outlined
                        : Icons.download_outlined,
                    onPressed: followLink,
                  ),
                ),
              if (_downloadError case final message?)
                Text(message, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 24),
            // Certificate card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.primary, AppColors.primaryDark],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.3),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Header
                  const Icon(Icons.bloodtype, size: 48, color: Colors.white),
                  const SizedBox(height: 8),
                  const Text(
                    'BLOOD DONATION CERTIFICATE',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Donor name
                  if (widget.donorName case final name?)
                    Text(
                      name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  const SizedBox(height: 8),

                  // Blood group badge
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white),
                    ),
                    child: Text(
                      widget.bloodGroup,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Certificate body
                  Text(
                    'In recognition of a recorded blood donation.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 16,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Details
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        _CertificateRow(
                          label: 'Hospital',
                          value: widget.hospitalName,
                        ),
                        const Divider(color: Colors.white24),
                        _CertificateRow(label: 'City', value: widget.city),
                        const Divider(color: Colors.white24),
                        _CertificateRow(
                          label: 'Date',
                          value: date == null
                              ? 'Not recorded'
                              : DateFormat('MMMM d, yyyy').format(date),
                        ),
                        const Divider(color: Colors.white24),
                        _CertificateRow(
                          label: 'Donation Type',
                          value: type == null
                              ? 'Not recorded'
                              : _donationTypeLabel(type),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Footer
                  Text(
                    'Thank you for being a hero.',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.7),
                      fontStyle: FontStyle.italic,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Stats
            Row(
              children: [
                Expanded(
                  child: _StatBox(
                    icon: Icons.favorite,
                    label: 'Donation date',
                    value: date == null
                        ? 'Not recorded'
                        : DateFormat('dd MMM').format(date),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _StatBox(
                    icon: Icons.bloodtype,
                    label: 'Request blood group',
                    value: widget.bloodGroup,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _donationTypeLabel(DonationType type) {
    return switch (type) {
      DonationType.whole_blood => 'Whole Blood',
      DonationType.platelets => 'Platelets',
      DonationType.plasma => 'Plasma',
      DonationType.double_red_cells => 'Double Red Cells',
    };
  }
}

class _CertificateRow extends StatelessWidget {
  final String label;
  final String value;

  const _CertificateRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 13,
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _StatBox({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(icon, color: scheme.primary, size: 32),
          const SizedBox(height: 8),
          Text(
            value,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          Text(
            label,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
