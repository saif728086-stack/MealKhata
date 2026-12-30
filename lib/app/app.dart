import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/app_update.dart';
import '../core/config/supabase_config.dart';
import '../core/constants/app_constants.dart';
import '../core/invite_link.dart';
import '../core/notification_deep_link.dart';
import '../core/pending_invite.dart';
import '../core/push_notifications.dart';
import '../features/accounts/data/supabase_accounts_repository.dart';
import '../features/accounts/domain/accounts.dart';
import '../features/accounts/presentation/accounts_controller.dart';
import '../features/auth/data/supabase_auth_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../features/mess/data/supabase_mess_repository.dart';
import '../features/mess/domain/mess_repository.dart';
import '../features/mess/presentation/mess_controller.dart';
import 'routes/app_routes.dart';
import 'theme/app_theme.dart';

/// Root widget of the Mil Adda app.
///
/// Dependency injection happens here, in one place: repositories
/// are created once and handed to their controllers, which the
/// routes pass into the screens. Tests can inject mock
/// repositories through the constructor.
///
/// NOTE: the default repositories are the pending Supabase
/// implementations, so real login and mess operations are not
/// available yet and the app says so honestly instead of
/// pretending they worked.
class MilAddaApp extends StatefulWidget {
  const MilAddaApp({
    super.key,
    this.authRepository,
    this.messRepository,
    this.accountsRepository,
    this.inviteLinkStream,
    this.initialInviteLink,
  });

  /// Optional repository overrides, used by tests and previews.
  final AuthRepository? authRepository;
  final MessRepository? messRepository;
  final AccountsRepository? accountsRepository;

  /// Invite link sources, overridable in tests. When null the real
  /// platform links (app_links) are used.
  final Stream<Uri>? inviteLinkStream;
  final Future<Uri?> Function()? initialInviteLink;

  @override
  State<MilAddaApp> createState() => _MilAddaAppState();
}

class _MilAddaAppState extends State<MilAddaApp> {
  late final AuthController _authController = AuthController(
    widget.authRepository ?? const SupabaseAuthRepository(),
  );
  late final MessController _messController = MessController(
    widget.messRepository ?? const SupabaseMessRepository(),
  );
  late final AccountsController _accountsController = AccountsController(
    widget.accountsRepository ?? const SupabaseAccountsRepository(),
  );

  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final _CurrentRouteObserver _routeObserver = _CurrentRouteObserver();
  StreamSubscription<Uri>? _linkSubscription;

  /// Code already opened as the initial route (cold start), so the
  /// same link arriving again via app_links does not push twice.
  String? _initialJoinCode;
  String? _lastHandledCode;
  DateTime? _lastHandledAt;

  @override
  void initState() {
    super.initState();
    final initialRoute = _initialRoute();
    if (initialRoute.startsWith('/join/')) {
      _initialJoinCode = initialRoute.substring('/join/'.length);
    }
    _authController.addListener(_onAuthChanged);
    _listenForInviteLinks();
    PushNotifications.onTap = _handleNotificationTap;
    // Silent update check shortly after launch (real app only,
    // not tests). Shows a dialog only when a newer version exists.
    if (SupabaseConfig.initialized) {
      Future.delayed(const Duration(seconds: 4), () {
        if (!mounted) return;
        final navigatorContext = _navigatorKey.currentContext;
        if (navigatorContext != null) {
          // ignore: use_build_context_synchronously
          checkForAppUpdate(navigatorContext);
        }
      });
    }
  }

  /// Invite links are handled here, not by Flutter's built-in deep
  /// linking (disabled in AndroidManifest): on warm start Flutter
  /// turned miladdajoin://join/CODE into route "/CODE", which fell
  /// through to the login screen even for a signed-in user.
  Future<void> _listenForInviteLinks() async {
    try {
      final stream = widget.inviteLinkStream ?? AppLinks().uriLinkStream;
      _linkSubscription = stream.listen(
        (uri) => _handleInviteLink(uri),
        onError: (_) {},
      );
    } catch (_) {
      // No platform link support (tests/preview); links simply
      // will not arrive.
    }
    try {
      final initial =
          await (widget.initialInviteLink?.call() ??
              AppLinks().getInitialLink());
      if (initial != null) {
        _handleInviteLink(initial, initial: true);
      }
    } catch (_) {
      // Same as above.
    }
  }

