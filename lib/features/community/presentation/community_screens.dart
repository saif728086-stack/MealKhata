import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/live_refresh.dart';
import '../../../core/notification_deep_link.dart';
import '../../../core/network_error.dart';
import '../../../core/push_notifications.dart';
import '../../../core/utils/amount_format.dart';
import '../../../core/utils/bangla_date.dart';
import '../../../core/retry.dart';
import '../../../core/unread_counts.dart';
import '../../../core/widgets/bazar_confirm_dialog.dart';
import '../../../core/widgets/widgets.dart';
import '../../accounts/data/supabase_accounts_repository.dart';
import '../../accounts/domain/accounts.dart';
import '../../accounts/domain/notification_display.dart';
import '../../accounts/presentation/accounts_controller.dart';
import '../../mess/domain/mess.dart';
import '../../mess/presentation/mess_controller.dart';

SupabaseClient get _db => Supabase.instance.client;

Future<Map<String, String?>> _avatarUrls(List<dynamic> rows, String key) async {
  final ids = rows.map((r) => r[key] as String).toSet().toList();
  if (ids.isEmpty) return {};
  try {
    final profiles = await _db
        .from('profiles')
        .select('id, avatar_url')
        .inFilter('id', ids);
    return {
      for (final p in profiles) p['id'] as String: p['avatar_url'] as String?,
    };
  } catch (_) {
    return {};
  }
}

/// Stale-while-revalidate caches (screen load speed,
/// 2026-12-30): reopening duty/notice/chat shows the last
/// rows instantly while a silent refresh runs behind.
final Map<String, List<dynamic>> _dutyCache = {};
final Map<String, Map<String, String>> _dutyNameCache = {};
final Map<String, List<dynamic>> _noticeCache = {};
final Map<String, List<dynamic>> _chatCache = {};
final Map<String, Map<String, String>> _chatNameCache = {};
final Map<String, Map<String, String?>> _chatAvatarCache = {};

Future<Map<String, String>> _names(List<dynamic> rows, String key) async {
  final ids = rows.map((r) => r[key] as String).toSet().toList();
  if (ids.isEmpty) return {};
  final profiles = await _db
      .from('profiles')
      .select('id, full_name')
      .inFilter('id', ids);
  return {
    for (final p in profiles)
      p['id'] as String: (p['full_name'] ?? '') as String,
  };
}

String _time(String iso) => formatBanglaDateTimeText(iso);

/// Local calendar day of a chat timestamp, for date separators.
DateTime? _chatDay(dynamic iso) {
  final parsed = DateTime.tryParse(iso as String? ?? '');
  if (parsed == null) return null;
  final local = parsed.toLocal();
  return DateTime(local.year, local.month, local.day);
}

/// `আজ` / `গতকাল` / `28 ডিসেম্বর` (with year when not this year).
String _chatDayLabel(DateTime day) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  if (day == today) return 'আজ';
  if (day == today.subtract(const Duration(days: 1))) return 'গতকাল';
  return day.year == now.year
      ? formatBanglaDayMonth(day)
      : formatBanglaDate(day);
}

/// Small clock label shown inside a bubble, e.g. `7:30 অপরাহ্ণ`.
String _chatClock(dynamic iso) {
  final parsed = DateTime.tryParse(iso as String? ?? '');
  return parsed == null ? '' : formatBanglaTime(parsed);
}

/// Insert [emoji] at the cursor (replacing any selection).
void _insertEmoji(TextEditingController controller, String emoji) {
  final text = controller.text;
  final selection = controller.selection;
  final start = selection.isValid ? selection.start : text.length;
  final end = selection.isValid ? selection.end : text.length;
  controller.value = TextEditingValue(
    text: text.replaceRange(start, end, emoji),
    selection: TextSelection.collapsed(offset: start + emoji.length),
  );
}

const List<String> _chatEmojis = [
  '😀',
  '😂',
  '❤️',
  '👍',
  '🙏',
  '😢',
  '😮',
  '🎉',
  '🔥',
  '👌',
  '🍚',
  '🍛',
  '☕',
  '😴',
  '🤔',
  '👏',
];

/// Warm name colours so members are easy to tell apart.
Color _chatNameColor(String name) {
  const palette = [
    Color(0xFFEA580C),
    Color(0xFFB45309),
    Color(0xFF15803D),
    Color(0xFF0F766E),
    Color(0xFFB91C1C),
    Color(0xFFA16207),
  ];
  if (name.isEmpty) return palette.first;
  return palette[name.codeUnits.fold(0, (a, b) => a + b) % palette.length];
}

/// Faint dot pattern over the cream chat background.

/// Open accounting period start (created_at), so a new month
/// shows no previous-month duty/notice rows. Null = no open
/// period / lookup failed: caller keeps its old behaviour.
Future<String?> _openPeriodCreatedAt(String messId) async {
  try {
    final row = await _db
        .from('accounting_periods')
        .select('created_at')
        .eq('mess_id', messId)
        .eq('status', 'open')
        .maybeSingle();
    return row?['created_at'] as String?;
  } catch (_) {
    return null;
  }
}

