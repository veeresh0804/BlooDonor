import 'package:flutter/material.dart';

import '../../core/errors/app_exception.dart';
import '../../core/location/device_location.dart';

class LocationFields extends StatefulWidget {
  const LocationFields({
    super.key,
    required this.latitude,
    required this.longitude,
    this.devicePrecision = 4,
  });

  final TextEditingController latitude;
  final TextEditingController longitude;
  final int devicePrecision;

  @override
  State<LocationFields> createState() => _LocationFieldsState();
}

class _LocationFieldsState extends State<LocationFields> {
  bool _locating = false;
  String? _locationMessage;

  static String? _validate(String? input, String label, int limit) {
    final value = double.tryParse(input?.trim() ?? '');
    return value != null && value.isFinite && value.abs() <= limit
        ? null
        : 'Enter $label between -$limit and $limit.';
  }

  Future<void> _locate() async {
    final previousLatitude = widget.latitude.text;
    final previousLongitude = widget.longitude.text;
    setState(() {
      _locating = true;
      _locationMessage = null;
    });
    try {
      final position = await readDeviceLocation();
      if (!mounted) return;
      if (widget.latitude.text != previousLatitude ||
          widget.longitude.text != previousLongitude) {
        return;
      }
      widget.latitude.text = position.latitude.toStringAsFixed(
        widget.devicePrecision,
      );
      widget.longitude.text = position.longitude.toStringAsFixed(
        widget.devicePrecision,
      );
      setState(() {
        _locationMessage = 'Review these coordinates before saving.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        final reason = switch (error) {
          LocationException(code: 'permission_denied') =>
            'Location access is unavailable. Check the device location settings.',
          LocationException(code: 'location_disabled') =>
            'No location source is available. Check the device location settings.',
          _ => 'Could not get your device location.',
        };
        _locationMessage =
            '$reason You can enter coordinates from a map pin below.';
      });
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const coordinateKeyboard = TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canUseDeviceLocation) ...[
          OutlinedButton.icon(
            onPressed: _locating ? null : _locate,
            icon: const Icon(Icons.my_location),
            label: Text(
              _locating ? 'Getting location…' : 'Use device location',
            ),
          ),
          const SizedBox(height: 12),
        ],
        TextFormField(
          controller: widget.latitude,
          keyboardType: coordinateKeyboard,
          decoration: const InputDecoration(labelText: 'Latitude'),
          validator: (value) => _validate(value, 'latitude', 90),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: widget.longitude,
          keyboardType: coordinateKeyboard,
          decoration: const InputDecoration(labelText: 'Longitude'),
          validator: (value) => _validate(value, 'longitude', 180),
        ),
        if (_locationMessage != null) ...[
          const SizedBox(height: 8),
          Semantics(liveRegion: true, child: Text(_locationMessage!)),
        ],
      ],
    );
  }
}
