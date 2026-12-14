import 'package:flutter/material.dart';
import '../../../shared/widgets/appearance_action.dart';
import '../../../shared/models/blood_request.dart';
import '../../../shared/models/enums.dart';
import '../../../shared/widgets/blood_group_badge.dart';
import '../../../shared/widgets/lifepulse.dart';
import '../../../shared/widgets/request_card.dart';

/// Browsable local workspace. Never uses authentication or backend services.
class DemoPortal extends StatefulWidget {
  const DemoPortal({super.key, required this.hospital});
  final bool hospital;

  @override
  State<DemoPortal> createState() => _DemoPortalState();
}

class _DemoPortalState extends State<DemoPortal> {
  late final _session = _PreviewSession(hospital: widget.hospital);
  int _tab = 0;

  @override
  void dispose() {
    _session.dispose();
    super.dispose();
  }

  void _open(String feature, {BloodRequest? request}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _FeaturePreview(
          feature: feature,
          session: _session,
          hospital: widget.hospital,
          request: request,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final labels = [
      'Overview',
      'Requests',
      widget.hospital ? 'Insights' : 'Journey',
      'Features',
      'Profile',
    ];
    const icons = [
      Icons.dashboard_outlined,
      Icons.bloodtype_outlined,
      Icons.timeline,
      Icons.grid_view_outlined,
      Icons.person_outline,
    ];
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      appBar: AppBar(
        title: const Text('BlooDonor · Demo'),
        actions: [
          const AppearanceAction(),
          IconButton(
            tooltip: 'Notifications',
            onPressed: () => _open('Notifications'),
            icon: const Icon(Icons.notifications_outlined),
          ),
          IconButton(
            tooltip: 'Exit preview',
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (wide)
            NavigationRail(
              extended: true,
              selectedIndex: _tab,
              onDestinationSelected: (value) => setState(() => _tab = value),
              leading: Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  widget.hospital ? 'HOSPITAL PORTAL' : 'DONOR PORTAL',
                ),
              ),
              destinations: [
                for (var i = 0; i < labels.length; i++)
                  NavigationRailDestination(
                    icon: Icon(icons[i]),
                    label: Text(labels[i]),
                  ),
              ],
            ),
          Expanded(
            child: ListenableBuilder(
              listenable: _session,
              builder: (context, _) => LifePulsePage(
                key: ValueKey(_tab),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _PreviewNotice(),
                    const SizedBox(height: 24),
                    if (_tab == 0)
                      ..._overview(context)
                    else if (_tab == 1)
                      ..._requests()
                    else if (_tab == 2 && widget.hospital)
                      ..._insights()
                    else if (_tab == 2) ...[
                      const LpHeader(
                        eyebrow: 'Your journey',
                        title: 'Every step, supported.',
                      ),
                      _JourneyPreview(session: _session),
                    ] else if (_tab == 3) ...[
                      const LpHeader(
                        eyebrow: 'Portal tools',
                        title: 'All your features.',
                        subtitle: 'Choose a tool to explore.',
                      ),
                      _tools,
                    ] else
                      ..._profile(),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (value) => setState(() => _tab = value),
              destinations: [
                for (var i = 0; i < labels.length; i++)
                  NavigationDestination(icon: Icon(icons[i]), label: labels[i]),
              ],
            ),
    );
  }

  List<Widget> _overview(BuildContext context) => [
    LpHeader(
      eyebrow: widget.hospital ? 'Hospital workspace' : 'Your donor space',
      title: widget.hospital
          ? 'Coordinate care.\nMake every response count.'
          : 'A little of you.\nA world of possibility.',
      subtitle: widget.hospital
          ? 'Explore requests, donor tracking and hospital tools.'
          : 'Explore requests, your donation journey and your profile.',
    ),
    if (widget.hospital) ...[
      LpCard(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.local_hospital_outlined),
          title: Text(_session.name),
          subtitle: const Text('Sample hospital · Hyderabad'),
          trailing: const Icon(Icons.science_outlined),
        ),
      ),
      const SizedBox(height: 16),
      LpButton(
        label: 'Create request',
        icon: Icons.add,
        onPressed: () => _open('Create request'),
      ),
      const SizedBox(height: 16),
      _metrics([
        (
          '${_session.requests.where((r) => r.status == RequestStatus.active).length}',
          'Sample active requests',
        ),
        (
          '${_session.requests.fold<int>(0, (n, r) => n + r.unitsFulfilled)}',
          'Sample units fulfilled',
        ),
      ]),
    ] else ...[
      LpCard(
        color: Theme.of(context).colorScheme.primaryContainer,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('SAMPLE DONOR · HYDERABAD'),
            const SizedBox(height: 12),
            const BloodGroupBadge(bloodGroup: 'O+', size: 80),
            const SizedBox(height: 16),
            Text(_session.name, style: Theme.of(context).textTheme.titleLarge),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Available for requests'),
              subtitle: const Text(
                'Preview preference · saved for this session',
              ),
              value: _session.available,
              onChanged: (value) =>
                  _session.update(() => _session.available = value),
            ),
          ],
        ),
      ),
    ],
    const LpSection(
      title: 'Explore your features',
      subtitle: 'Open any tool below. Changes stay in this preview.',
    ),
    _tools,
    const LpSection(title: 'Sample blood requests'),
    ..._session.requests
        .take(2)
        .map(
          (r) => RequestCard(
            request: r,
            onTap: () => _open('Request details', request: r),
          ),
        ),
  ];

  Widget get _tools => _FeatureGrid(
    features: widget.hospital
        ? const [
            ('Request tracker', Icons.route_outlined),
            ('Lead management', Icons.people_outline),
            ('Donation confirmation', Icons.task_alt),
            ('Ratings', Icons.star_outline),
            ('Analytics', Icons.insights),
            ('Hospital profile', Icons.local_hospital_outlined),
          ]
        : const [
            ('My journey', Icons.route_outlined),
            ('Donation history', Icons.history),
            ('Community SOS', Icons.campaign_outlined),
            ('Emergency card', Icons.badge_outlined),
            ('Health check', Icons.health_and_safety_outlined),
            ('Achievements', Icons.workspace_premium_outlined),
            ('Certificates', Icons.description_outlined),
            ('Cooldown information', Icons.hourglass_top),
          ],
    onOpen: _open,
  );

  List<Widget> _requests() => [
    const LpHeader(
      eyebrow: 'Blood requests',
      title: 'A clear view of who needs help.',
      subtitle: 'Sample requests for exploring the portal.',
    ),
    if (widget.hospital)
      LpButton(
        label: 'Create request',
        icon: Icons.add,
        onPressed: () => _open('Create request'),
      ),
    ..._session.requests.map(
      (r) => RequestCard(
        request: r,
        onTap: () => _open('Request details', request: r),
      ),
    ),
  ];

  List<Widget> _insights() => [
    const LpHeader(
      eyebrow: 'Sample insights',
      title: 'Understand your request activity.',
    ),
    _metrics([
      ('${_session.requests.length}', 'Sample requests'),
      (
        '${_session.requests.fold<int>(0, (n, r) => n + r.units)}',
        'Sample units requested',
      ),
    ]),
    const LpSection(title: 'Demand by blood group'),
    for (final r in _session.requests)
      LpCard(
        child: ListTile(
          title: Text(r.bloodGroupLabel),
          subtitle: Text(
            '${r.units} units requested · ${r.unitsFulfilled} fulfilled',
          ),
        ),
      ),
    const SizedBox(height: 16),
    LpButton(label: 'Open analytics', onPressed: () => _open('Analytics')),
  ];

  List<Widget> _profile() => [
    LpHeader(
      eyebrow: 'Your profile',
      title: widget.hospital
          ? 'Your hospital workspace.'
          : 'Care starts with you.',
    ),
    LpCard(
      child: ListTile(
        leading: Icon(
          widget.hospital
              ? Icons.local_hospital_outlined
              : Icons.person_outline,
        ),
        title: Text(_session.name),
        subtitle: const Text('Sample profile · Hyderabad'),
      ),
    ),
    const SizedBox(height: 20),
    _FeatureGrid(
      features: [
        (
          widget.hospital ? 'Hospital profile' : 'Edit profile',
          Icons.edit_outlined,
        ),
        ('Notifications', Icons.notifications_outlined),
        ('Settings', Icons.settings_outlined),
        if (!widget.hospital) ('Donation history', Icons.history),
        if (!widget.hospital) ('Certificates', Icons.description_outlined),
      ],
      onOpen: _open,
    ),
  ];
}