class _ChatDotsPainter extends CustomPainter {
  const _ChatDotsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = AppColors.primary.withValues(alpha: 0.055);
    const gap = 26.0;
    for (var y = gap / 2; y < size.height; y += gap) {
      final row = (y / gap).floor();
      for (
        var x = gap / 2 + (row.isOdd ? gap / 2 : 0);
        x < size.width;
        x += gap
      ) {
        canvas.drawCircle(Offset(x, y), 1.6, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_ChatDotsPainter oldDelegate) => false;
}

/// Chat typing bar; padded by keyboard height so it always
/// stays visible above the keyboard.
class ChatInputBar extends StatefulWidget {
  const ChatInputBar({
    super.key,
    required this.controller,
    required this.onSend,
    this.sending = false,
  });
  final TextEditingController controller;
  final VoidCallback onSend;
  final bool sending;

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
  }

  @override
  void didUpdateWidget(ChatInputBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_refresh);
      widget.controller.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    _focusNode.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final hasText = widget.controller.text.trim().isNotEmpty;
    final canSend = hasText && !widget.sending;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFF3E8), AppColors.background],
          ),
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 30,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _chatEmojis.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 5),
                    itemBuilder: (context, i) {
                      final emoji = _chatEmojis[i];
                      return Material(
                        color: Colors.white,
                        shape: const CircleBorder(
                          side: BorderSide(color: AppColors.border),
                        ),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () {
                            _insertEmoji(widget.controller, emoji);
                            _focusNode.requestFocus();
                          },
                          child: SizedBox(
                            width: 30,
                            height: 30,
                            child: Center(
                              child: Text(
                                emoji,
                                style: const TextStyle(fontSize: 16),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 7),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(26),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x12000000),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: TextField(
                          controller: widget.controller,
                          focusNode: _focusNode,
                          minLines: 1,
                          maxLines: 4,
                          keyboardType: TextInputType.multiline,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            hintText: 'মেসেজ লিখুন...',
                            hintStyle: const TextStyle(
                              color: AppColors.textSecondary,
                            ),
                            filled: true,
                            fillColor: Colors.white,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(26),
                              borderSide: const BorderSide(
                                color: AppColors.border,
                              ),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(26),
                              borderSide: const BorderSide(
                                color: AppColors.border,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(26),
                              borderSide: const BorderSide(
                                color: AppColors.primary,
                                width: 1.4,
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Material(
                      // Always solid orange; empty text only
                      // dims it, never washes it out.
                      color: canSend
                          ? AppColors.primaryDark
                          : AppColors.primary.withValues(alpha: 0.55),
                      shape: const CircleBorder(),
                      elevation: 3,
                      shadowColor: const Color(0x33F97316),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: canSend ? widget.onSend : null,
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: widget.sending
                              ? const Padding(
                                  padding: EdgeInsets.all(14),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.4,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(
                                  Icons.send_rounded,
                                  color: Colors.white,
                                  size: 21,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Member chat for one mess.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.mess});
  final Mess mess;
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  List<dynamic> _rows = [];
  Map<String, String> _nameMap = {};
  Map<String, String?> _avatarMap = {};

  /// Reactions by message id: [{user_id, emoji}, ...].
  /// Empty until migration 00017 runs (load fails soft).
  Map<String, List<dynamic>> _reactions = {};
  dynamic _replyTo;
  RealtimeChannel? _channel;
  Timer? _pollTimer;
  bool _loading = true;
  String? _errorMessage;
  bool _chatMuted = false;
  bool _chatMuteBusy = false;

  @override
  void initState() {
    super.initState();
    // Opening chat clears its unread badge on home.
    UnreadCounts.markChatSeen(widget.mess.id);
    final cached = _chatCache[widget.mess.id];
    if (cached != null) {
      _rows = cached;
      _nameMap = _chatNameCache[widget.mess.id] ?? {};
      _avatarMap = _chatAvatarCache[widget.mess.id] ?? {};
      _loading = false;
    }
    _load();
    _subscribeRealtime();
    // Safety net until the realtime publication migration runs:
    // silently merge anything new every few seconds.
    _pollTimer = Timer.periodic(const Duration(seconds: 4), (_) => _pollNew());
    PushNotifications.chatMuted().then((muted) {
      if (mounted) setState(() => _chatMuted = muted);
    });
  }

  /// Neon bell toggle: one tap never mutes directly — cream/orange
  /// confirm popup first, same as the member permission lock.
  Future<void> _toggleChatMuted() async {
    if (_chatMuteBusy) return;
    final muted = !_chatMuted;
    _chatMuteBusy = true;
    final confirmed = await showConfirmDialog(
      context,
      icon: muted
          ? Icons.notifications_off_rounded
          : Icons.notifications_active_rounded,
      iconColor: AppColors.primaryDark,
      iconBackground: AppColors.primarySoft,
      neonGlow: true,
      title: muted
          ? 'চ্যাট নোটিফিকেশন বন্ধ করবেন?'
          : 'চ্যাট নোটিফিকেশন চালু করবেন?',
      detail: widget.mess.name,
      warning: muted
          ? 'মেস চ্যাটে message এলে ফোনে push আসবে না।'
          : 'মেস চ্যাটে message এলে ফোনে push আসবে।',
      confirmLabel: muted ? 'বন্ধ করুন' : 'চালু করুন',
      confirmColor: AppColors.primary,
    );
    _chatMuteBusy = false;
    if (!confirmed || !mounted) return;
    setState(() => _chatMuted = muted);
    await PushNotifications.setChatMuted(muted);
    if (!mounted) return;
    showCompactSnackBar(
      context,
      message: muted
          ? 'চ্যাট নোটিফিকেশন বন্ধ — চ্যাটের push আসবে না'
          : 'চ্যাট নোটিফিকেশন চালু — চ্যাটে message এলে জানাবে',
    );
  }

  void _subscribeRealtime() {
    try {
      _channel = _db
          .channel('mess-chat-${widget.mess.id}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'mess_messages',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'mess_id',
              value: widget.mess.id,
            ),
            callback: (payload) {
              if (!mounted) return;
              if (payload.eventType == PostgresChangeEvent.delete) {
                final id = payload.oldRecord['id'];
                setState(
                  () => _rows = _rows.where((r) => r['id'] != id).toList(),
                );
              } else if (payload.newRecord.isNotEmpty) {
                _upsertMessage(payload.newRecord);
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'mess_message_reactions',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'mess_id',
              value: widget.mess.id,
            ),
            callback: (payload) {
              if (!mounted) return;
              final record = payload.eventType == PostgresChangeEvent.delete
                  ? payload.oldRecord
                  : payload.newRecord;
              final messageId = record['message_id'] as String?;
              final userId = record['user_id'] as String?;
              if (messageId == null || userId == null) return;
              setState(() {
                final list = List<dynamic>.from(
                  _reactions[messageId] ?? const [],
                )..removeWhere((r) => r['user_id'] == userId);
                if (payload.eventType != PostgresChangeEvent.delete) {
                  list.add(record);
                }
                _reactions = {..._reactions, messageId: list};
              });
            },
          )
          .subscribe();
    } catch (_) {
      // Polling fallback below still keeps chat fresh.
    }
  }

  /// Merge one message row without reloading the whole chat.
  /// Replaces its optimistic temp copy when the server row lands.
  void _upsertMessage(Map<String, dynamic> row) {
    if (!mounted) return;
    final myId = _db.auth.currentUser?.id;
    setState(() {
      final rows = List<dynamic>.from(_rows);
      final existing = rows.indexWhere((r) => r['id'] == row['id']);
      if (existing >= 0) {
        rows[existing] = row;
      } else {
        final temp = rows.indexWhere(
          (r) =>
              r['_pending'] == true &&
              r['user_id'] == myId &&
              row['user_id'] == myId &&
              r['body'] == row['body'],
        );
        if (temp >= 0) {
          rows[temp] = row;
        } else {
          rows.insert(0, row);
          rows.sort(
            (a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'),
          );
        }
      }
      _rows = rows.take(100).toList();
    });
    _ensureProfile(row['user_id'] as String?);
  }

  Future<void> _ensureProfile(String? userId) async {
    if (userId == null || _nameMap.containsKey(userId)) return;
    try {
      final profile = await _db
          .from('profiles')
          .select('full_name, avatar_url')
          .eq('id', userId)
          .maybeSingle();
      if (!mounted || profile == null) return;
      setState(() {
        _nameMap = {
          ..._nameMap,
          userId: profile['full_name'] as String? ?? 'সদস্য',
        };
        _avatarMap = {..._avatarMap, userId: profile['avatar_url'] as String?};
      });
    } catch (_) {}
  }

  Future<void> _pollNew() async {
    if (!mounted || _loading) return;
    // No polling while the app is in the background.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return;
    }
    try {
      final rows = await _db
          .from('mess_messages')
          .select()
          .eq('mess_id', widget.mess.id)
          .order('created_at', ascending: false)
          .limit(20);
      final known = _rows.map((r) => r['id']).toSet();
      for (final row in rows.reversed) {
        if (!known.contains(row['id'])) {
          _upsertMessage(Map<String, dynamic>.from(row));
        }
      }
    } catch (_) {}
  }

  Future<void> _load() async {
    try {
      final rows = await withRetry(
        () => _db
            .from('mess_messages')
            .select()
            .eq('mess_id', widget.mess.id)
            .order('created_at', ascending: false)
            .limit(100),
      );
      // Names, avatars and reactions in one wave.
      final extra = await Future.wait<dynamic>([
        _names(rows, 'user_id'),
        _avatarUrls(rows, 'user_id'),
        () async {
          try {
            return await _db
                .from('mess_message_reactions')
                .select('message_id, user_id, emoji')
                .eq('mess_id', widget.mess.id);
          } catch (_) {
            return const [];
          }
        }(),
      ]);
      final names = extra[0] as Map<String, String>;
      final avatars = extra[1] as Map<String, String?>;
      final reactions = <String, List<dynamic>>{};
      for (final r in extra[2] as List) {
        reactions.putIfAbsent(r['message_id'] as String, () => []).add(r);
      }
      if (mounted) {
        setState(() {
          final pending = _rows.where((r) => r['_pending'] == true);
          _rows = [...pending, ...rows];
          _nameMap = names;
          _avatarMap = avatars;
          _reactions = reactions;
          _chatCache[widget.mess.id] = _rows;
          _chatNameCache[widget.mess.id] = names;
          _chatAvatarCache[widget.mess.id] = avatars;
          _loading = false;
          _errorMessage = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _errorMessage = friendlyErrorMessage(error);
        });
      }
    }
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    final myId = _db.auth.currentUser?.id;
    if (body.isEmpty || myId == null) return;
    final replyTo = _replyTo;
    // Instant: bubble appears now, input clears now, the
    // server round-trip happens behind it.
    final temp = <String, dynamic>{
      'id': 'temp-${DateTime.now().microsecondsSinceEpoch}',
      'mess_id': widget.mess.id,
      'user_id': myId,
      'body': body,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      if (replyTo != null) 'reply_to_id': replyTo['id'],
      '_pending': true,
    };
    setState(() {
      _rows = [temp, ..._rows];
      _replyTo = null;
    });
    _input.clear();
    await _deliver(temp);
  }

  Future<void> _deliver(Map<String, dynamic> temp) async {
    try {
      final row = await _db
          .from('mess_messages')
          .insert({
            'mess_id': widget.mess.id,
            'user_id': temp['user_id'],
            'body': temp['body'],
            if (temp['reply_to_id'] != null) 'reply_to_id': temp['reply_to_id'],
          })
          .select()
          .single();
      _upsertMessage(Map<String, dynamic>.from(row));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _rows = _rows
            .map(
              (r) => r['id'] == temp['id']
                  ? {...Map<String, dynamic>.from(r), '_failed': true}
                  : r,
            )
            .toList();
      });
      showCompactSnackBar(
        context,
        message: friendlyErrorMessage(error, fallback: 'বার্তা পাঠানো যায়নি'),
      );
    }
  }

  Future<void> _retrySend(dynamic row) async {
    final temp = Map<String, dynamic>.from(row)..remove('_failed');
    setState(() {
      _rows = _rows.map((r) => r['id'] == temp['id'] ? temp : r).toList();
    });
    await _deliver(temp);
  }

  dynamic _quoted(dynamic row) {
    final replyId = row['reply_to_id'];
    if (replyId == null) return null;
    for (final r in _rows) {
      if (r['id'] == replyId) return r;
    }
    return null;
  }

  Future<void> _toggleReaction(dynamic row, String emoji) async {
    final myId = _db.auth.currentUser?.id;
    if (myId == null || row['_pending'] == true) return;
    final messageId = row['id'] as String;
    final before = List<dynamic>.from(_reactions[messageId] ?? const []);
    final mine = before.where((r) => r['user_id'] == myId).toList();
    final removing = mine.isNotEmpty && mine.first['emoji'] == emoji;
    // Optimistic: chip changes this frame, server behind it.
    setState(() {
      final list = before.where((r) => r['user_id'] != myId).toList();
      if (!removing) {
        list.add({'message_id': messageId, 'user_id': myId, 'emoji': emoji});
      }
      _reactions = {..._reactions, messageId: list};
    });
    HapticFeedback.selectionClick();
    try {
      if (removing) {
        await _db
            .from('mess_message_reactions')
            .delete()
            .eq('message_id', messageId)
            .eq('user_id', myId);
      } else {
        await _db.from('mess_message_reactions').upsert({
          'message_id': messageId,
          'mess_id': widget.mess.id,
          'user_id': myId,
          'emoji': emoji,
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _reactions = {..._reactions, messageId: before});
      showCompactSnackBar(context, message: 'Reaction দেওয়া যায়নি।');
    }
  }

  void _showMessageActions(dynamic row, String name) {
    HapticFeedback.mediumImpact();
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'বন্ধ করুন',
      barrierColor: Colors.black.withValues(alpha: 0.25),
      transitionDuration: const Duration(milliseconds: 140),
      transitionBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutBack,
        );
        return FadeTransition(
          opacity: animation,
          child: ScaleTransition(scale: curved, child: child),
        );
      },
      pageBuilder: (dialogContext, _, _) => Center(
        child: Material(
          color: Colors.transparent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33000000),
                      blurRadius: 18,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final emoji in const [
                      '❤️',
                      '😂',
                      '😮',
                      '😢',
                      '👍',
                      '🙏',
                    ])
                      InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () {
                          Navigator.pop(dialogContext);
                          _toggleReaction(row, emoji);
                        },
                        child: SizedBox(
                          width: 46,
                          height: 46,
                          child: Center(
                            child: Text(
                              emoji,
                              style: const TextStyle(fontSize: 26),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  Navigator.pop(dialogContext);
                  setState(() => _replyTo = row);
                },
                icon: const Icon(Icons.reply_rounded),
                label: const Text('Reply করুন'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    // Messages seen while in chat stay read on home.
    UnreadCounts.markChatSeen(widget.mess.id);
    _pollTimer?.cancel();
    final channel = _channel;
    if (channel != null) _db.removeChannel(channel);
    _input.dispose();
    super.dispose();
  }

  Widget _dateSeparator(DateTime day) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 12),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: AppColors.border),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D000000),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            _chatDayLabel(day),
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryDark,
            ),
          ),
        ),
      ),
    );
  }

  Widget _bubble(
    BuildContext context, {
    required dynamic row,
    required bool mine,
    required String name,
    required bool firstOfGroup,
    required bool lastOfGroup,
  }) {
    final width = MediaQuery.sizeOf(context).width;
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(!mine && lastOfGroup ? 5 : 18),
      bottomRight: Radius.circular(mine && lastOfGroup ? 5 : 18),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 9, 13, 7),
      constraints: BoxConstraints(maxWidth: width * (mine ? 0.72 : 0.64)),
      decoration: BoxDecoration(
        color: mine ? null : Colors.white,
        gradient: mine
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.primary, AppColors.primaryDark],
              )
            : null,
        borderRadius: radius,
        border: mine ? null : Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: mine ? const Color(0x26F97316) : const Color(0x0F292524),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      // IntrinsicWidth: bubble hugs its text instead of
      // stretching to the max width (the time Align did that).
      child: IntrinsicWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!mine && firstOfGroup) ...[
              Text(
                name,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: _chatNameColor(name),
                ),
              ),
              const SizedBox(height: 2),
            ],
            if (row['reply_to_id'] != null) ...[
              Container(
                padding: const EdgeInsets.fromLTRB(9, 6, 9, 6),
                decoration: BoxDecoration(
                  color: mine
                      ? Colors.white.withValues(alpha: 0.22)
                      : AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(10),
                  border: Border(
                    left: BorderSide(
                      color: mine ? Colors.white : AppColors.primary,
                      width: 3,
                    ),
                  ),
                ),
                child: Builder(
                  builder: (context) {
                    final quoted = _quoted(row);
                    final quotedName = quoted == null
                        ? ''
                        : (_nameMap[quoted['user_id']] ?? 'সদস্য');
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (quotedName.isNotEmpty)
                          Text(
                            quotedName,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: mine
                                  ? Colors.white
                                  : AppColors.primaryDark,
                            ),
                          ),
                        Text(
                          quoted?['body'] as String? ?? 'আগের মেসেজ',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: mine
                                ? Colors.white.withValues(alpha: 0.92)
                                : AppColors.textBlack,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
            ],
            Text(
              row['body'] as String? ?? '',
              style: TextStyle(
                fontSize: 15.5,
                height: 1.35,
                color: mine ? Colors.white : AppColors.textBlack,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 2, left: 24),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  _chatClock(row['created_at']),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: mine
                        ? Colors.white.withValues(alpha: 0.88)
                        : AppColors.textSecondary,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _messageItem(BuildContext context, int i, String? myId) {
    final row = _rows[i];
    final mine = row['user_id'] == myId;
    final name = _nameMap[row['user_id']] ?? 'সদস্য';
    final day = _chatDay(row['created_at']);
    // Rows are newest-first and the list is reversed, so i + 1 is
    // the visually previous (older) message and i - 1 the next.
    final older = i + 1 < _rows.length ? _rows[i + 1] : null;
    final newer = i > 0 ? _rows[i - 1] : null;
    final firstOfGroup =
        older == null ||
        older['user_id'] != row['user_id'] ||
        _chatDay(older['created_at']) != day;
    final lastOfGroup =
        newer == null ||
        newer['user_id'] != row['user_id'] ||
        _chatDay(newer['created_at']) != day;
    final showSeparator =
        day != null && (older == null || _chatDay(older['created_at']) != day);

    final reactions = _reactions[row['id']] ?? const [];
    final reactionCounts = <String, int>{};
    for (final r in reactions) {
      final emoji = r['emoji'] as String? ?? '';
      if (emoji.isNotEmpty) {
        reactionCounts[emoji] = (reactionCounts[emoji] ?? 0) + 1;
      }
    }
    final bubble = Column(
      crossAxisAlignment: mine
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onLongPress: () => _showMessageActions(row, name),
          onDoubleTap: () => _toggleReaction(row, '❤️'),
          onTap: row['_failed'] == true ? () => _retrySend(row) : null,
          onHorizontalDragEnd: (details) {
            if ((details.primaryVelocity ?? 0).abs() > 250) {
              setState(() => _replyTo = row);
            }
          },
          child: Opacity(
            opacity: row['_pending'] == true && row['_failed'] != true
                ? 0.75
                : 1,
            child: _bubble(
              context,
              row: row,
              mine: mine,
              name: name,
              firstOfGroup: firstOfGroup,
              lastOfGroup: lastOfGroup,
            ),
          ),
        ),
        if (row['_failed'] == true)
          const Padding(
            padding: EdgeInsets.only(top: 3),
            child: Text(
              'পাঠানো যায়নি — আবার চেষ্টা করতে tap করুন',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.error,
              ),
            ),
          ),
        if (reactionCounts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Wrap(
              spacing: 4,
              children: [
                for (final entry in reactionCounts.entries)
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => _toggleReaction(row, entry.key),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        entry.value > 1
                            ? '${entry.key} ${entry.value}'
                            : entry.key,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showSeparator) _dateSeparator(day),
        Padding(
          padding: EdgeInsets.only(bottom: lastOfGroup ? 11 : 2),
          child: mine
              ? Align(alignment: Alignment.centerRight, child: bubble)
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (lastOfGroup)
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x1A292524),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: UserAvatar(
                          name: name,
                          avatarUrl: _avatarMap[row['user_id']],
                          radius: 15,
                        ),
                      )
                    else
                      const SizedBox(width: 34),
                    const SizedBox(width: 7),
                    Flexible(child: bubble),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primaryLight, AppColors.primary],
                  ),
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33F97316),
                      blurRadius: 22,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.forum_rounded,
                  size: 44,
                  color: Colors.white,
                ),
              ),
              Positioned(
                right: -6,
                bottom: -2,
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.border),
                  ),
                  alignment: Alignment.center,
                  child: const Text('👋', style: TextStyle(fontSize: 17)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          const Text(
            'এখনো কোনো মেসেজ নেই',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.textBlack,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final emoji in const ['👋', '🍚', '☕', '🎉'])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Material(
                    color: Colors.white,
                    shape: const CircleBorder(
                      side: BorderSide(color: AppColors.border),
                    ),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => _insertEmoji(_input, emoji),
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: 21),
                          ),
                        ),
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

  @override
  Widget build(BuildContext context) {
    final myId = _db.auth.currentUser?.id;
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.mess.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: AppColors.textBlack,
              ),
            ),
            const Text(
              'মেস চ্যাট',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.primaryDark,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
          NeonIconButton(
            key: const Key('chat-mute-toggle'),
            tooltip: _chatMuted
                ? 'চ্যাট নোটিফিকেশন চালু করুন'
                : 'চ্যাট নোটিফিকেশন বন্ধ করুন',
            icon: _chatMuted
                ? Icons.notifications_off_outlined
                : Icons.notifications_active_outlined,
            active: !_chatMuted,
            onPressed: _toggleChatMuted,
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_replyTo != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              decoration: const BoxDecoration(
                color: AppColors.primarySoft,
                border: Border(
                  top: BorderSide(color: AppColors.border),
                  left: BorderSide(color: AppColors.primary, width: 4),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${_nameMap[_replyTo['user_id']] ?? 'সদস্য'}'
                          '-কে Reply',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark,
                          ),
                        ),
                        Text(
                          _replyTo['body'] as String? ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textBlack,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    tooltip: 'Reply বাদ দিন',
                    onPressed: () => setState(() => _replyTo = null),
                  ),
                ],
              ),
            ),
          ChatInputBar(controller: _input, onSend: _send),
        ],
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFFFF6EC),
              AppColors.background,
              Color(0xFFFFF1E6),
            ],
          ),
        ),
        child: CustomPaint(
          painter: const _ChatDotsPainter(),
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(18),
                  child: ListSkeleton(),
                )
              : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: ErrorState(
                      title: 'চ্যাট আনা যায়নি',
                      message: _errorMessage!,
                      onRetry: _load,
                    ),
                  ),
                )
              : _rows.isEmpty
              ? _emptyState()
              : ListView.builder(
                  key: const PageStorageKey('chat'),
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                  itemCount: _rows.length,
                  itemBuilder: (context, i) => _messageItem(context, i, myId),
                ),
        ),
      ),
    );
  }
}

