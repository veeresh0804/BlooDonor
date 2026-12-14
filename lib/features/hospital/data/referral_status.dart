/// Hospital workflow labels for an existing community referral.
enum ReferralStatus {
  pending('pending', 'Pending'),
  contacted('contacted', 'Contacted'),
  donated('donated', 'Donated'),
  notAvailable('not_available', 'Not available');

  const ReferralStatus(this.value, this.label);
  final String value;
  final String label;

  static ReferralStatus? fromValue(Object? value) =>
      values.where((status) => status.value == value).firstOrNull;
}
