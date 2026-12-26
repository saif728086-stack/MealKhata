import '../domain/mess.dart';
import '../domain/mess_repository.dart';

/// Pending Supabase mess repository.
///
/// Real database operations are not connected yet, so every call
/// fails with an honest Bengali message instead of simulating
/// success. When Supabase is integrated, this class will insert
/// into the `messes` table (creator becomes [MessRole.owner]) and
/// join through a server-checked invitation code, with row-level
/// security limiting rows to mess members. No invitation code is
/// ever generated on the client.
class SupabaseMessRepository implements MessRepository {
  const SupabaseMessRepository();

  static const String pendingMessage =
      'মেসের সুবিধা এখনো চালু হয়নি। শীঘ্রই আসছে।';

  @override
  Future<Mess> createMess({
    required String name,
    String? address,
    String? description,
  }) {
    throw const MessFailure(pendingMessage);
  }

  @override
  Future<Mess> joinMess({required String code}) {
    throw const MessFailure(pendingMessage);
  }
}
