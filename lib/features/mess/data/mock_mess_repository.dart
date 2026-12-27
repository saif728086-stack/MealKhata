import '../domain/mess.dart';
import '../domain/mess_repository.dart';

/// Mock mess repository for tests and development previews ONLY.
///
/// It must never be wired into the production app: creating or
/// joining a mess here does not touch any database. The returned
/// mess carries no invitation code, so no fake code is ever shown.
class MockMessRepository implements MessRepository {
  MockMessRepository({this.delay = Duration.zero, this.failure});

  /// Simulated latency, used to test loading states.
  final Duration delay;

  /// When set, every call throws this failure.
  final MessFailure? failure;

  /// Number of calls received, for duplicate-submission tests.
  final List<Mess> _myMesses = [];
  int createCalls = 0;
  int joinCalls = 0;

  Future<Mess> _respond(Mess mess) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    final error = failure;
    if (error != null) {
      throw error;
    }
    return mess;
  }

  @override
  Future<Mess> createMess({
    required String name,
    String? address,
    String? description,
  }) async {
    createCalls++;
    final mess = await _respond(
      Mess(
        id: 'mock-mess',
        name: name,
        address: address,
        description: description,
        myRole: MessRole.manager,
      ),
    );
    _myMesses.add(mess);
    return mess;
  }

  @override
  Future<Mess> joinMess({required String code}) {
    joinCalls++;
    return _respond(
      const Mess(id: 'mock-mess', name: 'নমুনা মেস', myRole: MessRole.member),
    );
  }

  @override
  Future<List<Mess>> myMesses() async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    final error = failure;
    if (error != null) {
      throw error;
    }
    return List.unmodifiable(_myMesses);
  }

  @override
  Future<List<MessMember>> members(String messId) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    final error = failure;
    if (error != null) {
      throw error;
    }
    return const [MessMember(name: 'নমুনা সদস্য', role: MessRole.manager)];
  }
}
