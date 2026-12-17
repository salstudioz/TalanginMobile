enum MemberRole {
  admin('admin', 'Admin'),
  member('member', 'Anggota');

  const MemberRole(this.value, this.label);
  final String value;
  final String label;

  static MemberRole fromValue(String raw) {
    return MemberRole.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => MemberRole.member,
    );
  }
}

enum MembershipStatus {
  pending('pending', 'Menunggu'),
  accepted('accepted', 'Aktif'),
  declined('declined', 'Ditolak'),
  removed('removed', 'Dicabut'),
  archived('archived', 'Diarsipkan');

  const MembershipStatus(this.value, this.label);
  final String value;
  final String label;

  static MembershipStatus fromValue(String raw) {
    return MembershipStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => MembershipStatus.pending,
    );
  }
}

enum InvitationStatus {
  pending('pending', 'Menunggu'),
  accepted('accepted', 'Diterima'),
  declined('declined', 'Ditolak'),
  expired('expired', 'Kedaluwarsa'),
  cancelled('cancelled', 'Dibatalkan');

  const InvitationStatus(this.value, this.label);
  final String value;
  final String label;

  static InvitationStatus fromValue(String raw) {
    return InvitationStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => InvitationStatus.pending,
    );
  }
}

enum InvitationMethod {
  username('username', 'Username'),
  code('code', 'Kode');

  const InvitationMethod(this.value, this.label);
  final String value;
  final String label;

  static InvitationMethod fromValue(String raw) {
    return InvitationMethod.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => InvitationMethod.username,
    );
  }
}

enum SplitMethod {
  equal('equal', 'Sama rata'),
  custom('custom', 'Nominal khusus');

  const SplitMethod(this.value, this.label);
  final String value;
  final String label;

  static SplitMethod fromValue(String raw) {
    return SplitMethod.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => SplitMethod.equal,
    );
  }
}

enum SettlementStatus {
  unpaid('unpaid', 'Belum dibayar'),
  partial('partial', 'Sebagian'),
  completed('completed', 'Selesai'),
  cancelled('cancelled', 'Dibatalkan');

  const SettlementStatus(this.value, this.label);
  final String value;
  final String label;

  static SettlementStatus fromValue(String raw) {
    return SettlementStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => SettlementStatus.unpaid,
    );
  }
}

enum SyncStatus {
  synced('synced', 'Tersinkron'),
  pending('pending', 'Menunggu sinkron'),
  conflict('conflict', 'Konflik');

  const SyncStatus(this.value, this.label);
  final String value;
  final String label;

  static SyncStatus fromValue(String raw) {
    return SyncStatus.values.firstWhere(
      (e) => e.value == raw,
      orElse: () => SyncStatus.synced,
    );
  }
}

enum BalanceDirection {
  receiving, // Saldo positif: berhak menerima
  paying, // Saldo negatif: perlu membayar
  settled, // Saldo nol: seimbang
}

