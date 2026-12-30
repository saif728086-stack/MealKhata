import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/invite_share.dart';
import '../../../core/live_refresh.dart';
import '../../../core/motion.dart';
import '../../../core/widgets/widgets.dart';
import '../../accounts/presentation/accounts_controller.dart';
import '../domain/mess.dart';
import 'mess_controller.dart';

/// মেস মেম্বার: member list + add a member without a phone.
///
/// Matches Rayhan's reference (2026-12-28): back box, pill tabs
/// "সকল মেম্বার লিস্ট" | "নতুন মেম্বার যুক্ত", name + optional email,
/// role chips, big orange button. Cream/orange theme.
class MessMembersScreen extends StatefulWidget {
  const MessMembersScreen({
    super.key,
    required this.mess,
    required this.controller,
    this.accountsController,
    this.initialTab = 0,
  });

  final Mess mess;
  final MessController controller;
  final AccountsController? accountsController;
  final int initialTab;

  @override
  State<MessMembersScreen> createState() => _MessMembersScreenState();
}

class _MessMembersScreenState extends State<MessMembersScreen> {
  final ValueNotifier<bool> _dirty = ValueNotifier(false);

  @override
  void dispose() {
    _dirty.dispose();
    super.dispose();
  }

  Future<void> _back() async {
    if (_dirty.value) {
      final leave = await confirmDiscardChanges(context);
      if (!leave || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ListView(
          key: const PageStorageKey('mess-members'),
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 28),
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x14292524),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: IconButton(
                    icon: const Icon(
                      Icons.arrow_back,
                      color: AppColors.textBlack,
                    ),
                    onPressed: _back,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'মেস মেম্বার',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 21,
                          height: 1.3,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textBlack,
                        ),
                      ),
                      // Mess name subtitle: allow 2 lines with
                      // proper Bengali line height so it is
                      // never clipped by the header row.
                      Text(
                        widget.mess.name,
                        maxLines: 2,
                        softWrap: true,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          height: 1.45,
                          color: AppColors.textBlack,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            MessMembersBody(
              mess: widget.mess,
              controller: widget.controller,
              accountsController: widget.accountsController,
              initialTab: widget.initialTab,
              dirtyNotifier: _dirty,
            ),
          ],
        ),
      ),
    );
  }
}

/// Tabs + member cards + add form. Embedded in mess details hub
/// (showInvite false there, header card already has the link).
class MessMembersBody extends StatefulWidget {
  const MessMembersBody({
    super.key,
    required this.mess,
    required this.controller,
    this.accountsController,
    this.showInvite = true,
    this.showTabs = true,
    this.initialTab = 0,
    this.dirtyNotifier,
  });

  final Mess mess;
  final MessController controller;
  final AccountsController? accountsController;
  final bool showInvite;
  final bool showTabs;
  final int initialTab;

  /// Reports unsaved add-form input to the hosting screen so its
  /// back button can ask before leaving.
  final ValueNotifier<bool>? dirtyNotifier;

  @override
  State<MessMembersBody> createState() => _MessMembersBodyState();
}

class _MessMembersBodyState extends State<MessMembersBody> {
  late int _tab = widget.initialTab;
  MessRole _role = MessRole.member;
  bool _saving = false;
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  bool _emailEdited = false;
  bool _nameTouched = false;
  final Set<String> _permissionBusy = {};
  final _live = LiveRefresher();
  final Set<String> _pendingBusy = {};
  final String _fallbackSlug = 'member${1000 + Random().nextInt(9000)}';

