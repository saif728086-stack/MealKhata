import '../../../core/utils/validators.dart';
import 'mess.dart';
import 'mess_repository.dart';

/// Validates the invitation code format, then joins through the
/// repository. Whether the code exists is the backend's decision.
class JoinMessUseCase {
  const JoinMessUseCase(this._repository);

  final MessRepository _repository;

  Future<Mess> call({required String code}) {
    final codeError = Validators.messCode(code);
    if (codeError != null) {
      throw MessFailure(codeError);
    }
    return _repository.joinMess(code: code.trim().toUpperCase());
  }
}
