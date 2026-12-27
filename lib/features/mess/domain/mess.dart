/// Role of a user inside a mess. There is no owner role
/// (Rayhan's rule, 2026-12-27).
///
/// - [manager]: created the mess or was trusted with managing
///   members, meals, bazar and deposits.
/// - [member]: regular member; sees accounts and records own meals.
enum MessRole {
  manager('ম্যানেজার'),
  member('সদস্য');

  const MessRole(this.labelBn);

  /// Bengali label shown in the UI.
  final String labelBn;
}

/// A mess, as the UI needs to know it.
///
/// No financial figures live here; accounts arrive in later steps.
class Mess {
  const Mess({
    required this.id,
    required this.name,
    this.address,
    this.description,
    this.code,
    this.myRole,
    this.myStatus = 'active',
  });

  final String id;
  final String name;
  final String? address;
  final String? description;

  /// Invitation code other members use to join. Issued by the
  /// backend only; the app never invents one.
  final String? code;

  /// The signed-in user's role in this mess, when known.
  final MessRole? myRole;

  /// 'active' or 'pending' (join request awaiting manager approval).
  final String myStatus;

  bool get isPending => myStatus == 'pending';
}

/// One member of a mess, as the UI needs to know them.
class MessMember {
  const MessMember({this.id = '', required this.name, required this.role});

  final String id;

  final String name;
  final MessRole role;
}
