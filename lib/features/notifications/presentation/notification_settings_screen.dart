import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../shared/widgets/lifepulse.dart';
import '../data/browser_push.dart';
import '../data/notification_installation.dart';
import '../logic/notification_provider.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({super.key});

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  late Future<InstallationSettings> _settings = notificationInstallation
      .settings();
  bool _updating = false;

  void _load() {
    setState(() => _settings = notificationInstallation.settings());
  }

  Future<void> _update(
    Future<void> Function() action,
    String errorMessage,
  ) async {
    setState(() => _updating = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMessage)));
      }
    } finally {
      if (mounted) {
        setState(() {
          _updating = false;
          _settings = notificationInstallation.settings();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb &&
        defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return Scaffold(
        appBar: AppBar(title: const Text('Notifications')),
        body: const LifePulsePage(
          child: LpEmptyState(
            icon: Icons.notifications_off_outlined,
            title: 'Desktop push is unavailable',
            message:
                'Use BlooDonor in a supported browser to enable desktop alerts.',
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: LifePulsePage(
        child: FutureBuilder<InstallationSettings>(
          future: _settings,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LpSkeleton(height: 160);
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return LpEmptyState(
                icon: Icons.notifications_off_outlined,
                title: 'Device status unavailable',
                message: 'Check your connection and try again.',
                onRetry: _load,
              );
            }
            final settings = snapshot.requireData;
            final canEnable = !kIsWeb || BrowserPush.available;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LpStatus(
                  icon: settings.registered
                      ? (kIsWeb ? Icons.public : Icons.phone_android)
                      : Icons.notifications_off_outlined,
                  label: settings.registered
                      ? (kIsWeb ? 'Browser registered' : 'Device registered')
                      : (kIsWeb
                            ? 'Browser not registered'
                            : 'Device not registered'),
                ),
                const SizedBox(height: 12),
                Text(
                  settings.registered
                      ? 'Delivery depends on your notification permissions and BlooDonor service availability.'
                      : kIsWeb
                      ? 'Enable alerts here to register this browser for your account.'
                      : 'Notifications need a supported device and permission in system settings.',
                ),
                const SizedBox(height: 16),
                if (!settings.registered && !canEnable)
                  const Text(
                    'Browser push is unavailable on this site or browser.',
                  ),
                if (!settings.registered && canEnable)
                  LpButton(
                    label: kIsWeb
                        ? 'Enable browser alerts'
                        : 'Retry device setup',
                    icon: kIsWeb
                        ? Icons.notifications_active_outlined
                        : Icons.refresh,
                    onPressed: _updating
                        ? null
                        : () => _update(
                            context
                                .read<NotificationProvider>()
                                .retryRegistration,
                            kIsWeb
                                ? 'Check browser notification permission and try again.'
                                : 'Device registration could not be completed.',
                          ),
                  ),
                if (settings.registered && kIsWeb)
                  LpButton(
                    label: 'Disable browser alerts',
                    icon: Icons.notifications_off_outlined,
                    secondary: true,
                    onPressed: _updating
                        ? null
                        : () => _update(
                            context
                                .read<NotificationProvider>()
                                .disableBrowserPush,
                            'Browser alerts could not be disabled.',
                          ),
                  ),
                if (settings.registered)
                  SwitchListTile(
                    title: const Text('Community SOS'),
                    subtitle: const Text(
                      'Allow requests within your saved radius and city while you are available and Do Not Disturb is off.',
                    ),
                    value: settings.communitySos,
                    onChanged: _updating
                        ? null
                        : (enabled) => _update(
                            () => notificationInstallation.setCommunitySos(
                              enabled,
                            ),
                            'Notification preference could not be saved.',
                          ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