/// Assign-duty amount dialog: টাকা নিয়ে যাবে. Empty is valid
/// (duty without an amount); invalid input stays in the dialog
/// with an error instead of silently assigning without amount.
/// Pops `(amount, true)`, or null on cancel.
class _DutyAmountDialog extends StatefulWidget {
  const _DutyAmountDialog({required this.memberName, required this.date});

  final String memberName;
  final DateTime date;

  @override
  State<_DutyAmountDialog> createState() => _DutyAmountDialogState();
}

class _DutyAmountDialogState extends State<_DutyAmountDialog> {
  final _controller = TextEditingController();
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final (amount, valid) = BazarDuty.parseAmountInput(_controller.text);
    if (!valid) {
      setState(() => _errorText = 'সঠিক পরিমাণ দিন');
      return;
    }
    Navigator.pop(context, (amount, true));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('টাকা নিয়ে যাবে'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${widget.memberName} — ${formatBanglaDate(widget.date)}',
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[0-9০-৯.,]')),
            ],
            decoration: InputDecoration(
              labelText: 'টাকা নিয়ে যাবে',
              suffixText: 'টাকা',
              helperText:
                  'অনুমোদনের পর এই টাকা বাজার খরচে যোগ হবে। '
                  'খালি রাখা যাবে।',
              helperMaxLines: 2,
              errorText: _errorText,
            ),
            onChanged: (_) {
              if (_errorText != null) {
                setState(() => _errorText = null);
              }
            },
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('বাতিল'),
        ),
        FilledButton(onPressed: _submit, child: const Text('ডিউটি দিন')),
      ],
    );
  }
}