  void _handleInviteLink(Uri uri, {bool initial = false}) {
    // Supabase auth-callback and any non-invite link: ignore.
    final code = inviteCodeFromUri(uri);
    if (code == null || !mounted) return;

    // Cold start: the initial route already is this join screen.
    if (initial && code == _initialJoinCode) return;
    // Same link delivered twice (initial + stream) within seconds.
    final now = DateTime.now();
    if (code == _lastHandledCode &&
        _lastHandledAt != null &&
        now.difference(_lastHandledAt!) < const Duration(seconds: 5)) {
      return;
    }
    // Already looking at this join screen.
    if (_routeObserver.currentRouteName == '/join/$code') return;

    _lastHandledCode = code;
    _lastHandledAt = now;
    // Remember first: if login/register is still needed, the join
    // continues automatically after login (PendingInvite).
    PendingInvite.save(code);

    void navigate() {
      final navigator = _navigatorKey.currentState;
      if (navigator == null) return;
      if (initial) {
        // Replace splash/login so its timer cannot replace the
        // join screen afterwards.
        navigator.pushNamedAndRemoveUntil('/join/$code', (_) => false);
      } else {
        navigator.pushNamed('/join/$code');
      }
    }

    if (_navigatorKey.currentState == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => navigate());
    } else {
      navigate();
    }
  }

  /// Push tap deep link: land on the place the notification
  /// is about (notice/duty/chat/meal request/...).
  Future<void> _handleNotificationTap(Map<String, dynamic> data) async {
    final kind = data['kind'] as String? ?? '';
    final messId = data['mess_id'] as String? ?? '';
    // Cold start: splash/session may still be settling.
    for (var attempt = 0; attempt < 20; attempt++) {
      if (!mounted) return;
      final navigator = _navigatorKey.currentState;
      final signedIn =
          SupabaseConfig.initialized &&
          Supabase.instance.client.auth.currentSession != null;
      if (navigator != null && signedIn) {
        if (_messController.myMesses.isEmpty) {
          await _messController.loadMyMesses(claim: false);
        }
        final messes = _messController.myMesses;
        if (messes.isEmpty) return;
        final mess = messes.firstWhere(
          (m) => m.id == messId,
          orElse: () => messes.first,
        );
        final route = notificationRouteForKind(kind);
        // Dashboard underneath the target, always: on cold
        // start the stack is just the splash, and pushing
        // e.g. /duty onto it made back land on a spent
        // splash that never moved on (Rayhan, 2026-12-31).
        if (route == AppRoutes.notice) {
          // Notice body starts with its title line.
          final body = data['body'] as String? ?? '';
          openNotificationDestination(
            navigator,
            route,
            arguments: (mess, body.split('\n').first.trim()),
          );
        } else {
          openNotificationDestination(navigator, route, arguments: mess);
        }
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  /// Session expired under the user: leave whatever screen
  /// is open and return to login (the login screen shows
  /// the সেশন শেষ message from the controller).
  void _onAuthChanged() {
    if (!_authController.sessionExpired || !mounted) return;
    if (_routeObserver.currentRouteName == AppRoutes.login) {
      _authController.consumeSessionExpired();
      return;
    }
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    _authController.consumeSessionExpired();
    navigator.pushNamedAndRemoveUntil(AppRoutes.login, (_) => false);
  }

  @override
  void dispose() {
    _authController.removeListener(_onAuthChanged);
    PushNotifications.onTap = null;
    _linkSubscription?.cancel();
    _authController.dispose();
    _messController.dispose();
    _accountsController.dispose();
    super.dispose();
  }

  String _initialRoute() {
    final platformRoute =
        WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    final joinAt = platformRoute.indexOf('/join/');
    if (joinAt >= 0) {
      return platformRoute.substring(joinAt);
    }
    return AppRoutes.splash;
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConstants.appNameBn,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      navigatorKey: _navigatorKey,
      navigatorObservers: [_routeObserver],
      // An invite link (miladda://join/CODE) wins over everything;
      // otherwise a signed-in user goes straight to the dashboard.
      initialRoute: _initialRoute(),
      onGenerateInitialRoutes: (initialRoute) {
        final signedIn =
            SupabaseConfig.initialized &&
            Supabase.instance.client.auth.currentSession != null;
        final next = initialRoute == AppRoutes.splash
            ? (signedIn ? AppRoutes.dashboard : AppRoutes.login)
            : initialRoute;
        return [
          AppRoutes.onGenerateRoute(
            _authController,
            _messController,
            _accountsController,
          )(RouteSettings(name: initialRoute, arguments: next)),
        ];
      },
      onGenerateRoute: AppRoutes.onGenerateRoute(
        _authController,
        _messController,
        _accountsController,
      ),
    );
  }
}

/// Tracks the visible route name so an invite link for the join
/// screen already on display does not push a duplicate.
class _CurrentRouteObserver extends NavigatorObserver {
  String? currentRouteName;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    currentRouteName = route.settings.name;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    currentRouteName = previousRoute?.settings.name;
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    currentRouteName = newRoute?.settings.name;
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (currentRouteName == route.settings.name) {
      currentRouteName = previousRoute?.settings.name;
    }
  }
}
