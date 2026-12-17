sealed class AppException implements Exception {
  const AppException(this.message, {this.code});
  final String message;
  final String? code;

  @override
  String toString() => message;
}

class ValidationException extends AppException {
  const ValidationException(super.message, {super.code});
}

class UnauthorizedException extends AppException {
  const UnauthorizedException([
    super.message = 'Sesi berakhir. Silakan masuk kembali.',
  ]) : super(code: 'unauthorized');
}

class ForbiddenException extends AppException {
  const ForbiddenException([
    super.message = 'Anda tidak memiliki izin untuk mengakses data ini.',
  ]) : super(code: 'forbidden');
}

class NotFoundException extends AppException {
  const NotFoundException([super.message = 'Data tidak ditemukan.'])
      : super(code: 'not_found');
}

class InvitationExpiredException extends AppException {
  const InvitationExpiredException([
    super.message = 'Undangan atau kode sudah kedaluwarsa.',
  ]) : super(code: 'expired');
}

class MemberHasTransactionsException extends AppException {
  const MemberHasTransactionsException([
    super.message =
        'Anggota masih memiliki transaksi terkait. Arsipkan atau alihkan transaksi terlebih dahulu.',
  ]) : super(code: 'has_transactions');
}

class SyncConflictException extends AppException {
  const SyncConflictException([
    super.message =
        'Konflik sinkronisasi: data ini sudah diubah anggota lain. Tinjau perubahan terbaru.',
  ]) : super(code: 'conflict');
}

class NetworkOfflineException extends AppException {
  const NetworkOfflineException([
    super.message =
        'Perangkat sedang offline. Perubahan disimpan lokal dan akan disinkronkan saat terhubung.',
  ]) : super(code: 'offline');
}