/// Bazar duty schedule; manager assigns, everyone reads.
/// Assigning asks টাকা নিয়ে যাবে (optional amount saved to
/// `bazar_amount`, shown on the card). The assignee taps
/// `বাজার হয়েছে` to ask for confirmation, a manager
/// approves/rejects the pending request — approving adds the
/// amount once as a bazar entry for the assignee — and the
/// status (অপেক্ষমাণ/সম্পন্ন/বাতিল) shows on every card.
/// Notifications are inserted by the database trigger on the
/// status change (clients cannot write `mess_notifications`).
class DutyScreen extends StatefulWidget {
  const DutyScreen({
    super.key,
    required this.mess,
    required this.messController,
  });
  final Mess mess;
  final MessController messController;
  @override
  State<DutyScreen> createState() => _DutyScreenState();
}

class _DutyScreenState extends State<DutyScreen> with WidgetsBindingObserver {
  List<dynamic> _rows = [];
  Map<String, String> _nameMap = {};

  bool _loading = true;
  String? _errorMessage;

  /// False until the confirm-status migration is live: the
  /// list still shows duties, with a plain notice instead of
  /// confirm buttons that would only fail.
  bool _confirmSupported = true;

  /// Duty id with an action in flight (buttons disabled).
  String? _actingId;

  /// Assign flow in flight: a double FAB tap must not open
  /// two member/date/amount pickers or insert twice.
  bool _adding = false;

  final _accounts = const SupabaseAccountsRepository();

  /// Duty delete undo (like history delete): the row hides
  /// at once, the real delete runs after 5 seconds unless
  /// ফিরিয়ে আনুন is tapped.
  final Set<String> _hiddenDutyIds = {};
  final Map<String, Timer> _dutyDeleteTimers = {};

