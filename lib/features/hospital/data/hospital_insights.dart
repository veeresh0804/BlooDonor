class HospitalInsights {
  const HospitalInsights({
    required this.total,
    required this.fulfilled,
    required this.open,
    required this.cancelled,
    required this.unitsRecorded,
    required this.groups,
  });

  final int total, fulfilled, open, cancelled, unitsRecorded;
  final Map<String, int> groups;

  factory HospitalInsights.fromJson(Map<String, dynamic> json) {
    return HospitalInsights(
      total: json['total'] as int,
      fulfilled: json['fulfilled'] as int,
      open: json['open'] as int,
      cancelled: json['cancelled'] as int,
      unitsRecorded: json['units_recorded'] as int,
      groups: Map<String, int>.from(json['groups'] as Map),
    );
  }
}
