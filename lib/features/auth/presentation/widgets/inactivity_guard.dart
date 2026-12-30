import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/providers/app_settings_provider.dart';
import '../../providers/auth_provider.dart';

/// Wraps authenticated screens and automatically signs the user out after a
/// configurable period of inactivity (default: 30 minutes), showing a
/// countdown warning dialog before forcing logout.
class InactivityGuard extends ConsumerStatefulWidget {
  const InactivityGuard({
    super.key,
    required this.child,
    required this.navigatorKey,
    this.warningWindow = const Duration(seconds: 60),
  });

  final Widget child;
  final GlobalKey<NavigatorState> navigatorKey;
  final Duration warningWindow;

  @override
  ConsumerState<InactivityGuard> createState() => _InactivityGuardState();
}

class _InactivityGuardState extends ConsumerState<InactivityGuard>
    with WidgetsBindingObserver {
  Timer? _idleTimer;
  Timer? _countdownTimer;
  bool _dialogVisible = false;
  int _secondsRemaining = 0;
  final ValueNotifier<int> _countdownNotifier = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKeyEvent);
    WidgetsBinding.instance.addPostFrameCallback((_) => _resetIdleTimer());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKeyEvent);
    _idleTimer?.cancel();
    _countdownTimer?.cancel();
    _countdownNotifier.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(ref.read(authProvider.notifier).refreshSessionStatus());
    }
  }

  bool _onKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      _onUserActivity();
    }
    return false;
  }

  void _onUserActivity() {
    if (_dialogVisible) return;
    _resetIdleTimer();
  }

  void _resetIdleTimer() {
    _idleTimer?.cancel();
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final totalTimeout = ref.read(inactivityTimeoutProvider);
    final effectiveWarning = totalTimeout > widget.warningWindow
        ? widget.warningWindow
        : Duration(seconds: (totalTimeout.inSeconds / 2).ceil().clamp(5, 60));

    final delayBeforeWarning = totalTimeout - effectiveWarning;

    _idleTimer = Timer(
      delayBeforeWarning,
      () => _showTimeoutWarning(effectiveWarning.inSeconds),
    );
  }

  void _showTimeoutWarning(int countdownSeconds) {
    if (!mounted || _dialogVisible) return;
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final dialogContext = widget.navigatorKey.currentContext;
    if (dialogContext == null || !dialogContext.mounted) {
      _performTimeoutSignOut();
      return;
    }

    _dialogVisible = true;
    _secondsRemaining = countdownSeconds;
    _countdownNotifier.value = _secondsRemaining;

    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      _secondsRemaining--;
      _countdownNotifier.value = _secondsRemaining;
      if (_secondsRemaining <= 0) {
        timer.cancel();
        if (_dialogVisible && dialogContext.mounted) {
          Navigator.of(dialogContext, rootNavigator: true).pop();
        }
        _dialogVisible = false;
        _performTimeoutSignOut();
      }
    });

    showDialog<void>(
      context: dialogContext,
      barrierDismissible: false,
      builder: (ctx) {
        return Consumer(
          builder: (context, ref, _) {
            final strings = ref.watch(appStringsProvider);
            return AlertDialog(
              icon: const Icon(Icons.timer_outlined, size: 32),
              title: Text(strings.inactivityWarningTitle),
              content: ValueListenableBuilder<int>(
                valueListenable: _countdownNotifier,
                builder: (_, seconds, _) {
                  return Text(strings.inactivityWarningBody(seconds));
                },
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    _countdownTimer?.cancel();
                    _dialogVisible = false;
                    Navigator.of(ctx).pop();
                    _performTimeoutSignOut();
                  },
                  child: Text(strings.logoutButton),
                ),
                FilledButton(
                  onPressed: () {
                    _countdownTimer?.cancel();
                    _dialogVisible = false;
                    Navigator.of(ctx).pop();
                    _resetIdleTimer();
                  },
                  child: Text(strings.staySignedIn),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _performTimeoutSignOut() async {
    _idleTimer?.cancel();
    _countdownTimer?.cancel();
    await ref
        .read(authProvider.notifier)
        .signOut(reason: 'INACTIVITY_TIMEOUT');
  }

  @override
  Widget build(BuildContext context) {
    // Re-arm timer whenever the timeout setting or user changes.
    ref.listen<Duration>(inactivityTimeoutProvider, (_, _) {
      _resetIdleTimer();
    });
    ref.listen(currentUserProvider, (_, user) {
      if (user == null) {
        _idleTimer?.cancel();
        _countdownTimer?.cancel();
        _dialogVisible = false;
      } else {
        _resetIdleTimer();
      }
    });

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _onUserActivity(),
      onPointerMove: (_) => _onUserActivity(),
      child: widget.child,
    );
  }
}