  String _defaultEmail(String name) {
    final slug = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '')
        .trim();
    return '${slug.isEmpty ? _fallbackSlug : slug}@miladda.rayhanabedin.tech';
  }

  void _onNameChanged(String value) {
    _nameTouched = true;
    setState(() {});
    if (_emailEdited) return;
    _emailController.text = value.trim().isEmpty ? '' : _defaultEmail(value);
  }

  /// Add-member form has unsaved input.
  bool get _isDirty =>
      _nameController.text.trim().isNotEmpty ||
      _emailEdited ||
      _role != MessRole.member;

  /// Why the add button is disabled, or null when it can save.
  String? get _disabledReason {
    if (_saving) return 'যোগ হচ্ছে...';
    if (_nameController.text.trim().isEmpty) return 'নাম লিখুন';
    if (_emailError != null) return 'সঠিক email লিখুন';
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.controller.loadMembers(widget.mess.id);
      if (widget.mess.myRole == MessRole.manager) {
        widget.controller.loadPendingMembers(widget.mess.id);
      }
    });
    // Latest members/pending/permission while open; the
    // add form's typed text is never touched.
    _live.start(() async {
      if (_saving || _permissionBusy.isNotEmpty || _pendingBusy.isNotEmpty) {
        return;
      }
      await widget.controller.loadMembers(widget.mess.id);
      if (widget.mess.myRole == MessRole.manager) {
        await widget.controller.loadPendingMembers(widget.mess.id);
      }
    });
  }

  @override
  void dispose() {
    _live.dispose();
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  /// A manually entered real email gives that account holder
  /// access to this mess, so confirm before adding.
  Future<bool> _confirmRealEmail(String email) {
    return showConfirmDialog(
      context,
      icon: Icons.mark_email_read_outlined,
      title: 'আসল email দিচ্ছেন?',
      detail: email,
      warning: 'এই email-এর account যার, সে এই মেসে ঢুকতে পারবে এবং সদস্যের হিসাব তার account-এ চলে যাবে। নিশ্চিত হলেই যোগ করুন।',
      confirmLabel: 'যোগ করুন',
    );
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      showCompactSnackBar(context, message: 'মেম্বারের নাম দিন');
      return;
    }
    final email = _emailController.text.trim();
    final lowerEmail = email.toLowerCase();
    final isRealEmail =
        email.isNotEmpty &&
        !lowerEmail.endsWith('.invalid') &&
        !lowerEmail.endsWith('@miladda.rayhanabedin.tech');
    if (_emailEdited && isRealEmail) {
      final confirmed = await _confirmRealEmail(email);
      if (!confirmed || !mounted) return;
    }
    setState(() => _saving = true);
    final ok = await widget.controller.addOfflineMember(
      widget.mess.id,
      name,
      email: _emailController.text,
      role: _role,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    showCompactSnackBar(
      context,
      message: ok
          ? 'মেম্বার যুক্ত হয়েছে'
          : (widget.controller.errorMessage ?? 'কাজটি হয়নি'),
    );
    if (ok) {
      _nameController.clear();
      _emailController.clear();
      _emailEdited = false;
      setState(() {
        _role = MessRole.member;
        _tab = 0;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dirty = _tab == 1 && _isDirty;
    if (widget.dirtyNotifier != null && widget.dirtyNotifier!.value != dirty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.dirtyNotifier!.value = dirty;
      });
    }
    return UnsavedChangesGuard(
      isDirty: () => _tab == 1 && _isDirty,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.showTabs) ...[
            Row(
              children: [
                Expanded(child: _pillTab(0, 'সকল মেম্বার লিস্ট')),
                const SizedBox(width: 12),
                Expanded(child: _pillTab(1, 'নতুন মেম্বার যুক্ত')),
              ],
            ),
            const SizedBox(height: 24),
          ],
          if (_tab == 0) _memberList() else _addForm(),
        ],
      ),
    );
  }

  Widget _pillTab(int index, String label) {
    final selected = _tab == index;
    return Material(
      color: selected ? AppColors.primary : Colors.white,
      borderRadius: BorderRadius.circular(999),
      elevation: selected ? 6 : 1,
      shadowColor: AppColors.primary.withValues(alpha: 0.45),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => setState(() => _tab = index),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 15),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : AppColors.textBlack,
            ),
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 15.5,
        fontWeight: FontWeight.w700,
        color: AppColors.textBlack,
      ),
    ),
  );

  Widget _field({
    required TextEditingController controller,
    required String hint,
    TextInputType? keyboardType,
    ValueChanged<String>? onChanged,
    IconData? suffixIcon,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D292524),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 16, color: AppColors.textBlack),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Color(0xFFA8A29E)),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 18,
          ),
          suffixIcon: suffixIcon == null
              ? null
              : Icon(suffixIcon, color: AppColors.primary, size: 20),
        ),
      ),
    );
  }

  Widget _fieldError(String? message) => message == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 8, left: 4),
          child: Text(
            message,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.error,
            ),
          ),
        );

  String? get _nameError => _nameTouched && _nameController.text.trim().isEmpty
      ? 'মেম্বারের নাম লিখুন'
      : null;

  String? get _emailError {
    if (!_emailEdited) return null;
    final email = _emailController.text.trim();
    if (email.isEmpty) return null;
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
    return ok ? null : 'সঠিক email লিখুন';
  }

  Widget _addForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('মেম্বারের নাম'),
        _field(
          controller: _nameController,
          hint: 'Md Karim',
          onChanged: _onNameChanged,
        ),
        _fieldError(_nameError),
        const SizedBox(height: 20),
        _label('মেম্বারের ইমেইল এড্রেস'),
        _field(
          controller: _emailController,
          hint: 'apu@gmail.com',
          keyboardType: TextInputType.emailAddress,
          suffixIcon: Icons.edit_outlined,
          onChanged: (_) => setState(() => _emailEdited = true),
        ),
        _fieldError(_emailError),
        const SizedBox(height: 10),
        const Text(
          'নাম দিলেই default email বসবে, এটা কারো আসল email নয়। '
          'সদস্যের আসল email জানা থাকলে নিজে লিখে দিন।',
          style: TextStyle(fontSize: 13.5, color: AppColors.textBlack),
        ),
        const SizedBox(height: 24),
        _label('উক্ত মেম্বারের ভূমিকা কি?'),
        Row(
          children: [
            _roleChip(MessRole.manager, 'ম্যানেজার'),
            const SizedBox(width: 12),
            _roleChip(MessRole.member, 'মেম্বার'),
          ],
        ),
        const SizedBox(height: 14),
        const Text(
          'মেম্বারকে স্পেশাল পারমিশন দিতে হলে সকল মেম্বার লিস্ট থেকে '
          'পারমিশন সেট করুন',
          style: TextStyle(fontSize: 13.5, color: AppColors.textBlack),
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _disabledReason == null ? _save : null,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              elevation: 8,
              shadowColor: AppColors.primary.withValues(alpha: 0.45),
              padding: const EdgeInsets.symmetric(vertical: 18),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            child: Text(
              _saving ? 'যোগ হচ্ছে...' : 'মেম্বার যুক্ত করুন',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        if (_disabledReason != null && !_saving)
          DisabledReason(reason: _disabledReason!),
      ],
    );
  }

  Widget _roleChip(MessRole role, String label) {
    final selected = _role == role;
    return Material(
      color: selected ? AppColors.textBlack : Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => setState(() => _role = role),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppColors.textBlack : const Color(0xFFD6D3D1),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : AppColors.textBlack,
            ),
          ),
        ),
      ),
    );
  }

  bool get _isManager => widget.mess.myRole == MessRole.manager;

  void _snack(String text) {
    if (mounted) {
      showCompactSnackBar(context, message: text);
    }
  }

  Future<void> _removeMember(MessMember member) async {
    final accounts = widget.accountsController;
    if (accounts == null) return;
    final yes = await showConfirmDialog(
      context,
      icon: Icons.person_remove_outlined,
      iconColor: AppColors.error,
      iconBackground: AppColors.errorSoft,
      title: 'সদস্য সরাবেন?',
      detail: member.name,
      warning: 'এই সদস্য মেস থেকে বাদ যাবে।',
      cancelLabel: 'না',
      confirmLabel: 'সরান',
      confirmColor: AppColors.error,
    );
    if (yes != true) return;
    final ok = await accounts.removeMember(widget.mess.id, member.id);
    if (ok) await widget.controller.loadMembers(widget.mess.id);
    _snack(
      ok ? 'সদস্য সরানো হয়েছে' : (accounts.errorMessage ?? 'কাজটি হয়নি'),
    );
  }

  Future<void> _toggleRole(MessMember member) async {
    final accounts = widget.accountsController;
    if (accounts == null) return;
    final toManager = member.role != MessRole.manager;
    final yes = await showConfirmDialog(
      context,
      icon: Icons.workspace_premium_outlined,
      title: toManager ? 'ম্যানেজার করবেন?' : 'সদস্য করবেন?',
      detail: member.name.isEmpty ? 'সদস্য' : member.name,
      warning: toManager
          ? 'ম্যানেজার হলে হিসাব যোগ, সদস্য ব্যবস্থাপনা সব করতে পারবে।'
          : 'সাধারণ সদস্য হয়ে যাবে, ম্যানেজারের ক্ষমতা থাকবে না।',
      confirmLabel: toManager ? 'ম্যানেজার করুন' : 'সদস্য করুন',
    );
    if (!yes) return;
    final ok = await accounts.setMemberRole(
      widget.mess.id,
      member.id,
      toManager ? 'manager' : 'member',
    );
    if (ok) await widget.controller.loadMembers(widget.mess.id);
    _snack(
      ok
          ? (toManager ? 'ম্যানেজার করা হয়েছে' : 'সদস্য করা হয়েছে')
          : (accounts.errorMessage ?? 'কাজটি হয়নি'),
    );
  }

  /// Edit sheet: name + email (offline) / email read-only
  /// (real account) + role ম্যানেজার/সদস্য. Manager only; the
  /// server enforces the same in update_mess_member.
  Future<void> _editMember(MessMember member) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (_) => _EditMemberSheet(
        member: member,
        onSave: (name, email, role) => widget.controller.updateMember(
          widget.mess.id,
          member.id,
          name: name,
          email: email,
          role: role,
        ),
        errorMessage: () => widget.controller.errorMessage,
      ),
    );
    if (saved == true) _snack('সদস্যের তথ্য আপডেট হয়েছে');
  }

  Widget _card({required Widget child}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D292524),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  /// Pending join request: avatar + name on one line, then the
  /// approve/reject buttons in their own row. (The old single-row
  /// layout squeezed the name into a vertical strip because the
  /// theme button minimum width is infinite.)
  Widget _pendingCard(MessMember member) {
    final busy = _pendingBusy.contains(member.id);
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              UserAvatar(
                name: member.name,
                avatarUrl: member.avatarUrl,
                radius: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.name.isEmpty ? 'সদস্য' : member.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textBlack,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'মেসে যোগ দিতে চায়',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textBlack,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: FilledButton.icon(
                    onPressed: busy
                        ? null
                        : () => _decidePending(member, approve: true),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    icon: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_rounded, size: 19),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('অনুমোদন করুন', maxLines: 1, softWrap: false),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () => _decidePending(member, approve: false),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      backgroundColor: AppColors.errorSoft,
                      side: const BorderSide(color: AppColors.error),
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 19),
                    label: const FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('বাতিল করুন', maxLines: 1, softWrap: false),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _decidePending(
    MessMember member, {
    required bool approve,
  }) async {
    final yes = await showConfirmDialog(
      context,
      icon: approve ? Icons.person_add_alt_1_outlined : Icons.close_rounded,
      iconColor: approve ? AppColors.success : AppColors.error,
      iconBackground: approve ? const Color(0xFFDCFCE7) : AppColors.errorSoft,
      title: approve ? 'অনুমোদন করবেন?' : 'অনুরোধ বাতিল করবেন?',
      detail: member.name.isEmpty ? 'সদস্য' : member.name,
      warning: approve
          ? 'মেসের সদস্য হয়ে হিসাব দেখতে পারবে।'
          : 'এই অনুরোধ বাতিল হয়ে যাবে।',
      confirmLabel: approve ? 'অনুমোদন করুন' : 'বাতিল করুন',
      confirmColor: approve ? AppColors.success : AppColors.error,
    );
    if (!yes || !mounted) return;
    setState(() => _pendingBusy.add(member.id));
    final ok = approve
        ? await widget.controller.approveMember(widget.mess.id, member.id)
        : await widget.controller.rejectMember(widget.mess.id, member.id);
    if (!mounted) return;
    setState(() => _pendingBusy.remove(member.id));
    _snack(
      ok
          ? (approve ? 'অনুমোদন হয়েছে' : 'অনুরোধ বাতিল হয়েছে')
          : (widget.controller.errorMessage ?? 'কাজটি হয়নি'),
    );
  }

  Widget _memberList() {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final members = widget.controller.members;
        final pending = _isManager
            ? widget.controller.pendingMembers
            : const <MessMember>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.controller.errorMessage != null && members.isEmpty) ...[
              ErrorState(
                title: 'সদস্য আনা যায়নি',
                message: widget.controller.errorMessage!,
                onRetry: () => widget.controller.loadMembers(widget.mess.id),
              ),
              const SizedBox(height: 20),
            ],
            if (widget.showInvite && widget.mess.code != null)
              // Share sheet first, small copy button beside it.
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => shareInviteLink(
                        context,
                        messName: widget.mess.name,
                        code: widget.mess.code!,
                      ),
                      icon: const Icon(Icons.share_outlined),
                      label: const Text('যোগ দেওয়ার লিংক পাঠান'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryDark,
                        side: const BorderSide(color: AppColors.primary),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  IconButton.outlined(
                    tooltip: 'লিংক কপি করুন',
                    onPressed: () => copyInviteLink(context, widget.mess.code!),
                    icon: const Icon(Icons.link),
                    style: IconButton.styleFrom(
                      foregroundColor: AppColors.primaryDark,
                      side: const BorderSide(color: AppColors.primary),
                      padding: const EdgeInsets.all(14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                ],
              ),
            if (pending.isNotEmpty) ...[
              const SizedBox(height: 20),
              _label('যোগ দেওয়ার অনুরোধ (${pending.length})'),
              for (final member in pending) _pendingCard(member),
            ],
            const SizedBox(height: 20),
            if (members.isEmpty &&
                (!widget.controller.hasLoadedMembers ||
                    widget.controller.isLoadingMembers))
              const ListSkeleton(count: 4)
            else if (members.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 20),
                child: Center(
                  child: Text(
                    'এখনো কোনো মেম্বার নেই',
                    style: TextStyle(color: AppColors.textBlack),
                  ),
                ),
              ),
            for (final member in members) _memberCard(member),
          ],
        );
      },
    );
  }

  Widget _actionChip({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: AppColors.textBlack),
              const SizedBox(width: 5),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textBlack,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One tap never grants/revokes directly: confirm first.
  Future<bool> _confirmPermission(MessMember member, {required bool grant}) {
    final name = member.name.isEmpty ? 'এই সদস্য' : member.name;
    return showConfirmDialog(
      context,
      icon: grant ? Icons.lock_open_rounded : Icons.lock_rounded,
      iconColor: grant ? AppColors.success : AppColors.primaryDark,
      iconBackground: grant ? const Color(0xFFDCFCE7) : AppColors.primarySoft,
      neonGlow: true,
      title: grant
          ? 'হিসাব যোগ করার অনুমতি দিতে চান?'
          : 'হিসাব যোগ করার অনুমতি বাতিল করবেন?',
      detail: name,
      warning: grant
          ? 'মিল/জমা/বাজার/খরচ যোগ করতে পারবে।'
          : 'শুধু হিসাব দেখতে পারবে, যোগ করতে পারবে না।',
      confirmLabel: grant ? 'অনুমতি দিন' : 'বাতিল করুন',
      confirmColor: grant ? AppColors.success : AppColors.primary,
    );
  }

  /// হিসাব যোগ করার অনুমতি: neon lock toggle chip. Green glow +
  /// open lock when the member may add entries, orange glow +
  /// closed lock when they can only view. One tap never grants
  /// directly — cream/orange confirm popup first.
  Widget _permissionChip(MessMember member) {
    final on = member.canAdd;
    final busy = _permissionBusy.contains(member.id);
    final bg = on ? const Color(0xFFDCFCE7) : AppColors.background;
    final border = on
        ? AppColors.success.withValues(alpha: 0.45)
        : AppColors.primaryLight;
    final iconBg = on ? AppColors.success : AppColors.primarySoft;
    final iconColor = on ? Colors.white : AppColors.primaryDark;
    final titleColor = on ? const Color(0xFF166534) : AppColors.textBlack;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: busy
            ? null
            : () async {
                final confirmed = await _confirmPermission(member, grant: !on);
                if (!confirmed || !mounted) return;
                setState(() => _permissionBusy.add(member.id));
                final ok = await widget.controller.setMemberCanAdd(
                  widget.mess.id,
                  member.id,
                  !on,
                );
                if (!mounted) return;
                setState(() => _permissionBusy.remove(member.id));
                // Show the real reason on failure (manager_only,
                // member_not_found, database update missing...)
                // instead of a generic 'কাজটি হয়নি' that hid why
                // the toggle errored (Rayhan, 2026-12-31).
                _snack(
                  ok
                      ? (!on
                            ? 'হিসাব যোগ করার অনুমতি দেওয়া হয়েছে'
                            : 'হিসাব যোগ করার অনুমতি বাতিল হয়েছে')
                      : (widget.controller.errorMessage ?? 'কাজটি হয়নি'),
                );
              },
        child: AnimatedContainer(
          duration: durationOrZero(context, const Duration(milliseconds: 280)),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border, width: 1.2),
            boxShadow: neonGlowShadows(
              on ? AppColors.success : AppColors.primary,
              strength: 0.55,
            ),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: durationOrZero(
                  context,
                  const Duration(milliseconds: 280),
                ),
                curve: Curves.easeOut,
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
                  boxShadow: neonGlowShadows(
                    on ? AppColors.success : AppColors.primary,
                    strength: on ? 0.9 : 0.7,
                  ),
                ),
                child: busy
                    ? const Padding(
                        padding: EdgeInsets.all(9),
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: AppColors.primaryDark,
                        ),
                      )
                    : AnimatedSwitcher(
                        duration: durationOrZero(
                          context,
                          const Duration(milliseconds: 220),
                        ),
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(
                              scale: animation,
                              child: FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                            ),
                        child: Icon(
                          on ? Icons.lock_open_rounded : Icons.lock_rounded,
                          key: ValueKey(on),
                          size: 19,
                          color: iconColor,
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AnimatedSwitcher(
                      duration: durationOrZero(
                        context,
                        const Duration(milliseconds: 220),
                      ),
                      child: Text(
                        'হিসাব যোগ করার অনুমতি',
                        key: ValueKey(on),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                    ),
                    Text(
                      on
                          ? 'মিল/জমা/বাজার/খরচ যোগ করতে পারবে'
                          : 'শুধু হিসাব দেখতে পারবে, যোগ করতে পারবে না',
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.35,
                        color: AppColors.textBlack,
                      ),
                    ),
                  ],
                ),
              ),
              NeonToggleSwitch(
                key: Key('permission-neon-toggle-${member.id}'),
                value: on,
                onIcon: Icons.lock_open_rounded,
                offIcon: Icons.lock_rounded,
                busy: busy,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _memberCard(MessMember member) {
    return _card(
      child: Column(
        children: [
          Row(
            children: [
              UserAvatar(
                name: member.name,
                avatarUrl: member.avatarUrl,
                radius: 21,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.name.isEmpty ? 'সদস্য' : member.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textBlack,
                      ),
                    ),
                    Text(
                      member.email == null || member.email!.isEmpty
                          ? member.role.labelBn
                          : '${member.role.labelBn} • ${member.email}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textBlack,
                      ),
                    ),
                    // At a glance on the card, for everyone:
                    // who holds হিসাব যোগের অনুমতি. Only the
                    // manager sees the toggle below to change
                    // it (Rayhan, 2026-12-31).
                    if (member.canAdd && member.role != MessRole.manager) ...[
                      const SizedBox(height: 5),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFDCFCE7),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: AppColors.success.withValues(alpha: 0.45),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock_open_rounded,
                                size: 12,
                                color: Color(0xFF166534),
                              ),
                              SizedBox(width: 4),
                              Text(
                                'হিসাব যোগের অনুমতি আছে',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF166534),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (member.isOffline)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'ফোন নেই',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
              if (_isManager)
                IconButton(
                  icon: const Icon(
                    Icons.edit_outlined,
                    color: AppColors.primaryDark,
                  ),
                  tooltip: 'এডিট করুন',
                  onPressed: () => _editMember(member),
                ),
            ],
          ),
          if (_isManager && member.role != MessRole.manager) ...[
            const SizedBox(height: 12),
            _permissionChip(member),
          ],
          if (_isManager) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _actionChip(
                    icon: Icons.edit_outlined,
                    label: 'এডিট',
                    color: AppColors.primarySoft,
                    onTap: () => _editMember(member),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _actionChip(
                    icon: Icons.workspace_premium_outlined,
                    label: member.role == MessRole.manager
                        ? 'সদস্য করুন'
                        : 'ম্যানেজার করুন',
                    color: const Color(0xFFEDE9FF),
                    onTap: () => _toggleRole(member),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _actionChip(
                    icon: Icons.person_remove_outlined,
                    label: 'সরান',
                    color: const Color(0xFFFFE4E6),
                    onTap: () => _removeMember(member),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Bottom sheet to edit one member. Offline member: name,
/// email and role editable. Real account: name and role only,
/// email shown read-only with a note (it is the account's own
/// email; the server ignores any change).
class _EditMemberSheet extends StatefulWidget {
  const _EditMemberSheet({
    required this.member,
    required this.onSave,
    required this.errorMessage,
  });

  final MessMember member;
  final Future<bool> Function(String name, String? email, MessRole role) onSave;
  final String? Function() errorMessage;

  @override
  State<_EditMemberSheet> createState() => _EditMemberSheetState();
}

class _EditMemberSheetState extends State<_EditMemberSheet> {
  late final _nameController = TextEditingController(text: widget.member.name);
  late final _emailController = TextEditingController(
    text: widget.member.email ?? '',
  );
  late MessRole _role = widget.member.role;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  String? get _validationError {
    if (_nameController.text.trim().isEmpty) return 'মেম্বারের নাম লিখুন';
    if (widget.member.isOffline) {
      final email = _emailController.text.trim();
      if (email.isNotEmpty &&
          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
        return 'সঠিক email লিখুন';
      }
    }
    return null;
  }

  Future<void> _save() async {
    final validation = _validationError;
    if (validation != null) {
      setState(() => _error = validation);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await widget.onSave(
      _nameController.text.trim(),
      widget.member.isOffline ? _emailController.text.trim() : null,
      _role,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _error = widget.errorMessage() ?? 'কাজটি হয়নি');
    }
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 15.5,
        fontWeight: FontWeight.w700,
        color: AppColors.textBlack,
      ),
    ),
  );

  Widget _field({
    required TextEditingController controller,
    required String hint,
    TextInputType? keyboardType,
    bool readOnly = false,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: readOnly ? AppColors.background : Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D292524),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        readOnly: readOnly,
        onChanged: (_) => setState(() => _error = null),
        style: const TextStyle(fontSize: 16, color: AppColors.textBlack),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: Color(0xFFA8A29E)),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 18,
          ),
          suffixIcon: readOnly
              ? const Icon(Icons.lock_outline, size: 19)
              : null,
        ),
      ),
    );
  }

  Widget _roleChip(MessRole role, String label) {
    final selected = _role == role;
    return Material(
      color: selected ? AppColors.textBlack : Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => setState(() => _role = role),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppColors.textBlack : const Color(0xFFD6D3D1),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : AppColors.textBlack,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final member = widget.member;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        18,
        18,
        18,
        18 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                UserAvatar(
                  name: member.name,
                  avatarUrl: member.avatarUrl,
                  radius: 22,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'সদস্য এডিট করুন',
                    maxLines: 2,
                    softWrap: true,
                    style: TextStyle(
                      fontSize: 19,
                      height: 1.35,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textBlack,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: _saving
                      ? null
                      : () => Navigator.of(context).pop(false),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _label('মেম্বারের নাম'),
            _field(controller: _nameController, hint: 'Md Karim'),
            const SizedBox(height: 20),
            _label('মেম্বারের ইমেইল এড্রেস'),
            _field(
              controller: _emailController,
              hint: member.isOffline ? 'apu@gmail.com' : 'account-এর email',
              keyboardType: TextInputType.emailAddress,
              readOnly: !member.isOffline,
            ),
            const SizedBox(height: 10),
            Text(
              member.isOffline
                  ? 'default email কারো আসল email নয়। সদস্যের আসল '
                        'email জানা থাকলে লিখে দিন, তিনি account খুললে '
                        'হিসাব তার account-এ চলে যাবে।'
                  : 'এটি তার account-এর email, এখান থেকে বদলানো যাবে না।',
              style: const TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: AppColors.textBlack,
              ),
            ),
            const SizedBox(height: 24),
            _label('ভূমিকা'),
            Row(
              children: [
                _roleChip(MessRole.manager, 'ম্যানেজার'),
                const SizedBox(width: 12),
                _roleChip(MessRole.member, 'সদস্য'),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.45,
                  fontWeight: FontWeight.w600,
                  color: AppColors.error,
                ),
              ),
            ],
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 8,
                  shadowColor: AppColors.primary.withValues(alpha: 0.45),
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                child: Text(
                  _saving ? 'সেভ হচ্ছে...' : 'সেভ করুন',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
