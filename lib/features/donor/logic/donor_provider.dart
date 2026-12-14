import 'package:flutter/material.dart';
import '../../../shared/models/enums.dart';
import '../../../shared/models/donor_profile.dart';
import '../data/donor_service.dart';

class DonorProvider extends ChangeNotifier {
  DonorProvider({DonorService? service}) : _service = service ?? DonorService();
  final DonorService _service;
  int _generation = 0;

  DonorProfile? _profile;
  bool _isLoading = false;
  String? _error;

  DonorProfile? get profile => _profile;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get hasProfile => _profile != null;
  bool get isAvailable => _profile?.availability ?? false;
  bool get isDnd => _profile?.dndMode ?? false;
  bool get isInCooldown => _profile?.cooldownActive ?? false;

  /// Invalidate pending work and remove account data when the session ends.
  void reset() {
    _generation++;
    _profile = null;
    _error = null;
    _isLoading = false;
    notifyListeners();
  }

  /// Load donor profile
  Future<void> loadProfile(String userId) async {
    final generation = ++_generation;
    // Never retain a previous account's profile when the next load fails.
    if (_profile?.userId != userId) _profile = null;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final profile = await _service.getDonorProfile(userId);
      if (generation != _generation) return;
      _profile = profile;
    } catch (e) {
      if (generation != _generation) return;
      _error = e.toString();
    }

    _isLoading = false;
    notifyListeners();
  }

  /// Save donor profile
  Future<bool> saveProfile({
    required String userId,
    required BloodGroup bloodGroup,
    required RhFactor rhFactor,
    required String city,
    required double lat,
    required double lng,
    int radiusKm = 10,
    String? emergencyContactName,
    String? emergencyContactPhone,
  }) async {
    final generation = _generation;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _service.saveDonorProfile(
        userId: userId,
        bloodGroup: bloodGroup,
        rhFactor: rhFactor,
        city: city,
        lat: lat,
        lng: lng,
        radiusKm: radiusKm,
        emergencyContactName: emergencyContactName,
        emergencyContactPhone: emergencyContactPhone,
      );
      if (generation != _generation) return false;
      await loadProfile(userId);
      return _generation == generation + 1 &&
          _error == null &&
          _profile?.userId == userId;
    } catch (e) {
      if (generation != _generation) return false;
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Toggle availability
  Future<void> toggleAvailability() async {
    if (_profile == null) return;
    final generation = _generation;
    final newValue = !_profile!.availability;
    await _service.toggleAvailability(_profile!.id, newValue);
    if (generation != _generation) return;
    _profile = DonorProfile(
      id: _profile!.id,
      userId: _profile!.userId,
      bloodGroup: _profile!.bloodGroup,
      rhFactor: _profile!.rhFactor,
      city: _profile!.city,
      lat: _profile!.lat,
      lng: _profile!.lng,
      matchingLocationConfirmed: _profile!.matchingLocationConfirmed,
      radiusKm: _profile!.radiusKm,
      availability: newValue,
      dndMode: _profile!.dndMode,
      lastDonationDate: _profile!.lastDonationDate,
      donationTypeLast: _profile!.donationTypeLast,
      cooldownEndDate: _profile!.cooldownEndDate,
      cooldownActive: _profile!.cooldownActive,
      emergencyContactName: _profile!.emergencyContactName,
      emergencyContactPhone: _profile!.emergencyContactPhone,
      points: _profile!.points,
    );
    notifyListeners();
  }

  /// Toggle DND mode
  Future<void> toggleDndMode() async {
    if (_profile == null) return;
    final generation = _generation;
    final newValue = !_profile!.dndMode;
    await _service.toggleDndMode(_profile!.id, newValue);
    if (generation != _generation) return;
    _profile = DonorProfile(
      id: _profile!.id,
      userId: _profile!.userId,
      bloodGroup: _profile!.bloodGroup,
      rhFactor: _profile!.rhFactor,
      city: _profile!.city,
      lat: _profile!.lat,
      lng: _profile!.lng,
      matchingLocationConfirmed: _profile!.matchingLocationConfirmed,
      radiusKm: _profile!.radiusKm,
      availability: _profile!.availability,
      dndMode: newValue,
      lastDonationDate: _profile!.lastDonationDate,
      donationTypeLast: _profile!.donationTypeLast,
      cooldownEndDate: _profile!.cooldownEndDate,
      cooldownActive: _profile!.cooldownActive,
      emergencyContactName: _profile!.emergencyContactName,
      emergencyContactPhone: _profile!.emergencyContactPhone,
      points: _profile!.points,
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }
}
