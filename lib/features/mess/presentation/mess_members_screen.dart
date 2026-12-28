import 'dart:math';

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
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
                      color: Color(0xFF1C1917),
                    ),
                    onPressed: _back,
                  ),
                ),
                const SizedBox(width: 14),
                const Text(
                  'মেস মেম্বার',
                  style: TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1C1917),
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
  final Set<String> _pendingBusy = {};
  final String _fallbackSlug = 'member${1000 + Random().nextInt(9000)}';

  String _defaultEmail(String name) {
    final slug = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '')
        .trim();
    return '${slug.isEmpty ? _fallbackSlug : slug}@miladda.invalid';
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
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  /// A manually entered real email gives that account holder
  /// access to this mess, so confirm before adding.
  Future<bool> _confirmRealEmail(String email) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text(
          'আসল email দিচ্ছেন?',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Color(0xFF1C1917),
          ),
        ),
        content: Text(
          '$email এই email-এর account যার, সে এই মেসে ঢুকতে পারবে '
          'এবং সদস্যের হিসাব তার account-এ চলে যাবে। '
          'নিশ্চিত হলেই যোগ করুন।',
          style: const TextStyle(
            fontSize: 14.5,
            height: 1.45,
            color: AppColors.textSecondary,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1C1917),
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'বাতিল',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'যোগ করুন',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('মেম্বারের নাম দিন')));
      return;
    }
    final email = _emailController.text.trim();
    final isRealEmail =
        email.isNotEmpty && !email.toLowerCase().endsWith('.invalid');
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'মেম্বার যুক্ত হয়েছে'
              : (widget.controller.errorMessage ?? 'কাজটি হয়নি'),
        ),
      ),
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
              color: selected ? Colors.white : const Color(0xFF1C1917),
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
        color: Color(0xFF1C1917),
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
        style: const TextStyle(fontSize: 16, color: Color(0xFF1C1917)),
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
          style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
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
          style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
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
      color: selected ? const Color(0xFF1C1917) : Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => setState(() => _role = role),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? const Color(0xFF1C1917)
                  : const Color(0xFFD6D3D1),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : const Color(0xFF1C1917),
            ),
          ),
        ),
      ),
    );
  }

  bool get _isManager => widget.mess.myRole == MessRole.manager;

  void _snack(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> _copyInvite() async {
    await Clipboard.setData(
      ClipboardData(
        text: 'https://miladda.rayhanabedin.tech/join/${widget.mess.code}',
      ),
    );
    _snack('Link কপি হয়েছে');
  }

  Future<void> _removeMember(MessMember member) async {
    final accounts = widget.accountsController;
    if (accounts == null) return;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('সদস্য সরাবেন?'),
        content: Text('${member.name} মেস থেকে বাদ যাবে।'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('না'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('সরান'),
          ),
        ],
      ),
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
                        color: Color(0xFF1C1917),
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'মেসে যোগ দিতে চায়',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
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
                child: FilledButton.icon(
                  onPressed: busy
                      ? null
                      : () => _decidePending(member, approve: true),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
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
                  label: const Text('অনুমোদন করুন'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: busy
                      ? null
                      : () => _decidePending(member, approve: false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    backgroundColor: AppColors.errorSoft,
                    side: const BorderSide(color: AppColors.error),
                    minimumSize: const Size(0, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  icon: const Icon(Icons.close_rounded, size: 19),
                  label: const Text('বাতিল করুন'),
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
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _copyInvite,
                  icon: const Icon(Icons.link),
                  label: Text(
                    'যোগ দেওয়ার link কপি করুন (কোড: ${widget.mess.code})',
                  ),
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
            if (pending.isNotEmpty) ...[
              const SizedBox(height: 20),
              _label('যোগ দেওয়ার অনুরোধ (${pending.length})'),
              for (final member in pending) _pendingCard(member),
            ],
            const SizedBox(height: 20),
            if (members.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 20),
                child: Center(
                  child: Text(
                    'এখনো কোনো মেম্বার নেই',
                    style: TextStyle(color: AppColors.textSecondary),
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: const Color(0xFF1C1917)),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1C1917),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One tap never grants/revokes directly: confirm first.
  Future<bool> _confirmPermission(
    MessMember member, {
    required bool grant,
  }) async {
    final name = member.name.isEmpty ? 'এই সদস্য' : member.name;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: grant ? const Color(0xFFDCFCE7) : AppColors.primarySoft,
                shape: BoxShape.circle,
              ),
              child: Icon(
                grant ? Icons.check_rounded : Icons.lock_outline,
                color: grant ? AppColors.success : AppColors.primaryDark,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                grant ? 'অনুমতি দিতে চান?' : 'অনুমতি বাতিল করবেন?',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF1C1917),
                ),
              ),
            ),
          ],
        ),
        content: Text(
          grant
              ? '$name ম্যানেজারের মতো মিল, বাজার, টাকা জমা আর অন্যান্য খরচের হিসাব যোগ করতে পারবে।'
              : '$name আর হিসাব যোগ করতে পারবে না, শুধু হিসাব দেখতে পারবে।',
          style: const TextStyle(
            fontSize: 14.5,
            height: 1.45,
            color: AppColors.textSecondary,
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF1C1917),
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'বাতিল',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  style: FilledButton.styleFrom(
                    backgroundColor: grant
                        ? AppColors.success
                        : AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    grant ? 'অনুমতি দিন' : 'বাতিল করুন',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    return result ?? false;
  }

  /// বিশেষ অনুমতি: a tappable chip instead of a plain switch.
  /// Green + check when the member may add entries, soft orange
  /// outline + lock when they can only view.
  Widget _permissionChip(MessMember member) {
    final on = member.canAdd;
    final busy = _permissionBusy.contains(member.id);
    final bg = on ? const Color(0xFFDCFCE7) : AppColors.background;
    final border = on
        ? AppColors.success.withValues(alpha: 0.45)
        : AppColors.primaryLight;
    final iconBg = on ? AppColors.success : AppColors.primarySoft;
    final iconColor = on ? Colors.white : AppColors.primaryDark;
    final titleColor = on ? const Color(0xFF166534) : const Color(0xFF1C1917);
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
                _snack(
                  ok
                      ? (!on
                            ? 'বিশেষ অনুমতি দেওয়া হয়েছে'
                            : 'বিশেষ অনুমতি বাতিল হয়েছে')
                      : 'কাজটি হয়নি',
                );
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border, width: 1.2),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOut,
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: iconBg,
                  shape: BoxShape.circle,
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
                        duration: const Duration(milliseconds: 220),
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(
                              scale: animation,
                              child: FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                            ),
                        child: Icon(
                          on ? Icons.check_rounded : Icons.lock_outline,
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
                      duration: const Duration(milliseconds: 220),
                      child: Text(
                        on
                            ? 'হিসাব যোগ করতে পারে'
                            : 'শুধু হিসাব দেখতে পারে — অনুমতি দিন',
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
                          ? 'বিশেষ অনুমতি চালু আছে, বন্ধ করতে চাপ দিন'
                          : 'বিশেষ অনুমতি বন্ধ আছে',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                on ? Icons.toggle_on_rounded : Icons.toggle_off_outlined,
                size: 26,
                color: on ? AppColors.success : AppColors.primaryLight,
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
                        color: Color(0xFF1C1917),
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
                        color: AppColors.textSecondary,
                      ),
                    ),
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
            ],
          ),
          if (_isManager && member.role != MessRole.manager) ...[
            const SizedBox(height: 12),
            _permissionChip(member),
          ],
          if (_isManager) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                _actionChip(
                  icon: Icons.workspace_premium_outlined,
                  label: member.role == MessRole.manager
                      ? 'সদস্য করুন'
                      : 'ম্যানেজার করুন',
                  color: const Color(0xFFEDE9FF),
                  onTap: () => _toggleRole(member),
                ),
                _actionChip(
                  icon: Icons.person_remove_outlined,
                  label: 'সরান',
                  color: const Color(0xFFFFE4E6),
                  onTap: () => _removeMember(member),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
