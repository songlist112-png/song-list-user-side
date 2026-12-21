import 'dart:async';

import 'package:flutter/cupertino.dart' show CupertinoActivityIndicator;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../controllers/auth_controller.dart';

Future<void> signOutWithLoading(
  BuildContext context,
  AuthController auth, {
  Future<void> Function()? beforeSignOut,
  VoidCallback? onSuccess,
}) async {
  if (ModalRoute.of(context)?.isCurrent == false) return;

  final router = GoRouter.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final loadingRoute = PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.black54,
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (_, _, _) => PopScope<void>(
      canPop: false,
      child: SafeArea(
        child: Center(
          child: Semantics(
            label: 'Signing out',
            liveRegion: true,
            child: const CupertinoActivityIndicator(
              radius: 16,
              color: Colors.white,
            ),
          ),
        ),
      ),
    ),
  );
  unawaited(navigator.push(loadingRoute));

  try {
    if (beforeSignOut != null) await beforeSignOut();
    await auth.signOut();
  } catch (_) {
    final sessionCleared = auth.currentSession == null;
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            sessionCleared
                ? 'Signed out on this device. Could not confirm sign-out with the server.'
                : 'Could not log out. Please try again.',
          ),
        ),
      );
    }
    if (sessionCleared && navigator.mounted) router.go('/login');
    return;
  } finally {
    if (navigator.mounted && loadingRoute.isActive) {
      navigator.removeRoute(loadingRoute);
    }
  }

  if (context.mounted) onSuccess?.call();
  if (navigator.mounted) router.go('/login');
}
