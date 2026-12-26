import '../../../core/utils/validators.dart';
import 'mess.dart';
import 'mess_repository.dart';

/// Validates input, then creates a mess through the repository.
///
/// Address and description are optional; blank values are treated
/// as not provided.
class CreateMessUseCase {
  const CreateMessUseCase(this._repository);

  final MessRepository _repository;

  Future<Mess> call({
    required String name,
    String? address,
    String? description,
  }) {
    final nameError = Validators.messName(name);
    if (nameError != null) {
      throw MessFailure(nameError);
    }
    String? clean(String? value) {
      final trimmed = value?.trim();
      return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
    }

    return _repository.createMess(
      name: name.trim(),
      address: clean(address),
      description: clean(description),
    );
  }
}