Widget _metrics(List<(String, String)> values) => LayoutBuilder(
  builder: (context, constraints) => Wrap(
    spacing: 16,
    runSpacing: 16,
    children: [
      for (final (value, label) in values)
        SizedBox(
          width: constraints.maxWidth < 420
              ? constraints.maxWidth
              : (constraints.maxWidth - 16) / 2,
          child: LpMetric(value: value, label: label),
        ),
    ],
  ),
);

class _PreviewNotice extends StatelessWidget {
  const _PreviewNotice();
  @override
  Widget build(BuildContext context) => const LpCard(
    padding: EdgeInsets.all(16),
    child: Text(
      'DEMO PREVIEW · Sample data. No requests or notifications are sent. Changes reset when you leave the portal.',
    ),
  );
}

class _FeatureGrid extends StatelessWidget {
  const _FeatureGrid({required this.features, required this.onOpen});
  final List<(String, IconData)> features;
  final void Function(String) onOpen;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 700
          ? 3
          : constraints.maxWidth >= 400
          ? 2
          : 1;
      final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final (name, icon) in features)
            SizedBox(
              width: width,
              child: Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => onOpen(name),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Icon(
                          icon,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            name,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                        const Icon(Icons.chevron_right, size: 18),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _PreviewSession extends ChangeNotifier {
  _PreviewSession({required bool hospital})
    : name = hospital ? 'Example City Hospital' : 'Alex · Sample profile';
  String name;
  bool available = true;
  bool quiet = false;
  int journey = 0;
  final leads = <String>[];
  final requests = <BloodRequest>[
    BloodRequest(
      id: 'preview-1',
      hospitalId: 'preview-hospital',
      bloodGroup: BloodGroup.o,
      rhFactor: RhFactor.positive,
      units: 3,
      unitsFulfilled: 1,
      urgency: Urgency.urgent,
      donorsNotified: 6,
      createdAt: DateTime.now().subtract(const Duration(minutes: 35)),
    ),
    BloodRequest(
      id: 'preview-2',
      hospitalId: 'preview-hospital',
      bloodGroup: BloodGroup.a,
      rhFactor: RhFactor.negative,
      units: 2,
      urgency: Urgency.normal,
      donorsNotified: 4,
      createdAt: DateTime.now().subtract(const Duration(hours: 2)),
    ),
  ];
  void update(VoidCallback change) {
    change();
    notifyListeners();
  }
}

class _FeaturePreview extends StatelessWidget {
  const _FeaturePreview({
    required this.feature,
    required this.session,
    required this.hospital,
    this.request,
  });
  final String feature;
  final _PreviewSession session;
  final bool hospital;
  final BloodRequest? request;

  void _open(BuildContext context, String name) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => _FeaturePreview(
        feature: name,
        session: session,
        hospital: hospital,
        request: request,
      ),
    ),
  );
  void _notice(BuildContext context, String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(feature)),
    body: ListenableBuilder(
      listenable: session,
      builder: (context, _) => LifePulsePage(
        maxWidth: 850,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _PreviewNotice(),
            const SizedBox(height: 24),
            LpHeader(
              eyebrow: hospital ? 'Hospital tools' : 'Donor tools',
              title: feature,
            ),
            ..._content(context),
          ],
        ),
      ),
    ),
  );

  List<Widget> _content(BuildContext context) {
    final r = request ?? session.requests.first;
    switch (feature) {
      case 'My journey':
      case 'Request tracker':
        return [
          _JourneyPreview(session: session),
          if (hospital)
            const LpCard(
              child: ListTile(
                title: Text('Sample donor · O+'),
                subtitle: Text('Response timeline preview · no live tracking'),
              ),
            ),
          if (hospital)
            LpButton(
              label: 'Open donation confirmation',
              onPressed: () => _open(context, 'Donation confirmation'),
            ),
        ];
      case 'Request details':
      case 'Emergency card':
        return [
          LpCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                BloodGroupBadge(bloodGroup: r.bloodGroupLabel, size: 80),
                const SizedBox(height: 20),
                Text(
                  'Example City Hospital',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text('${r.city} · Sample request'),
                const SizedBox(height: 16),
                Text(
                  '${r.units} units required · ${r.units - r.unitsFulfilled} remaining',
                ),
                const SizedBox(height: 12),
                LpStatus(label: r.urgency.name.toUpperCase()),
              ],
            ),
          ),
          const SizedBox(height: 20),
          LpButton(
            label: hospital
                ? 'View donor responses'
                : 'Try accepting in preview',
            onPressed: () {
              if (!hospital) session.update(() => session.journey = 1);
              _open(context, hospital ? 'Request tracker' : 'My journey');
            },
          ),
          const SizedBox(height: 12),
          LpButton(
            label: hospital ? 'Manage leads' : 'Community SOS',
            secondary: true,
            onPressed: () =>
                _open(context, hospital ? 'Lead management' : 'Community SOS'),
          ),
        ];
      case 'Create request':
        return [_PreviewForm(session: session, kind: 'request')];
      case 'Community SOS':
        return [_PreviewForm(session: session, kind: 'lead')];
      case 'Edit profile':
      case 'Hospital profile':
        return [_PreviewForm(session: session, kind: 'profile')];
      case 'Lead management':
        return [
          if (session.leads.isEmpty)
            const LpEmptyState(
              icon: Icons.people_outline,
              title: 'No local referrals yet',
              message: 'Add a sample referral to explore the lead list.',
            ),
          for (final name in session.leads)
            LpCard(
              child: ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(name),
                subtitle: const Text('Sample referral · awaiting contact'),
              ),
            ),
          const SizedBox(height: 16),
          LpButton(
            label: 'Add sample referral',
            onPressed: () => _open(context, 'Community SOS'),
          ),
        ];
      case 'Donation history':
        return const [
          LpCard(
            child: ListTile(
              leading: Icon(Icons.bloodtype_outlined),
              title: Text('Sample whole blood donation'),
              subtitle: Text('Example City Hospital · illustrative history'),
            ),
          ),
          SizedBox(height: 16),
          Text('This example is not a verified donation record.'),
        ];
      case 'Achievements':
        return const [
          LpMetric(
            value: '100',
            label: 'Illustrative recognition points',
            icon: Icons.workspace_premium_outlined,
          ),
          LpCard(
            child: ListTile(
              title: Text('First step'),
              subtitle: Text('Sample badge · first donation milestone'),
            ),
          ),
          Text('Points and badges shown here belong to the preview only.'),
        ];
      case 'Certificates':
        return const [
          LpCard(
            child: ListTile(
              leading: Icon(Icons.description_outlined),
              title: Text('Donation certificate'),
              subtitle: Text(
                'A verified donation and private certificate generation are required. Export is not available in this preview.',
              ),
            ),
          ),
        ];
      case 'Cooldown information':
        return const [
          LpCard(
            child: Text(
              'Your real profile shows the cooldown recorded after a confirmed donation. This sample session has no clinical eligibility record. Cooldown overrides require clinical authorization; they cannot be approved in this preview.',
            ),
          ),
        ];
      case 'Health check':
        return const [_HealthPreview()];
      case 'Donation confirmation':
        return [
          const LpCard(
            child: Text(
              'A real confirmation requires the requesting verified hospital, an arrived and screened donor, and server eligibility checks. This preview does not confirm donations or change medical records.',
            ),
          ),
          const SizedBox(height: 16),
          LpButton(
            label: 'Preview confirmation feedback',
            onPressed: () =>
                _notice(context, 'Preview only — no donation was confirmed.'),
          ),
        ];
      case 'Ratings':
        return const [_RatingPreview()];
      case 'Analytics':
        return [
          _metrics([
            ('${session.requests.length}', 'Sample requests'),
            ('${session.leads.length}', 'Local sample referrals'),
          ]),
          const LpSection(title: 'Sample request outcomes'),
          for (final req in session.requests)
            LpCard(
              child: ListTile(
                title: Text('${req.bloodGroupLabel} · ${req.units} units'),
                subtitle: Text(
                  '${req.unitsFulfilled} fulfilled · ${req.status.name}',
                ),
              ),
            ),
        ];
      case 'Notifications':
        return const [
          LpCard(
            child: ListTile(
              leading: Icon(Icons.notifications_outlined),
              title: Text('Sample request update'),
              subtitle: Text(
                'Explore request details from the Requests tab. This is not a live alert.',
              ),
            ),
          ),
        ];
      case 'Settings':
        return [
          LpCard(
            child: SwitchListTile.adaptive(
              title: const Text('Do Not Disturb'),
              subtitle: const Text('Local preference only'),
              value: session.quiet,
              onChanged: (value) => session.update(() => session.quiet = value),
            ),
          ),
        ];
      default:
        return const [];
    }
  }
}