  /// Live status: manager অনুমোদন/বাতিল করলে এই screen-এই
  /// সঙ্গে সঙ্গে বদলাবে, বের হয়ে আবার ঢোকা লাগবে না।
  /// Realtime primary, 4-second silent poll fallback
  /// (publication migration না চললেও poll-এ ধরা পড়ে)।
  RealtimeChannel? _channel;
  Timer? _pollTimer;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    final cached = _dutyCache[widget.mess.id];
    if (cached != null) {
      _rows = cached;
      _nameMap = _dutyNameCache[widget.mess.id] ?? {};
      _loading = false;
    }
    _load(silent: cached != null);
    _subscribeRealtime();
    WidgetsBinding.instance.addObserver(this);
    _pollTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _refreshSilently(),
    );
  }

  void _subscribeRealtime() {
    try {
      _channel = _db
          .channel('bazar-duties-${widget.mess.id}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'bazar_duties',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'mess_id',
              value: widget.mess.id,
            ),
            callback: (_) => _refreshSilently(),
          )
          .subscribe();
    } catch (_) {
      // Poll fallback below still keeps the list fresh.
    }
  }

  /// Silent reload: no skeleton, no error screen; the
  /// current list stays until fresh rows land.
  Future<void> _refreshSilently() async {
    if (!mounted || _loading || _refreshing || _actingId != null) return;
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return;
    }
    _refreshing = true;
    try {
      await _load(silent: true);
    } finally {
      _refreshing = false;
    }
  }

  /// Backgrounded during the undo window: commit the
  /// delete now instead of losing it with the process.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused &&
        state != AppLifecycleState.detached) {
      return;
    }
    for (final timer in _dutyDeleteTimers.values) {
      timer.cancel();
    }
    _dutyDeleteTimers.clear();
    for (final id in _hiddenDutyIds.toList()) {
      _commitDutyDelete(id);
    }
    _hiddenDutyIds.clear();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    final channel = _channel;
    if (channel != null) _db.removeChannel(channel);
    // Leaving the screen commits pending deletes now.
    for (final timer in _dutyDeleteTimers.values) {
      timer.cancel();
    }
    for (final id in _hiddenDutyIds) {
      _commitDutyDelete(id);
    }
    super.dispose();
  }

  /// The real server delete, after the undo window.
  Future<void> _commitDutyDelete(String id) async {
    _dutyDeleteTimers.remove(id);
    try {
      var deletedOk = false;
      try {
        final rpc = await _db.rpc(
          'delete_bazar_duty',
          params: {'p_duty_id': id},
        );
        deletedOk = rpc == true;
      } catch (rpcError) {
        try {
          // select() so a delete blocked by RLS (0 rows) is
          // reported, not silently reloaded.
          final deleted = await _db
              .from('bazar_duties')
              .delete()
              .eq('id', id)
              .select('id');
          deletedOk = deleted.isNotEmpty;
        } catch (_) {
          throw rpcError;
        }
      }
      if (!deletedOk) throw StateError('duty_delete_blocked');
      _hiddenDutyIds.remove(id);
      if (mounted) {
        setState(() => _rows = _rows.where((r) => r['id'] != id).toList());
      }
    } catch (error) {
      if (mounted) setState(() => _hiddenDutyIds.remove(id));
      if (!mounted) return;
      final text = error.toString();
      showCompactSnackBar(
        context,
        message: text.contains('month_closed')
            ? 'বন্ধ মাসের ডিউটি এখনো মোছা যাচ্ছে না। '
                  'database update লাগবে।'
            : text.contains('duty_delete_blocked')
            ? 'ডিউটি মোছা যায়নি। শুধু ম্যানেজার মুছতে পারবেন।'
            : 'ডিউটি মোছা যায়নি: $error',
      );
      await _load();
    }
  }

  Future<void> _deleteDuty(dynamic row) async {
    if (_actingId != null) return;
    final yes = await showConfirmDialog(
      context,
      icon: Icons.delete_outline,
      iconColor: AppColors.error,
      iconBackground: AppColors.errorSoft,
      title: 'ডিউটি মুছবেন?',
      detail:
          '${_nameMap[row['user_id']] ?? 'সদস্য'} — '
          '${formatBanglaDateText(row['duty_date'] as String)}',
      confirmLabel: 'মুছে ফেলুন',
      confirmColor: AppColors.error,
    );
    if (!yes || !mounted) return;
    final id = row['id'] as String;
    setState(() => _hiddenDutyIds.add(id));
    _dutyDeleteTimers[id]?.cancel();
    _dutyDeleteTimers[id] = Timer(
      const Duration(seconds: 5),
      () => _commitDutyDelete(id),
    );
    showCompactSnackBar(
      context,
      message: 'ডিউটি মুছে ফেলা হয়েছে',
      actionLabel: 'ফিরিয়ে আনুন',
      duration: const Duration(seconds: 5),
      onAction: () {
        _dutyDeleteTimers[id]?.cancel();
        _dutyDeleteTimers.remove(id);
        if (mounted) setState(() => _hiddenDutyIds.remove(id));
      },
    );
  }

  String _statusOf(dynamic row) =>
      (row['status'] as String?) ?? BazarDuty.statusPendingDuty;

  bool _isMissingStatusColumn(Object error) {
    final text = error.toString();
    return text.contains('status') &&
        (text.contains('PGRST204') ||
            text.contains('42703') ||
            text.contains('Could not find') ||
            text.contains('does not exist'));
  }

  bool _isMissingAmountColumn(Object error) {
    final text = error.toString();
    return (text.contains('bazar_amount') ||
            text.contains('leftover_amount')) &&
        (text.contains('PGRST204') ||
            text.contains('42703') ||
            text.contains('Could not find') ||
            text.contains('does not exist'));
  }

  double? _amountOf(dynamic row) => (row['bazar_amount'] as num?)?.toDouble();

  Future<void> _load({bool silent = false}) async {
    if (mounted && !silent) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }
    try {
      // From a week ago, so a still-pending confirm request
      // for yesterday's duty stays visible to the manager;
      // older decided duties are filtered out below.
      final from = DateTime.now()
          .subtract(const Duration(days: 7))
          .toIso8601String()
          .substring(0, 10);
      Future<List<dynamic>> query(String columns) => _db
          .from('bazar_duties')
          .select(columns)
          .eq('mess_id', widget.mess.id)
          .gte('duty_date', from)
          .order('duty_date')
          .limit(90);
      List<dynamic> rows;
      var supported = true;
      // Period start in parallel with the duties query.
      final periodFuture = _openPeriodCreatedAt(widget.mess.id);
      try {
        rows = await withRetry(
          () => query(
            'id, mess_id, user_id, duty_date, note, status, '
            'confirm_requested_at, decided_at, bazar_amount, leftover_amount, created_at',
          ),
        );
      } catch (error) {
        if (_isMissingAmountColumn(error)) {
          // Amount column not live yet: duties still list,
          // just without টাকা নিয়ে যাবে.
          rows = await withRetry(
            () => query(
              'id, mess_id, user_id, duty_date, note, status, '
              'confirm_requested_at, decided_at',
            ),
          );
        } else if (_isMissingStatusColumn(error)) {
          supported = false;
          rows = await withRetry(
            () => query('id, mess_id, user_id, duty_date, note'),
          );
        } else {
          rethrow;
        }
      }
      final today = DateTime.now().toIso8601String().substring(0, 10);
      final periodStart = await periodFuture;
      rows = rows
          .where(
            (row) =>
                ((row['duty_date'] as String).compareTo(today) >= 0 ||
                    _statusOf(row) == BazarDuty.statusConfirmRequested) &&
                // New month: no previous-month duty rows.
                (periodStart == null ||
                    row['created_at'] == null ||
                    (row['created_at'] as String).compareTo(periodStart) >= 0),
          )
          .toList();
      // Pending confirm requests first (manager must act),
      // then by duty date.
      rows.sort((a, b) {
        final aPending = _statusOf(a) == BazarDuty.statusConfirmRequested
            ? 0
            : 1;
        final bPending = _statusOf(b) == BazarDuty.statusConfirmRequested
            ? 0
            : 1;
        if (aPending != bPending) return aPending - bPending;
        return (a['duty_date'] as String).compareTo(b['duty_date'] as String);
      });
      // Names already loaded with the member list; only
      // fetch profiles for anyone missing from it.
      final names = {
        for (final m in widget.messController.members) m.id: m.name,
      };
      final missing = rows
          .where((r) => !names.containsKey(r['user_id']))
          .toList();
      if (missing.isNotEmpty) {
        names.addAll(await _names(missing, 'user_id'));
      }
      _dutyCache[widget.mess.id] = rows;
      _dutyNameCache[widget.mess.id] = names;
      if (mounted) {
        setState(() {
          _rows = rows;
          _nameMap = names;
          _confirmSupported = supported;
          _loading = false;
          _errorMessage = null;
        });
      }
    } catch (error) {
      // Silent refresh failure keeps the current list;
      // the next poll/realtime event retries.
      if (mounted && !silent) {
        setState(() {
          _loading = false;
          _errorMessage = friendlyErrorMessage(error);
        });
      }
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    showCompactSnackBar(context, message: message);
  }

  /// Runs one confirm action through the repository, then
  /// reloads so the chip/buttons show the real status.
  Future<void> _act(
    dynamic row,
    Future<void> Function() action,
    String doneMessage, {
    required String confirmTitle,
    String? confirmDetail,
    required String confirmLabel,
    Color? confirmColor,
    bool skipConfirm = false,
  }) async {
    if (_actingId != null) return;
    final yes =
        skipConfirm ||
        await showConfirmDialog(
          context,
          icon: Icons.shopping_basket_outlined,
          iconColor: confirmColor ?? AppColors.primaryDark,
          iconBackground: AppColors.primarySoft,
          title: confirmTitle,
          detail: confirmDetail,
          confirmLabel: confirmLabel,
          confirmColor: confirmColor ?? AppColors.primary,
        );
    if (!yes || !mounted) return;
    setState(() => _actingId = row['id'] as String);
    try {
      await action();
      _snack(doneMessage);
      await _load();
    } on AccountsFailure catch (failure) {
      _snack(failure.message);
    } catch (error) {
      _snack(friendlyErrorMessage(error, fallback: 'কাজটি করা যায়নি'));
    } finally {
      if (mounted) setState(() => _actingId = null);
    }
  }

  Widget _statusChip(String status) {
    final (label, fg, bg) = switch (status) {
      BazarDuty.statusConfirmRequested => (
        'অপেক্ষমাণ',
        AppColors.primaryDark,
        AppColors.primarySoft,
      ),
      BazarDuty.statusCompleted => (
        'সম্পন্ন',
        AppColors.success,
        const Color(0xFFDCFCE7),
      ),
      BazarDuty.statusRejected => (
        'বাতিল',
        AppColors.error,
        AppColors.errorSoft,
      ),
      _ => ('দেবে আছে', AppColors.textSecondary, AppColors.background),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }

  /// টাকা নিয়ে যাবে dialog. Returns `(amount, true)` to
  /// assign (amount null = no amount set), or null when the
  /// manager cancels.
  Future<(double?, bool)?> _askAmount(MessMember member, DateTime date) {
    return showDialog<(double?, bool)>(
      context: context,
      builder: (context) =>
          _DutyAmountDialog(memberName: member.name, date: date),
    );
  }

  Future<void> _add() async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      await widget.messController.loadMembers(widget.mess.id);
      if (!mounted) return;
      final members = widget.messController.members;
      final picked = await showModalBottomSheet<MessMember>(
        context: context,
        isScrollControlled: true,
        builder: (context) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.7,
            ),
            child: ListView(
              shrinkWrap: true,
              children: [
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'কার বাজার ডিউটি?',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                for (final member in members)
                  ListTile(
                    leading: UserAvatar(
                      name: member.name,
                      avatarUrl: member.avatarUrl,
                      radius: 20,
                    ),
                    title: Text(
                      member.name,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textBlack,
                      ),
                    ),
                    subtitle: Text(
                      member.role == MessRole.manager ? 'ম্যানেজার' : 'সদস্য',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textBlack,
                      ),
                    ),
                    onTap: () => Navigator.pop(context, member),
                  ),
                if (members.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('কোনো সদস্য নেই', textAlign: TextAlign.center),
                  ),
              ],
            ),
          ),
        ),
      );
      if (picked == null || !mounted) return;
      final date = await showDatePicker(
        context: context,
        helpText: 'তারিখ সিলেক্ট করুন',
        cancelText: 'বাতিল',
        confirmText: 'ঠিক আছে',
        initialDate: DateTime.now(),
        firstDate: DateTime.now().subtract(const Duration(days: 1)),
        lastDate: DateTime.now().add(const Duration(days: 90)),
      );
      if (date == null || !mounted) return;
      final asked = await _askAmount(picked, date);
      if (asked == null || !mounted) return;
      final (amount, _) = asked;
      try {
        await _accounts.assignBazarDuty(
          messId: widget.mess.id,
          userId: picked.id,
          date: date,
          amount: amount,
        );
        _snack(
          amount != null
              ? 'ডিউটি দেওয়া হয়েছে — টাকা নিয়ে যাবে '
                    '${formatAmount(amount)} টাকা'
              : 'ডিউটি দেওয়া হয়েছে',
        );
        await _load();
      } on AccountsFailure catch (failure) {
        _snack(failure.message);
      } catch (error) {
        _snack(
          friendlyErrorMessage(
            error,
            fallback: 'ডিউটি দেওয়া যায়নি (আগেই আছে?)',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isManager = widget.mess.myRole == MessRole.manager;
    // Deleted duties stay rendered while the jelly melt
    // runs (and regrow on undo).
    final visibleRows = _rows;
    return Scaffold(
      appBar: AppBar(title: const Text('বাজার ডিউটি')),
      floatingActionButton: isManager
          ? FloatingActionButton.extended(
              onPressed: _adding ? null : _add,
              icon: const Icon(Icons.add),
              label: const Text('ডিউটি দিন'),
            )
          : null,
      body: _loading
          ? const Padding(padding: EdgeInsets.all(18), child: ListSkeleton())
          : _errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ErrorState(
                  title: 'ডিউটি আনা যায়নি',
                  message: _errorMessage!,
                  onRetry: _load,
                ),
              ),
            )
          : visibleRows.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: EmptyState(
                  icon: Icons.shopping_cart_outlined,
                  title: 'সামনে কোনো বাজার ডিউটি নেই',
                  message: 'ম্যানেজার ডিউটি দিলে এখানে দেখা যাবে।',
                ),
              ),
            )
          : ListView.builder(
              key: const PageStorageKey('duty'),
              padding: const EdgeInsets.all(18),
              itemCount: visibleRows.length + (_confirmSupported ? 0 : 1),
              itemBuilder: (context, i) {
                if (!_confirmSupported && i == 0) {
                  // Graceful degrade: duties still list, only
                  // the confirm flow waits for its migration.
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Text(
                      'বাজার হয়েছে নিশ্চিত করার সুবিধা এখনো চালু '
                      'হয়নি (database update দেবে)। ডিউটির '
                      'তালিকা আগের মতোই দেখা যাবে।',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textBlack,
                      ),
                    ),
                  );
                }
                final row = visibleRows[_confirmSupported ? i : i - 1];
                final status = _statusOf(row);
                final myId = _db.auth.currentUser?.id;
                final isMine = row['user_id'] == myId;
                final today = DateTime.now().toIso8601String().substring(0, 10);
                final dutyDue =
                    (row['duty_date'] as String).compareTo(today) <= 0;
                final acting = _actingId == row['id'];
                final busy = _actingId != null;
                final amount = _amountOf(row);
                final leftover =
                    (row['leftover_amount'] as num?)?.toDouble() ?? 0;
                final netAmount = amount == null
                    ? null
                    : (amount - leftover).clamp(0, double.infinity);
                final canRequest =
                    _confirmSupported &&
                    isMine &&
                    dutyDue &&
                    (status == BazarDuty.statusPendingDuty ||
                        status == BazarDuty.statusRejected);
                final canDecide =
                    _confirmSupported &&
                    isManager &&
                    status == BazarDuty.statusConfirmRequested;
                // Phone-less assignee has no phone to tap
                // বাজার হয়েছে, so the duty would sit pending
                // forever: the manager completes it directly
                // (same leftover-amount flow).
                final assigneeOffline = widget.messController.members.any(
                  (m) => m.id == row['user_id'] && m.isOffline,
                );
                final canCompleteOffline =
                    _confirmSupported &&
                    isManager &&
                    assigneeOffline &&
                    dutyDue &&
                    (status == BazarDuty.statusPendingDuty ||
                        status == BazarDuty.statusRejected);
                return JellyDelete(
                  key: ValueKey('jelly-duty-${row['id']}'),
                  gone: _hiddenDutyIds.contains(row['id']),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: canDecide ? AppColors.primary : AppColors.border,
                        width: canDecide ? 1.4 : 1,
                      ),
                    ),
                    child: Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => showEntryDetailSheet(
                          context,
                          title: 'বাজার ডিউটির বিবরণ',
                          icon: Icons.shopping_basket_outlined,
                          rows: [
                            (
                              label: 'কার বাজার',
                              value: _nameMap[row['user_id']] ?? 'সদস্য',
                            ),
                            (
                              label: 'তারিখ',
                              value: formatBanglaDateText(
                                row['duty_date'] as String,
                              ),
                            ),
                            (
                              label: 'অবস্থা',
                              value: BazarDuty(
                                id: '',
                                userId: '',
                                date: DateTime.now(),
                                name: '',
                                status: status,
                              ).statusLabel,
                            ),
                            (
                              label: 'টাকার পরিমাণ',
                              value: amount != null && amount > 0
                                  ? '${formatAmount(amount)} টাকা'
                                  : '',
                            ),
                            (label: 'নোট', value: row['note'] as String? ?? ''),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.shopping_basket_outlined,
                                    color: AppColors.primaryDark,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          isMine
                                              ? '${_nameMap[row['user_id']] ?? 'সদস্য'} (আপনি)'
                                              : _nameMap[row['user_id']] ??
                                                    'সদস্য',
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          formatBanglaDateText(
                                            row['duty_date'] as String,
                                          ),
                                          style: const TextStyle(
                                            color: AppColors.textBlack,
                                          ),
                                        ),
                                        if (amount != null && amount > 0)
                                          Text(
                                            status == BazarDuty.statusCompleted
                                                ? 'বাজার খরচে যোগ হয়েছে: '
                                                      '${formatAmount(netAmount ?? amount)} টাকা'
                                                : 'টাকা নিয়ে যাবে: '
                                                      '${formatAmount(amount)} টাকা',
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.primaryDark,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (_confirmSupported) _statusChip(status),
                                  if (isManager)
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: busy
                                          ? null
                                          : () => _deleteDuty(row),
                                    ),
                                ],
                              ),
                              if (canDecide) ...[
                                const SizedBox(height: 10),
                                Text(
                                  amount != null && amount > 0
                                      ? 'বাজার হয়েছে বলে জানিয়েছেন। অনুমোদন '
                                            'করলে ${formatAmount(netAmount ?? amount)} টাকা '
                                            'বাজার খরচে যোগ হবে।'
                                      : 'বাজার হয়েছে বলে জানিয়েছেন। '
                                            'অনুমোদন করবেন?',
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textBlack,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: busy
                                            ? null
                                            : () => _act(
                                                row,
                                                () => _accounts
                                                    .decideBazarDutyConfirm(
                                                      row['id'] as String,
                                                      approve: false,
                                                    ),
                                                'বাতিল করা হয়েছে',
                                                confirmTitle: 'বাতিল করবেন?',
                                                confirmDetail:
                                                    'বাজার সম্পন্ন হিসেবে '
                                                    'ধরা হবে না।',
                                                confirmLabel: 'বাতিল করুন',
                                                confirmColor: AppColors.error,
                                              ),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: AppColors.error,
                                          side: const BorderSide(
                                            color: AppColors.error,
                                          ),
                                          minimumSize: const Size(0, 48),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                        ),
                                        child: const Text('বাতিল করুন'),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: FilledButton(
                                        onPressed: busy
                                            ? null
                                            : () => _act(
                                                row,
                                                () => _accounts
                                                    .decideBazarDutyConfirm(
                                                      row['id'] as String,
                                                      approve: true,
                                                    ),
                                                amount != null && amount > 0
                                                    ? 'অনুমোদন হয়েছে — '
                                                          '${formatAmount(netAmount ?? amount)} '
                                                          'টাকা বাজার খরচে যোগ হয়েছে'
                                                    : 'সম্পন্ন হিসেবে অনুমোদন হয়েছে',
                                                confirmTitle: 'অনুমোদন করবেন?',
                                                confirmDetail:
                                                    amount != null && amount > 0
                                                    ? '${formatAmount(netAmount ?? amount)} '
                                                          'টাকা বাজার খরচে '
                                                          'যোগ হবে।'
                                                    : 'বাজার সম্পন্ন হিসেবে '
                                                          'ধরা হবে।',
                                                confirmLabel: 'অনুমোদন করুন',
                                              ),
                                        style: FilledButton.styleFrom(
                                          minimumSize: const Size(0, 48),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                        ),
                                        child: acting
                                            ? const SizedBox(
                                                width: 20,
                                                height: 20,
                                                child:
                                                    CircularProgressIndicator(
                                                      strokeWidth: 2.2,
                                                      color: Colors.white,
                                                    ),
                                              )
                                            : const Text('অনুমোদন করুন'),
                                      ),
                                    ),
                                  ],
                                ),
                              ] else if (canCompleteOffline) ...[
                                const SizedBox(height: 10),
                                const Text(
                                  'ফোন ছাড়া সদস্য — নিজে জানাতে পারবেন না। '
                                  'বাজার হয়ে থাকলে ম্যানেজার সম্পন্ন করুন।',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textBlack,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton.icon(
                                    onPressed: busy
                                        ? null
                                        : () async {
                                            final leftover =
                                                await showBazarConfirmDialog(
                                                  context,
                                                  bazarAmount:
                                                      (row['bazar_amount']
                                                              as num?)
                                                          ?.toDouble(),
                                                  title: 'বাজার সম্পন্ন করবেন?',
                                                  message:
                                                      'ফোন ছাড়া সদস্যের হয়ে '
                                                      'ডিউটি সম্পন্ন ধরা হবে।',
                                                  confirmLabel: 'সম্পন্ন করুন',
                                                );
                                            if (leftover == null || !mounted) {
                                              return;
                                            }
                                            final net =
                                                (amount ?? 0) - leftover;
                                            await _act(
                                              row,
                                              () => _accounts
                                                  .completeOfflineBazarDuty(
                                                    row['id'] as String,
                                                    leftoverAmount: leftover,
                                                  ),
                                              amount != null && amount > 0
                                                  ? 'সম্পন্ন হয়েছে — '
                                                        '${formatAmount(net)} '
                                                        'টাকা বাজার খরচে যোগ হয়েছে'
                                                  : 'ডিউটি সম্পন্ন হয়েছে',
                                              confirmTitle:
                                                  'বাজার সম্পন্ন করবেন?',
                                              confirmLabel: 'সম্পন্ন করুন',
                                              skipConfirm: true,
                                            );
                                          },
                                    icon: acting
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.check_circle_outline,
                                          ),
                                    label: const Text('বাজার সম্পন্ন করুন'),
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 50),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                  ),
                                ),
                              ] else if (canRequest) ...[
                                const SizedBox(height: 12),
                                SizedBox(
                                  width: double.infinity,
                                  child: FilledButton.icon(
                                    onPressed: busy
                                        ? null
                                        : () async {
                                            final leftover =
                                                await showBazarConfirmDialog(
                                                  context,
                                                  bazarAmount:
                                                      (row['bazar_amount']
                                                              as num?)
                                                          ?.toDouble(),
                                                );
                                            if (leftover == null || !mounted) {
                                              return;
                                            }
                                            await _act(
                                              row,
                                              () => _accounts
                                                  .requestBazarDutyConfirm(
                                                    row['id'] as String,
                                                    leftoverAmount: leftover,
                                                  ),
                                              'ম্যানেজারকে জানানো হয়েছে — '
                                              'অনুমোদনের অপেক্ষায়',
                                              confirmTitle: 'বাজার হয়েছে?',
                                              confirmLabel: 'হ্যাঁ, হয়েছে',
                                              skipConfirm: true,
                                            );
                                          },
                                    icon: acting
                                        ? const SizedBox(
                                            width: 18,
                                            height: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.check_circle_outline,
                                          ),
                                    label: const Text('বাজার হয়েছে'),
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(0, 50),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                    ),
                                  ),
                                ),
                              ] else if (_confirmSupported &&
                                  isMine &&
                                  status ==
                                      BazarDuty.statusConfirmRequested) ...[
                                const SizedBox(height: 8),
                                const Text(
                                  'ম্যানেজারের অনুমোদনের অপেক্ষায় আছে।',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primaryDark,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

/// Notice board; manager posts, everyone reads.
///
/// Insert follows the existing pattern and RLS policy
/// ("mess_notices: write by manager"): only a manager may write,
/// and `created_by` must be the signed-in user. The table also
/// requires a 1–120 char title and a 1–2000 char body, so the
/// form validates both instead of letting the insert fail.
class NoticeScreen extends StatefulWidget {
  const NoticeScreen({super.key, required this.mess, this.highlightTitle});
  final Mess mess;

  /// From a notification tap: open this notice's detail
  /// as soon as the list lands.
  final String? highlightTitle;
  @override
  State<NoticeScreen> createState() => _NoticeScreenState();
}

class _NoticeScreenState extends State<NoticeScreen> {
  List<dynamic> _rows = [];
  bool _loading = true;
  bool _fromCache = false;
  bool _highlightOpened = false;
  String? _errorMessage;

  /// Double-tap guard: covers the whole add flow (dialog open
  /// through insert), so a fast second tap on the button or the
  /// empty-state action cannot open a second dialog or post the
  /// same notice twice.
  bool _adding = false;
  final _live = LiveRefresher();

  @override
  void initState() {
    super.initState();
    final cached = _noticeCache[widget.mess.id];
    if (cached != null) {
      _rows = cached;
      _loading = false;
      _fromCache = true;
    }
    _load(silent: _fromCache);
    _live.start(() => _load(silent: true));
  }

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (mounted && !silent) {
      setState(() {
        _loading = true;
        _errorMessage = null;
      });
    }
    try {
      // Period + notices in one wave; filter client-side.
      final both = await Future.wait<dynamic>([
        _openPeriodCreatedAt(widget.mess.id),
        withRetry(
          () => _db
              .from('mess_notices')
              .select()
              .eq('mess_id', widget.mess.id)
              .order('created_at', ascending: false)
              .limit(50),
        ),
      ]);
      final periodStart = both[0] as String?;
      final rows = (both[1] as List)
          .where(
            (r) =>
                periodStart == null ||
                ((r['created_at'] as String?) ?? '').compareTo(periodStart) >=
                    0,
          )
          .toList();
      _noticeCache[widget.mess.id] = rows;
      if (mounted) {
        setState(() {
          _rows = rows;
          _loading = false;
          _errorMessage = null;
        });
        _openHighlight();
      }
    } catch (error) {
      if (mounted && !silent) {
        setState(() {
          _loading = false;
          _errorMessage = friendlyErrorMessage(error);
        });
      }
    }
  }

  Future<void> _add() async {
    if (_adding) return;
    setState(() => _adding = true);
    final title = TextEditingController();
    final body = TextEditingController();
    var saving = false;
    String? titleError;
    String? bodyError;
    String? saveError;
    var saved = false;
    try {
      saved =
          await showDialog<bool>(
            context: context,
            // Cancel button only: a stray outside tap must not
            // throw away a half-written notice.
            barrierDismissible: false,
            builder: (dialogContext) => StatefulBuilder(
              builder: (dialogContext, setDialogState) {
                Future<void> submit() async {
                  if (saving) return;
                  final titleText = title.text.trim();
                  final bodyText = body.text.trim();
                  setDialogState(() {
                    titleError = titleText.isEmpty
                        ? 'শিরোনাম লিখুন'
                        : titleText.length > 120
                        ? 'শিরোনাম বেশি বড়, 120 অক্ষরের মধ্যে রাখুন'
                        : null;
                    bodyError = bodyText.isEmpty
                        ? 'বিস্তারিত লিখুন'
                        : bodyText.length > 20000
                        ? 'নোটিশ বেশি বড়, 20000 অক্ষরের মধ্যে রাখুন'
                        : null;
                    saveError = null;
                  });
                  if (titleError != null || bodyError != null) return;
                  final userId = _db.auth.currentUser?.id;
                  if (userId == null) {
                    setDialogState(() => saveError = 'আগে লগইন করুন।');
                    return;
                  }
                  setDialogState(() => saving = true);
                  try {
                    await _db.from('mess_notices').insert({
                      'mess_id': widget.mess.id,
                      'title': titleText,
                      'body': bodyText,
                      'created_by': userId,
                    });
                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext, true);
                    }
                  } catch (error) {
                    // Keep the dialog (and the typed text) so the
                    // manager can retry instead of retyping.
                    if (dialogContext.mounted) {
                      setDialogState(() {
                        saving = false;
                        saveError = friendlyErrorMessage(
                          error,
                          fallback: 'নোটিশ দেওয়া যায়নি। আবার চেষ্টা করুন।',
                        );
                      });
                    }
                  }
                }

                return PopScope(
                  canPop: !saving,
                  child: AlertDialog(
                    title: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppColors.primarySoft,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.campaign_outlined,
                            color: AppColors.primaryDark,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(child: Text('নতুন নোটিশ')),
                      ],
                    ),
                    content: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextField(
                              controller: title,
                              autofocus: true,
                              enabled: !saving,
                              maxLength: 120,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: 'শিরোনাম',
                                hintText: 'যেমন: কাল বাজার হবে না',
                                errorText: titleError,
                                counterText: '',
                              ),
                              onChanged: (_) {
                                if (titleError != null) {
                                  setDialogState(() => titleError = null);
                                }
                              },
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: body,
                              enabled: !saving,
                              maxLength: 2000,
                              minLines: 3,
                              maxLines: 5,
                              decoration: InputDecoration(
                                labelText: 'বিস্তারিত',
                                hintText: 'সবাইকে যা জানাতে চান লিখুন',
                                alignLabelWithHint: true,
                                errorText: bodyError,
                                counterText: '',
                              ),
                              onChanged: (_) {
                                if (bodyError != null) {
                                  setDialogState(() => bodyError = null);
                                }
                              },
                            ),
                            if (saveError != null) ...[
                              const SizedBox(height: 14),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.errorSoft,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  saveError!,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.error,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    actions: [
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: saving
                                  ? null
                                  : () => Navigator.pop(dialogContext, false),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.textBlack,
                                side: const BorderSide(color: AppColors.border),
                                minimumSize: const Size(0, 52),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: const Text('বাদ দিন'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: saving ? null : submit,
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 52),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: saving
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('নোটিশ দিন'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ) ??
          false;
    } finally {
      title.dispose();
      body.dispose();
      if (mounted) setState(() => _adding = false);
    }
    if (!saved || !mounted) return;
    showCompactSnackBar(context, message: 'নোটিশ দেওয়া হয়েছে');
    await _load();
  }

  void _openHighlight() {
    final wanted = widget.highlightTitle?.trim();
    if (_highlightOpened || wanted == null || wanted.isEmpty) return;
    for (final row in _rows) {
      if ((row['title'] as String? ?? '').trim() == wanted) {
        _highlightOpened = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showNoticeDetail(row);
        });
        return;
      }
    }
  }

  void _showNoticeDetail(dynamic row) {
    final title = (row['title'] as String? ?? '').trim();
    final body = (row['body'] as String? ?? '').trim();
    final createdAt = row['created_at'] as String? ?? '';
    showEntryDetailSheet(
      context,
      title: 'নোটিশের বিবরণ',
      icon: Icons.campaign_outlined,
      rows: [
        (label: 'শিরোনাম', value: title),
        (label: 'নোটিশ', value: body),
        (label: 'সময়', value: createdAt.isEmpty ? '' : _time(createdAt)),
      ],
    );
  }

  Widget _noticeCard(dynamic row, {required bool isLatest}) {
    final title = (row['title'] as String? ?? '').trim();
    final body = (row['body'] as String? ?? '').trim();
    final createdAt = row['created_at'] as String? ?? '';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isLatest ? AppColors.primaryLight : AppColors.border,
          width: isLatest ? 1.4 : 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F7C2D12),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => _showNoticeDetail(row),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Orange pin stripe down the left edge.
                Container(
                  width: 5,
                  decoration: BoxDecoration(
                    color: isLatest
                        ? AppColors.primary
                        : AppColors.primaryLight,
                    borderRadius: const BorderRadius.horizontal(
                      left: Radius.circular(20),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 16, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: AppColors.primarySoft,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Icon(
                                Icons.campaign_outlined,
                                color: AppColors.primaryDark,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                title,
                                style: const TextStyle(
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textBlack,
                                  height: 1.35,
                                ),
                              ),
                            ),
                            if (isLatest) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: const Text(
                                  'সর্বশেষ',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (body.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            body,
                            style: const TextStyle(
                              fontSize: 14.5,
                              color: AppColors.textBlack,
                              height: 1.5,
                            ),
                          ),
                        ],
                        if (createdAt.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.schedule_outlined,
                                  size: 14,
                                  color: AppColors.primaryDark,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  _time(createdAt),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.primaryDark,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isManager = widget.mess.myRole == MessRole.manager;
    final showEmpty = !_loading && _errorMessage == null && _rows.isEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('নোটিশ বোর্ড')),
      // On the empty board the in-page button is the one clear
      // action; the FAB takes over once notices exist.
      floatingActionButton: isManager && !showEmpty
          ? FloatingActionButton.extended(
              onPressed: _adding ? null : _add,
              icon: _adding
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.add),
              label: const Text('নোটিশ দিন'),
            )
          : null,
      body: _loading
          ? const Padding(padding: EdgeInsets.all(18), child: ListSkeleton())
          : _errorMessage != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ErrorState(
                  title: 'নোটিশ আনা যায়নি',
                  message: _errorMessage!,
                  onRetry: _load,
                ),
              ),
            )
          : showEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: EmptyState(
                  icon: Icons.campaign_outlined,
                  title: 'কোনো নোটিশ নেই',
                  message: isManager
                      ? 'প্রথম নোটিশ দিন — মেসের সবাই এখানে দেখতে পাবে।'
                      : 'ম্যানেজার নোটিশ দিলে এখানে দেখা যাবে।',
                  action: isManager
                      ? FilledButton.icon(
                          onPressed: _adding ? null : _add,
                          icon: _adding
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.add),
                          label: const Text('নোটিশ দিন'),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 52),
                            padding: const EdgeInsets.symmetric(horizontal: 28),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        )
                      : null,
                ),
              ),
            )
          : LogoRingRefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                key: const PageStorageKey('notice'),
                physics: const AlwaysScrollableScrollPhysics(),
                // Bottom room so the FAB never covers the last card.
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 96),
                itemCount: _rows.length,
                itemBuilder: (context, i) =>
                    _noticeCard(_rows[i], isLatest: i == 0),
              ),
            ),
    );
  }
}

