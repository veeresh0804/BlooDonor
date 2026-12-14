import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:bloodonor/features/donor/data/donor_service.dart';
import 'package:bloodonor/features/donor/logic/donor_provider.dart';
import 'package:bloodonor/features/hospital/data/hospital_service.dart';
import 'package:bloodonor/features/hospital/logic/hospital_provider.dart';
import 'package:bloodonor/shared/models/donor_profile.dart';
import 'package:bloodonor/shared/models/hospital_profile.dart';
import 'package:bloodonor/shared/models/blood_request.dart';
import 'package:bloodonor/shared/models/enums.dart';

class DonorFake implements DonorService {
  final profiles = <String, Completer<DonorProfile?>>{};
  final toggle = Completer<void>();
  @override
  Future<DonorProfile?> getDonorProfile(String id) =>
      (profiles[id] = Completer<DonorProfile?>()).future;
  @override
  Future<void> toggleAvailability(String id, bool value) => toggle.future;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class HospitalFake implements HospitalService {
  final profiles = <String, Completer<HospitalProfile?>>{};
  final requests = <String, Completer<List<BloodRequest>>>{};
  @override
  Future<HospitalProfile?> getHospitalProfile(String id) =>
      (profiles[id] = Completer<HospitalProfile?>()).future;
  @override
  Future<List<BloodRequest>> getHospitalRequests(String id) =>
      (requests[id] = Completer<List<BloodRequest>>()).future;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DonorProfile donor(String id) => DonorProfile(
  id: id,
  userId: id,
  bloodGroup: BloodGroup.a,
  rhFactor: RhFactor.positive,
);
HospitalProfile hospital(String id) =>
    HospitalProfile(id: id, userId: id, hospitalName: id, address: 'Synthetic');
BloodRequest request(String id) => BloodRequest(
  id: id,
  hospitalId: id,
  bloodGroup: BloodGroup.a,
  rhFactor: RhFactor.positive,
  units: 1,
  urgency: Urgency.urgent,
  createdAt: DateTime(2026),
);

void main() {
  test('reset invalidates pending donor load', () async {
    final fake = DonorFake();
    final provider = DonorProvider(service: fake);
    addTearDown(provider.dispose);
    final pending = provider.loadProfile('a');
    provider.reset();
    fake.profiles['a']!.complete(donor('a'));
    await pending;
    expect(provider.profile, isNull);
    expect(provider.isLoading, isFalse);
  });
  test('reset invalidates pending hospital request load', () async {
    final fake = HospitalFake();
    final provider = HospitalProvider(service: fake);
    addTearDown(provider.dispose);
    final pending = provider.loadProfile('a');
    fake.profiles['a']!.complete(hospital('a'));
    await Future<void>.delayed(Duration.zero);
    provider.reset();
    fake.requests['a']!.complete([request('a')]);
    await pending;
    expect(provider.profile, isNull);
    expect(provider.requests, isEmpty);
    expect(provider.isLoading, isFalse);
  });
  test('stale donor success cannot replace the newer account', () async {
    final fake = DonorFake();
    final provider = DonorProvider(service: fake);
    addTearDown(provider.dispose);
    final a = provider.loadProfile('a');
    final b = provider.loadProfile('b');
    fake.profiles['b']!.complete(donor('b'));
    await b;
    fake.profiles['a']!.complete(donor('a'));
    await a;
    expect(provider.profile!.userId, 'b');
    expect(provider.error, isNull);
  });
  test('stale donor error cannot end newer account loading', () async {
    final fake = DonorFake();
    final provider = DonorProvider(service: fake);
    addTearDown(provider.dispose);
    final a = provider.loadProfile('a');
    final b = provider.loadProfile('b');
    fake.profiles['a']!.completeError(StateError('old account failure'));
    await a;
    expect(provider.error, isNull);
    expect(provider.isLoading, isTrue);
    fake.profiles['b']!.complete(donor('b'));
    await b;
  });
  test('stale availability completion cannot mutate newer account', () async {
    final fake = DonorFake();
    final provider = DonorProvider(service: fake);
    addTearDown(provider.dispose);
    final a = provider.loadProfile('a');
    fake.profiles['a']!.complete(donor('a'));
    await a;
    final toggle = provider.toggleAvailability();
    final b = provider.loadProfile('b');
    fake.profiles['b']!.complete(donor('b'));
    await b;
    fake.toggle.complete();
    await toggle;
    expect(provider.profile!.userId, 'b');
    expect(provider.isAvailable, isTrue);
  });
  test('stale hospital profile cannot replace newer account', () async {
    final fake = HospitalFake();
    final provider = HospitalProvider(service: fake);
    addTearDown(provider.dispose);
    final a = provider.loadProfile('a');
    final b = provider.loadProfile('b');
    fake.profiles['b']!.complete(hospital('b'));
    await Future<void>.delayed(Duration.zero);
    fake.requests['b']!.complete([request('b')]);
    await b;
    fake.profiles['a']!.complete(hospital('a'));
    await a;
    expect(provider.profile!.userId, 'b');
    expect(fake.requests.containsKey('a'), isFalse);
    expect(provider.requests.single.id, 'b');
  });
  test(
    'stale hospital requests cannot replace newer account or loading state',
    () async {
      final fake = HospitalFake();
      final provider = HospitalProvider(service: fake);
      addTearDown(provider.dispose);
      final a = provider.loadProfile('a');
      fake.profiles['a']!.complete(hospital('a'));
      await Future<void>.delayed(Duration.zero);
      final b = provider.loadProfile('b');
      fake.requests['a']!.complete([request('a')]);
      await a;
      expect(provider.requests, isEmpty);
      expect(provider.isLoading, isTrue);
      fake.profiles['b']!.complete(hospital('b'));
      await Future<void>.delayed(Duration.zero);
      fake.requests['b']!.complete([request('b')]);
      await b;
      expect(provider.requests.single.id, 'b');
    },
  );
}