class _JourneyPreview extends StatelessWidget {
  const _JourneyPreview({required this.session});
  final _PreviewSession session;
  static const steps = [
    'Notified',
    'Accepted',
    'On the way',
    'Arrived',
    'Donation confirmed',
  ];
  @override
  Widget build(BuildContext context) => LpCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Try the sample timeline. This does not update a real response.',
        ),
        const SizedBox(height: 20),
        LpJourney(labels: steps, currentIndex: session.journey),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < steps.length; i++)
              ChoiceChip(
                label: Text(steps[i]),
                selected: session.journey == i,
                onSelected: (_) => session.update(() => session.journey = i),
              ),
          ],
        ),
      ],
    ),
  );
}

class _PreviewForm extends StatefulWidget {
  const _PreviewForm({required this.session, required this.kind});
  final _PreviewSession session;
  final String kind;
  @override
  State<_PreviewForm> createState() => _PreviewFormState();
}

class _PreviewFormState extends State<_PreviewForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _units = TextEditingController(text: '1');
  BloodGroup _group = BloodGroup.o;
  RhFactor _rh = RhFactor.positive;
  bool _consent = false;
  @override
  void initState() {
    super.initState();
    if (widget.kind == 'profile') _name.text = widget.session.name;
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _units.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    if (widget.kind == 'lead' && !_consent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Consent is required for the sample referral.'),
        ),
      );
      return;
    }
    widget.session.update(() {
      if (widget.kind == 'request') {
        widget.session.requests.insert(
          0,
          BloodRequest(
            id: 'preview-${widget.session.requests.length + 1}',
            hospitalId: 'preview-hospital',
            bloodGroup: _group,
            rhFactor: _rh,
            units: int.parse(_units.text),
            urgency: Urgency.urgent,
            createdAt: DateTime.now(),
          ),
        );
      } else if (widget.kind == 'lead') {
        widget.session.leads.add(_name.text.trim());
      } else {
        widget.session.name = _name.text.trim();
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Saved in this preview only. Nothing was sent to the server.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: LpCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.kind == 'request') ...[
            DropdownButtonFormField<BloodGroup>(
              initialValue: _group,
              decoration: const InputDecoration(labelText: 'Blood group'),
              items: [
                for (final group in BloodGroup.values)
                  DropdownMenuItem(
                    value: group,
                    child: Text(group.name.toUpperCase()),
                  ),
              ],
              onChanged: (value) => setState(() => _group = value!),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<RhFactor>(
              initialValue: _rh,
              decoration: const InputDecoration(labelText: 'Rh factor'),
              items: [
                for (final rh in RhFactor.values)
                  DropdownMenuItem(value: rh, child: Text(rh.name)),
              ],
              onChanged: (value) => setState(() => _rh = value!),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _units,
              decoration: const InputDecoration(labelText: 'Required units'),
              keyboardType: TextInputType.number,
              validator: (value) {
                final units = int.tryParse(value ?? '');
                return units == null || units < 1 || units > 20
                    ? 'Enter 1 to 20 units'
                    : null;
              },
            ),
          ] else ...[
            TextFormField(
              controller: _name,
              decoration: InputDecoration(
                labelText: widget.kind == 'lead'
                    ? 'Referral name'
                    : 'Display name',
              ),
              validator: (value) =>
                  (value ?? '').trim().isEmpty ? 'Enter a name' : null,
            ),
            if (widget.kind == 'lead') ...[
              const SizedBox(height: 16),
              TextFormField(
                controller: _phone,
                decoration: const InputDecoration(
                  labelText: 'Sample phone number',
                ),
                keyboardType: TextInputType.phone,
                validator: (value) =>
                    RegExp(
                      r'^\d{10}$',
                    ).hasMatch((value ?? '').replaceAll(' ', ''))
                    ? null
                    : 'Enter 10 digits',
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'I have consent to share this sample referral.',
                ),
                value: _consent,
                onChanged: (value) => setState(() => _consent = value ?? false),
              ),
            ],
          ],
          const SizedBox(height: 20),
          LpButton(
            label: 'Save in preview',
            icon: Icons.check,
            onPressed: _save,
          ),
        ],
      ),
    ),
  );
}

