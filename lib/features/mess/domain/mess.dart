/// Role of a user inside a mess.
///
/// - [owner]: created the mess; full control, including removing
///   members and closing the mess.
/// - [admin]: trusted member who can manage members, meals, bazar
///   and deposits, but cannot remove the owner or close the mess.
/// - [member]: regular member; sees accounts and records own meals.
enum MessRole {
  owner('মালিক'),
  admin('অ্যাডমিন'),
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
}