/// Auto notification feed: every meal/bazar/deposit/expense entry
/// creates one card (trigger in the database). Mess Manager-style
/// cards: peach circle with a line icon, title, footer kind + time.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.mess,
    required this.accountsController,
    this.scrollController,
  });
  final Mess mess;
  final AccountsController accountsController;

  /// Tab-shell controller: scroll place kept across tabs,
  /// re-tapping the tab scrolls back to top.
  final ScrollController? scrollController;
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<MessNotification>> _future;
  final _live = LiveRefresher();
  String _signature = '';

  @override
  void initState() {
    super.initState();
    _future = widget.accountsController.notifications(widget.mess.id);
    _live.start(_refreshSilently);
  }

  @override
  void dispose() {
    _live.dispose();
    super.dispose();
  }

  /// New notifications appear on the open feed by themselves;
  /// unchanged data never rebuilds or flashes a skeleton.
  Future<void> _refreshSilently() async {
    final rows = await widget.accountsController.notifications(widget.mess.id);
    final signature = rows.map((r) => '${r.id}|${r.title}|${r.body}').join(';');
    if (!mounted || signature == _signature) return;
    _signature = signature;
    setState(() => _future = Future.value(rows));
  }

  /// Icon, footer label, icon colour and circle colour for a
  /// feed row. A decided meal request must read at a glance:
  /// approved = green tick, rejected = red cross (derived from
  /// the row text; see mealRequestDecisionOf). Showing the
  /// same tick for a rejection was the reported bug.
  (IconData, String, Color, Color) _styleFor(MessNotification row) {
    if (row.kind == 'meal_request_decided') {
      return switch (mealRequestDecisionOf(row)) {
        MealRequestDecision.approved => (
          Icons.check_circle,
          notificationKindLabel(row.kind),
          AppColors.success,
          const Color(0xFFDCFCE7),
        ),
        MealRequestDecision.rejected => (
          Icons.cancel,
          notificationKindLabel(row.kind),
          AppColors.error,
          AppColors.errorSoft,
        ),
        MealRequestDecision.unknown => (
          Icons.task_alt_outlined,
          notificationKindLabel(row.kind),
          AppColors.primary,
          AppColors.primarySoft,
        ),
      };
    }
    return (
      switch (row.kind) {
        'meal' => Icons.soup_kitchen_outlined,
        'deposit' => Icons.savings_outlined,
        'bazar' => Icons.shopping_cart_outlined,
        'bazar_duty' => Icons.shopping_basket_outlined,
        'expense' => Icons.receipt_long_outlined,
        'join_request' => Icons.person_add_alt_outlined,
        'join_approved' => Icons.check_circle_outline,
        'meal_request' => Icons.restaurant_outlined,
        'permission' => Icons.verified_user_outlined,
        'month_closed' => Icons.lock_outline,
        'month_started' => Icons.calendar_month_outlined,
        _ => Icons.campaign_outlined,
      },
      notificationKindLabel(row.kind),
      AppColors.primary,
      AppColors.primarySoft,
    );
  }

  String _when(DateTime t) => formatBanglaDateTime(t);

  /// Tap a card: go to the place it is about (notice
  /// detail, duty, chat, meal request, history...).
  void _openDeepLink(MessNotification row) {
    final route = notificationRouteForKind(row.kind);
    if (route == '/dashboard') {
      Navigator.of(context).popUntil((r) => r.isFirst);
      return;
    }
    if (route == '/notice') {
      Navigator.of(context).pushNamed(
        route,
        arguments: (widget.mess, row.body.split('\n').first.trim()),
      );
      return;
    }
    Navigator.of(context).pushNamed(route, arguments: widget.mess);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('নোটিফিকেশন'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => setState(() {
              _future = widget.accountsController.notifications(widget.mess.id);
            }),
          ),
        ],
      ),
      body: FutureBuilder<List<MessNotification>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(18),
              child: ListSkeleton(),
            );
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: ErrorState(
                  title: 'নোটিফিকেশন আনা যায়নি',
                  message: friendlyErrorMessage(snapshot.error!),
                  onRetry: () => setState(() {
                    _future = widget.accountsController.notifications(
                      widget.mess.id,
                    );
                  }),
                ),
              ),
            );
          }
          // Chat messages never appear in the notification
          // feed list (Rayhan, 2026-12-31): chat has its own
          // screen and badge; the push still arrives. Rows
          // stay in the DB (badge counting reads them through
          // a separate path), just not in this list.
          final rows = [
            for (final row in snapshot.data ?? const <MessNotification>[])
              if (row.kind != 'chat_message' && row.type != 'chat_message') row,
          ];
          if (rows.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'এখনো কোনো নোটিফিকেশন নেই।\nমিল, বাজার, জমা বা খরচ যোগ হলেই এখানে দেখা যাবে।',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textBlack),
                ),
              ),
            );
          }
          return LogoRingRefreshIndicator(
            onRefresh: () async {
              final f = widget.accountsController.notifications(widget.mess.id);
              setState(() => _future = f);
              await f;
            },
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              controller: widget.scrollController,
              key: const PageStorageKey('notifications'),
              padding: const EdgeInsets.all(16),
              itemCount: rows.length,
              itemBuilder: (context, i) {
                // Repair legacy date/amount titles even if a
                // row reached the screen unnormalised.
                final row = normalizeNotification(rows[i]);
                final (icon, kindLabel, iconColor, iconBackground) = _styleFor(
                  row,
                );
                // নতুন মাস শুরু stands out from the feed
                // (Rayhan, 2026-12-31): warm highlighted card,
                // orange border and a নতুন মাস badge, instead
                // of looking like every other card.
                final isNewMonth = row.kind == 'month_started';
                return Container(
                  key: isNewMonth
                      ? const ValueKey('notification-month-started')
                      : null,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: isNewMonth ? AppColors.primarySoft : Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: isNewMonth
                        ? Border.all(color: AppColors.primary, width: 1.5)
                        : null,
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0F292524),
                        blurRadius: 14,
                        offset: Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _openDeepLink(row),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    // White disc on the highlighted
                                    // নতুন মাস card; its usual soft
                                    // orange would vanish into it.
                                    color: isNewMonth
                                        ? Colors.white
                                        : iconBackground,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(icon, size: 23, color: iconColor),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              row.title,
                                              style: const TextStyle(
                                                fontSize: 15.5,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.textBlack,
                                                height: 1.35,
                                              ),
                                            ),
                                          ),
                                          if (isNewMonth) ...[
                                            const SizedBox(width: 8),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 9,
                                                    vertical: 3,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: AppColors.primary,
                                                borderRadius:
                                                    BorderRadius.circular(999),
                                              ),
                                              child: const Text(
                                                'নতুন মাস',
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (row.body.isNotEmpty &&
                                          row.body != row.title) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          row.body,
                                          style: const TextStyle(
                                            fontSize: 14.5,
                                            height: 1.4,
                                            color: AppColors.textBlack,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Icon(
                                  Icons.notifications_none,
                                  size: 15,
                                  color: AppColors.textBlack,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  kindLabel,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textBlack,
                                  ),
                                ),
                                const Spacer(),
                                const Icon(
                                  Icons.schedule,
                                  size: 15,
                                  color: AppColors.textBlack,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  _when(row.createdAt),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textBlack,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// Help page with expandable FAQ.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key, this.scrollController});

  /// Tab-shell controller: scroll place kept across tabs,
  /// re-tapping the tab scrolls back to top.
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    const items = [
      (
        'মিল আড্ডা কি সম্পূর্ণ free?',
        'হ্যাঁ। মিল, বাজার, জমা, PDF রিপোর্ট, চ্যাট, বাজার ডিউটি, নোটিশ — '
            'সব feature সবার জন্য free। কোনো subscription বা premium প্যাকেজ নেই।',
      ),
      (
        'মেস তৈরি / যোগ দেবো কীভাবে?',
        'ম্যানেজার মেস তৈরি করে invite link পাঠাবেন। link-এ tap করে '
            'register/login করলে যোগ দেওয়ার অনুরোধ যাবে, '
            'ম্যানেজার অনুমোদন করলেই সদস্য হবেন। '
            'একজন একটি মেসেই থাকতে পারবেন।',
      ),
      (
        'কে হিসাব যোগ করতে পারবে?',
        'শুধু ম্যানেজার মিল, বাজার, জমা আর খরচ যোগ করতে পারবেন। '
            'সাধারণ সদস্যরা সব হিসাব, নিজের ব্যালেন্স, রিপোর্ট আর '
            'notification দেখতে পারবেন, কিন্তু হিসাব বদলাতে পারবেন না।',
      ),
      (
        'মিল রেট কীভাবে হিসাব হয়?',
        'মিল রেট = মোট বাজার খরচ ÷ মোট মিল। যেমন বাজার 18,000 টাকা '
            'আর মোট মিল 300 হলে রেট 60 টাকা। প্রত্যেকের মিল খরচ = '
            'নিজের মিল × রেট।',
      ),
      (
        'সকাল/দুপুর/রাত মিল কীভাবে বসাবো?',
        'মিল যোগ করার screen-এ সবার নামের নিচে সকাল, দুপুর, রাত — '
            'তিন বেলায় +/− button আছে। প্রতিবার + চাপলে 0.5 মিল বাড়ে। '
            'যে বেলা খায়নি সেখানে 0 রাখুন।',
      ),
      (
        'অন্যান্য খরচ কার মধ্যে ভাগ হবে?',
        'খরচ যোগ করার সময় select করা সদস্যদের মধ্যেই খরচটা সমান ভাগ হবে। '
            'কাউকে select না করলে সবার মধ্যে ভাগ হবে।',
      ),
      (
        'পাবে / দেবে মানে কী?',
        'জমা থেকে মিল খরচ আর অন্যান্য খরচের ভাগ বাদ দিলে ব্যালেন্স বের হয়। '
            'ধনাত্মক হলে পাবে (সে মেস থেকে টাকা ফেরত পাবে), '
            'ঋণাত্মক হলে দেবে (তাকে টাকা দিতে হবে)।',
      ),
      (
        'মাস বন্ধ করলে কী হয়?',
        'ম্যানেজার যেকোনো দিন মাস বন্ধ করতে পারবেন। বন্ধ মাসে আর '
            'কোনো হিসাব যোগ বা মোছা যাবে না, সবার কাছে notification '
            'আর PDF রিপোর্ট যাবে। তারপর আগের সব সদস্য নিয়েই নতুন '
            'মাস শুরু করা যাবে।',
      ),
      (
        'PDF রিপোর্ট কীভাবে পাবো?',
        'মেনু থেকে মাসিক রিপোর্টে যান, তারপর PDF রিপোর্ট button-এ tap করুন। '
            'সবার মিল, জমা, খরচ আর পাবে-দেবে এক PDF-এ share করা যাবে।',
      ),
      ('যোগাযোগ', 'কোনো সমস্যা হলে mail করুন: miladda@rayhanabedin.tech'),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('সাহায্য')),
      body: ListView(
        controller: scrollController,
        padding: const EdgeInsets.all(18),
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'সরাসরি যোগাযোগ',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                const Text(
                  'কোনো সমস্যা বা পরামর্শ থাকলে mail করুন:',
                  style: TextStyle(color: AppColors.textBlack),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'miladda@rayhanabedin.tech',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.copy_rounded),
                      color: AppColors.primaryDark,
                      onPressed: () async {
                        await Clipboard.setData(
                          const ClipboardData(
                            text: 'miladda@rayhanabedin.tech',
                          ),
                        );
                        if (context.mounted) {
                          showCompactSnackBar(
                            context,
                            message: 'ইমেইল কপি হয়েছে',
                          );
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          for (final item in items)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text(
                  item.$1,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.$2,
                    style: const TextStyle(
                      color: AppColors.textBlack,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
