import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/widgets/widgets.dart';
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
  });

  final Mess mess;
  final MessController controller;

  @override
  State<MessMembersScreen> createState() => _MessMembersScreenState();
}

class _MessMembersScreenState extends State<MessMembersScreen> {
  int _tab = 1; // 0 = list, 1 = add (panel opens on add)
  MessRole _role = MessRole.member;
  bool _saving = false;
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  bool _emailEdited = false;
  final String _fallbackSlug = 'member${1000 + Random().nextInt(9000)}';

  /// Default email from the name: latin slug, else member+digits.
  String _defaultEmail(String name) {
    final slug = name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '')
        .trim();
    return '${slug.isEmpty ? _fallbackSlug : slug}.miladda@gmail.com';
  }

  void _onNameChanged(String value) {
    if (_emailEdited) return;
    _emailController.text = value.trim().isEmpty ? '' : _defaultEmail(value);
  }

  @override
  void initState() {
    super.initState();
    widget.controller.loadMembers(widget.mess.id);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('মেম্বারের নাম দিন')));
      return;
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
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ListView(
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
                    onPressed: () => Navigator.of(context).pop(),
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
            Row(
              children: [
                Expanded(child: _pillTab(0, 'সকল মেম্বার লিস্ট')),
                const SizedBox(width: 12),
                Expanded(child: _pillTab(1, 'নতুন মেম্বার যুক্ত')),
              ],
            ),
            const SizedBox(height: 24),
            if (_tab == 0) _memberList() else _addForm(),
          ],
        ),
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
        const SizedBox(height: 20),
        _label('মেম্বারের ইমেইল এড্রেস'),
        _field(
          controller: _emailController,
          hint: 'apu@gmail.com',
          keyboardType: TextInputType.emailAddress,
          suffixIcon: Icons.edit_outlined,
          onChanged: (_) => _emailEdited = true,
        ),
        const SizedBox(height: 10),
        const Text(
          'ইমেইল না থাকলেও চলবে, শুধু নাম দিলেই হবে। '
          'পরে এই email দিয়ে account খুললে মেস দেখতে পারবে।',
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
          'মেম্বারকে স্পেশাল পারমিশন দিতে হলে ম্যানেজার প্যানেল থেকে '
          'পারমিশন সেট করুন',
          style: TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
        ),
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
              _saving ? 'যোগ হচ্ছে...' : 'মেম্বার যুক্ত করুন',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
        ),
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

  Widget _memberList() {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final members = widget.controller.members;
        if (members.isEmpty) {
          return const Padding(
            padding: EdgeInsets.only(top: 40),
            child: Center(
              child: Text(
                'এখনো কোনো মেম্বার নেই',
                style: TextStyle(color: AppColors.textSecondary),
              ),
            ),
          );
        }
        return Column(
          children: [
            for (final member in members)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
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
                child: Row(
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
              ),
          ],
        );
      },
    );
  }
}
