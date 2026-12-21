import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/env.dart';

class AccountDeletionPage extends StatefulWidget {
  const AccountDeletionPage({super.key, this.requestDeletion});
  final Future<DateTime> Function()? requestDeletion;
  @override
  State<AccountDeletionPage> createState() => _AccountDeletionPageState();
}

class _AccountDeletionPageState extends State<AccountDeletionPage> {
  bool _confirmed = false;
  bool _submitting = false;
  DateTime? _requestedAt;
  String? _error;

  Future<DateTime> _requestDeletion() async {
    final result = await Supabase.instance.client.rpc(
      'request_account_deletion',
    );
    if (result is! String) {
      throw const FormatException('Invalid deletion response');
    }
    return DateTime.parse(result);
  }

  Future<void> _submit() async {
    if (!_confirmed || _submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final requestedAt = await (widget.requestDeletion ?? _requestDeletion)();
      if (mounted) setState(() => _requestedAt = requestedAt);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Could not submit deletion request. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Delete account')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (_requestedAt != null) ...[
          Text(
            'Deletion request received',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          const Text(
            'Your account and data have not been deleted yet. We aim to fulfill requests within 30 days. We may contact you to verify ownership or explain records that must be retained.',
          ),
        ] else ...[
          Text(
            'Request account and data deletion',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          const Text(
            'Request deletion of your Song List account, profile, personal boards, songs, edits, attachments and support history. Shared library content is not owned by your account. Deletion is permanent once fulfilled.',
          ),
          const SizedBox(height: 12),
          const Text(
            'Submitting a request does not cancel a subscription. Cancel renewals with the original billing provider first. For Google Play: Play Store > Payments & subscriptions > Subscriptions > Song List > Cancel subscription.',
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _confirmed,
            onChanged: _submitting
                ? null
                : (value) => setState(() => _confirmed = value ?? false),
            title: const Text(
              'I understand deletion is permanent and subscription cancellation is separate.',
            ),
          ),
          if (_error case final error?)
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          FilledButton(
            onPressed: _confirmed && !_submitting ? _submit : null,
            child: Text(
              _submitting ? 'Submitting...' : 'Submit deletion request',
            ),
          ),
        ],
        const SizedBox(height: 20),
        Text(
          'Questions or requests without the app: ${Env.privacyContactEmail}. Include “Song List account deletion” and your account email. Never send passwords or payment credentials.',
        ),
      ],
    ),
  );
}
