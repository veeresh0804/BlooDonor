import 'package:flutter/material.dart';
import '../../../core/errors/app_exception.dart';
import '../../../shared/models/enums.dart';
import '../../../shared/models/blood_request.dart';
import '../../../shared/models/hospital_profile.dart';
import '../data/hospital_service.dart';
import '../data/hospital_insights.dart';
import '../data/referral_status.dart';

enum HospitalRatingResult { saved, alreadyRated, failed }

class HospitalProvider extends ChangeNotifier {
  HospitalProvider({HospitalService? service})
    : _service = service ?? HospitalService();
  final HospitalService _service;
  int _generation = 0;
  int _requestsGeneration = 0;

  HospitalProfile? _profile;
  List<BloodRequest> _requests = [];
  bool _isLoading = false;
  String? _error;
  String? _requestLoadError;

  HospitalProfile? get profile => _profile;
  List<BloodRequest> get requests => _requests;
  bool get isLoading => _isLoading;
  String? get error => _error;
  String? get requestLoadError => _requestLoadError;
  bool get hasProfile => _profile != null;

  /// Invalidate pending work and remove account data when the session ends.
  void reset() {
    _generation++;
    _requestsGeneration++;
    _profile = null;
    _requests = [];
    _error = null;
    _requestLoadError = null;
    _isLoading = false;
    notifyListeners();
  }

  List<BloodRequest> get activeRequests => _requests
      .where(
        (r) =>
            r.status == RequestStatus.active ||
            r.status == RequestStatus.escalating,
      )
      .toList();

  List<BloodRequest> get pastRequests => _requests
      .where(
        (r) =>
            r.status != RequestStatus.active &&
            r.status != RequestStatus.escalating,
      )
      .toList();

  /// Get all leads for a request
  Future<List<Map<String, dynamic>>> getLeads(String requestId) async {
    final generation = _generation;
    final leads = await _service.getLeads(requestId);
    return generation == _generation ? leads : [];
  }

  Future<Map<String, dynamic>?> updateLead({
    required String requestId,
    required String leadId,
    required ReferralStatus status,
    required String? notes,
  }) async {
    if (_profile == null) return null;
    final generation = _generation;
    try {
      final lead = await _service.updateLead(
        requestId: requestId,
        leadId: leadId,
        status: status,
        notes: notes,
      );
      return generation == _generation ? lead : null;
    } catch (_) {
      return null;
    }
  }

  Future<HospitalInsights> getInsights(int days) async {
    final hospitalId = _profile?.id;
    if (hospitalId == null) throw StateError('Hospital profile required');
    final generation = _generation;
    final result = await _service.getInsights(hospitalId, days);
    if (generation != _generation || hospitalId != _profile?.id) {
      throw StateError('Hospital session changed');
    }
    return result;
  }

  Future<HospitalRatingResult> submitRating({
    required String requestId,
    required String donorId,
    required int stars,
    required bool punctual,
    required bool professional,
    required bool helpful,
    required String? comment,
  }) async {
    final hospitalId = _profile?.id;
    if (hospitalId == null) return HospitalRatingResult.failed;
    final generation = _generation;
    try {
      await _service.submitRating(
        requestId: requestId,
        hospitalId: hospitalId,
        donorId: donorId,
        stars: stars,
        punctual: punctual,
        professional: professional,
        helpful: helpful,
        comment: comment,
      );
      return generation == _generation
          ? HospitalRatingResult.saved
          : HospitalRatingResult.failed;
    } on ServerException catch (error) {
      return generation == _generation && error.code == 'rating_exists'
          ? HospitalRatingResult.alreadyRated
          : HospitalRatingResult.failed;
    } catch (_) {
      return HospitalRatingResult.failed;
    }
  }

  /// Confirm a donation is complete
  Future<bool> confirmDonation({
    required String requestId,
    required String donorId,
    required DonationType donationType,
    required int units,
  }) async {
    final generation = _generation;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _service.confirmDonation(
        requestId: requestId,
        donorId: donorId,
        donationType: donationType,
        units: units,
      );
      if (generation != _generation) return false;
      final hospitalId = _profile?.id;
      if (hospitalId != null) await loadRequests(hospitalId);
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

  /// Load hospital profile
  Future<void> loadProfile(String userId) async {
    final generation = ++_generation;
    if (_profile?.userId != userId) {
      _profile = null;
      _requests = [];
      _requestLoadError = null;
    }
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final profile = await _service.getHospitalProfile(userId);
      if (generation != _generation) return;
      _profile = profile;
      if (_profile != null) {
        await loadRequests(_profile!.id);
      }
    } catch (e) {
      if (generation != _generation) return;
      _error = e.toString();
    }

    if (generation != _generation) return;
    _isLoading = false;
    notifyListeners();
  }

  /// Save hospital profile
  Future<bool> saveProfile({
    required String userId,
    required String hospitalName,
    required String address,
    required String city,
    required double lat,
    required double lng,
  }) async {
    final generation = _generation;
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _service.saveHospitalProfile(
        userId: userId,
        hospitalName: hospitalName,
        address: address,
        city: city,
        lat: lat,
        lng: lng,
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

  /// Load all requests for this hospital
  Future<void> loadRequests(String hospitalId) async {
    final generation = _generation;
    final requestGeneration = ++_requestsGeneration;
    try {
      final requests = await _service.getHospitalRequests(hospitalId);
      if (generation != _generation ||
          requestGeneration != _requestsGeneration) {
        return;
      }
      _requests = requests;
      _requestLoadError = null;
      notifyListeners();
    } catch (_) {
      if (generation != _generation ||
          requestGeneration != _requestsGeneration) {
        return;
      }
      _requestLoadError = 'Could not refresh hospital requests.';
      notifyListeners();
    }
  }

  /// Create a new blood request
  Future<bool> createRequest({
    required BloodGroup bloodGroup,
    required RhFactor rhFactor,
    required int units,
    required Urgency urgency,
    String? patientStory,
    String? description,
  }) async {
    if (_profile == null) return false;
    final generation = _generation;
    final profile = _profile!;

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _service.createBloodRequest(
        hospitalId: profile.id,
        city: profile.city,
        bloodGroup: bloodGroup,
        rhFactor: rhFactor,
        units: units,
        urgency: urgency,
        patientStory: patientStory,
        description: description,
        lat: profile.lat,
        lng: profile.lng,
      );
      if (generation != _generation) return false;
      await loadRequests(profile.id);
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

  /// Cancel a request
  Future<bool> cancelRequest(String requestId, String reason) async {
    final generation = _generation;
    _error = null;
    try {
      await _service.cancelRequest(requestId, reason);
      if (generation != _generation) return false;
      if (_profile != null) await loadRequests(_profile!.id);
      return generation == _generation;
    } catch (e) {
      if (generation != _generation) return false;
      _error = e.toString();
      notifyListeners();
      return false;
    }
  }

  @override
  void dispose() {
    _generation++;
    super.dispose();
  }
}
