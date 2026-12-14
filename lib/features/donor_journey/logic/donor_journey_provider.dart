import 'package:flutter/material.dart';
import '../../../shared/models/enums.dart';
import '../data/donor_journey_service.dart';

class DonorJourneyProvider extends ChangeNotifier {
  DonorJourneyProvider({DonorJourneyService? service})
    : _service = service ?? DonorJourneyService();

  final DonorJourneyService _service;
  int _generation = 0;

  DonorResponseStatus _currentStatus = DonorResponseStatus.accepted;
  bool _isLoading = false;
  String? _error;

  DonorResponseStatus get currentStatus => _currentStatus;
  bool get isLoading => _isLoading;
  String? get error => _error;

  Future<DonorJourneyState?> getJourney({
    required String requestId,
    required String donorId,
  }) async {
    final generation = _generation;
    final journey = await _service.getJourney(
      requestId: requestId,
      donorId: donorId,
    );
    return generation == _generation ? journey : null;
  }

  void reset() {
    _generation++;
    _currentStatus = DonorResponseStatus.accepted;
    _error = null;
    _isLoading = false;
    notifyListeners();
  }

  /// Submit a lead for an unregistered donor
  Future<bool> submitLead({
    required String requestId,
    required String referredByDonorId,
    required String name,
    required String phone,
  }) async {
    if (_isLoading) return false;
    final generation = _generation;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _service.submitLead(
        requestId: requestId,
        referredByDonorId: referredByDonorId,
        name: name,
        phone: phone,
      );
      if (generation != _generation) return false;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      if (generation != _generation) return false;
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Accept a request after passing health check
  Future<bool> acceptRequest({
    required String requestId,
    required String donorId,
    bool isCooldownOverride = false,
  }) async {
    if (_isLoading) return false;
    final generation = _generation;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _service.updateResponseStatus(
        requestId: requestId,
        donorId: donorId,
        status: DonorResponseStatus.accepted,
        healthCheckPassed: true,
        isCooldownOverride: isCooldownOverride,
      );
      if (generation != _generation) return false;
      _currentStatus = DonorResponseStatus.accepted;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      if (generation != _generation) return false;
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Cancel acceptance within the time window
  Future<bool> cancelAcceptance({
    required String requestId,
    required String donorId,
  }) async {
    if (_isLoading) return false;
    final generation = _generation;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _service.stepBack(requestId: requestId, donorId: donorId);
      if (generation != _generation) return false;
      _currentStatus = DonorResponseStatus.stepped_back;
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      if (generation != _generation) return false;
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Update journey status
  Future<bool> updateStatus({
    required String requestId,
    required String donorId,
    required DonorResponseStatus status,
  }) async {
    if (_isLoading) return false;
    final generation = _generation;
    _isLoading = true;
    _error = null;
    notifyListeners();
    try {
      await _service.updateResponseStatus(
        requestId: requestId,
        donorId: donorId,
        status: status,
      );
      if (generation != _generation) return false;
      _currentStatus = status;
      return true;
    } catch (e) {
      if (generation != _generation) return false;
      _error = e.toString();
      return false;
    } finally {
      if (generation == _generation) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }
}
