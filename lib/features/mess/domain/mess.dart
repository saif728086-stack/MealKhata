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
    this.myCanAdd = false,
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

  /// Manager granted this member special permission to add
  /// entries like a manager (free premium feature, 2026-12-28).
  final bool myCanAdd;

  bool get isManager => myRole == MessRole.manager;

  /// May add meal/bazar/deposit/expense entries.
  bool get canAddEntries => isManager || myCanAdd;
}

/// One member of a mess, as the UI needs to know them.
class MessMember {
  const MessMember({
    this.id = '',
    required this.name,
    required this.role,
    this.canAdd = false,
    this.avatarUrl,
    this.isOffline = false,
    this.email,
  });

  final String id;

  final String name;
  final MessRole role;

  /// Special permission to add entries like a manager.
  final bool canAdd;

  /// Profile picture URL, when the member set one.
  final String? avatarUrl;

  /// Member without a phone/account, added by name only.
  final bool isOffline;

  /// Optional contact email (offline members may have one).
  final String? email;
}

/// One meal request: a member asks for meal on/off on a date,
/// the manager approves or rejects (free premium feature).
class MealRequest {
  const MealRequest({
    required this.id,
    required this.messId,
    required this.userId,
    required this.requesterName,
    required this.date,
    required this.mealOn,
    this.quantity = 1,
    this.note,
    this.status = 'pending',
    this.requesterAvatarUrl,
  });

  final String id;
  final String messId;
  final String userId;
  final String requesterName;
  final DateTime date;

  /// true = meal চালু, false = meal বন্ধ.
  final bool mealOn;
  final double quantity;
  final String? note;

  /// 'pending' | 'approved' | 'rejected'
  final String status;
  final String? requesterAvatarUrl;

  bool get isPending => status == 'pending';
}
