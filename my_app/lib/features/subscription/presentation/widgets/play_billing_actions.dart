import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/play_billing_provider.dart';

class PlayBillingActions extends ConsumerStatefulWidget {
  const PlayBillingActions({
    super.key,
    required this.hasActiveSubscription,
    required this.canPurchase,
  });
  final bool hasActiveSubscription;
  final bool canPurchase;
  @override
  ConsumerState<PlayBillingActions> createState() => _PlayBillingActionsState();
}

class _PlayBillingActionsState extends ConsumerState<PlayBillingActions> {
  @override
  void initState() {
    super.initState();
    scheduleMicrotask(() {
      if (mounted) unawaited(ref.read(playBillingProvider.notifier).load());
    });
  }

  Future<void> _manage() async {
    try {
      final opened = await launchUrl(
        Uri.https('play.google.com', '/store/account/subscriptions'),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) throw StateError('Launch failed');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Open Google Play > Payments & subscriptions > Subscriptions to manage your plan.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playBillingProvider);
    final controller = ref.read(playBillingProvider.notifier);
    final busy = state.pending || state.loading;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Song List Premium',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Access boards, songs, set lists and personal edits. Internet is required for periodic subscription verification.',
            ),
            if (state.error case final error?) ...[
              const SizedBox(height: 12),
              Text(error, semanticsLabel: error),
              TextButton(
                onPressed: busy ? null : controller.load,
                child: const Text('Retry Google Play'),
              ),
            ],
            if (!widget.hasActiveSubscription)
              for (final plan in state.plans) ...[
                const SizedBox(height: 16),
                Text(
                  plan.product.title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '${plan.product.price} every ${plan.period}. Automatically renews until canceled in Google Play. Cancel before renewal to avoid the next charge.',
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: busy || !widget.canPurchase
                      ? null
                      : () => controller.buy(plan),
                  child: Text(
                    'Subscribe · ${plan.product.price} / ${plan.period}',
                  ),
                ),
              ],
            if (widget.hasActiveSubscription)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'You already have Premium access. Manage your existing subscription with its original billing provider.',
                ),
              ),
            if (!widget.hasActiveSubscription && !widget.canPurchase)
              const Text(
                'Verify your current subscription status before purchasing.',
              ),
            if (state.message case final message?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(message),
              ),
            TextButton(
              onPressed: state.loading ? null : controller.restore,
              child: const Text('Restore purchases'),
            ),
            TextButton(
              onPressed: _manage,
              child: const Text('Manage Google Play subscriptions'),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton(
                  onPressed: () => context.push('/privacy'),
                  child: const Text('Privacy Policy'),
                ),
                TextButton(
                  onPressed: () => context.push('/terms'),
                  child: const Text('Terms of Service'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