class _HealthPreview extends StatefulWidget {
  const _HealthPreview();
  @override
  State<_HealthPreview> createState() => _HealthPreviewState();
}

class _HealthPreviewState extends State<_HealthPreview> {
  bool _acknowledged = false;
  @override
  Widget build(BuildContext context) => LpCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Your health comes first. Hospital staff must perform the actual screening; this preview cannot determine donation eligibility.',
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text(
            'I understand that clinical screening is required.',
          ),
          value: _acknowledged,
          onChanged: (value) => setState(() => _acknowledged = value ?? false),
        ),
        LpButton(
          label: 'Preview screening feedback',
          onPressed: _acknowledged
              ? () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Preview reviewed. Clinical eligibility has not been assessed.',
                    ),
                  ),
                )
              : null,
        ),
      ],
    ),
  );
}

class _RatingPreview extends StatefulWidget {
  const _RatingPreview();
  @override
  State<_RatingPreview> createState() => _RatingPreviewState();
}

class _RatingPreviewState extends State<_RatingPreview> {
  int _rating = 0;
  @override
  Widget build(BuildContext context) => LpCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Rate the sample experience'),
        Wrap(
          children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                tooltip: '$i stars',
                onPressed: () => setState(() => _rating = i),
                icon: Icon(i <= _rating ? Icons.star : Icons.star_outline),
              ),
          ],
        ),
        LpButton(
          label: 'Save sample rating',
          onPressed: _rating == 0
              ? null
              : () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Preview only — no rating was submitted.'),
                  ),
                ),
        ),
      ],
    ),
  );
}
