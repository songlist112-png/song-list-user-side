import 'package:flutter/material.dart';

import '../../../../core/constants/env.dart';

class LegalSection {
  final String title;
  final String body;

  const LegalSection({required this.title, required this.body});
}

class LegalPolicyPage extends StatelessWidget {
  static const _backgroundTop = Color(0xFF0A3A82);
  static const _backgroundBottom = Color(0xFF062A68);

  final String title;
  final List<LegalSection> sections;

  const LegalPolicyPage({
    super.key,
    required this.title,
    required this.sections,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: _backgroundBottom,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_backgroundTop, _backgroundBottom],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 20, 20),
                child: Row(
                  children: [
                    _GlassBackButton(onPressed: () => Navigator.pop(context)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 30, 20, 40),
                    children: [
                      for (var i = 0; i < sections.length; i++) ...[
                        if (i > 0) const SizedBox(height: 26),
                        _SectionBlock(index: i + 1, section: sections[i]),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassBackButton extends StatelessWidget {
  const _GlassBackButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 24),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
    );
  }
}

class _SectionBlock extends StatelessWidget {
  const _SectionBlock({required this.index, required this.section});

  final int index;
  final LegalSection section;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${index.toString().padLeft(2, '0')}. ${section.title}',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: colors.onSurface,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          section.body,
          style: TextStyle(
            fontSize: 13.5,
            color: colors.onSurfaceVariant,
            height: 1.55,
          ),
        ),
      ],
    );
  }
}

List<LegalSection> termsOfServiceSections() => const [
  LegalSection(
    title: 'Song List',
    body:
        'Updated 17 November 2026. Song List is operated by Anthony Crausus. '
        'Use the app to organize song boards, set lists, attachments and personal edits. '
        'Contact: ${Env.privacyContactEmail}.',
  ),
  LegalSection(
    title: 'Account and acceptable use',
    body:
        'Keep your account secure. Do not access other users’ data, interfere with the service, '
        'upload harmful files or use the service for unlawful activity.',
  ),
  LegalSection(
    title: 'Content rights',
    body:
        'Upload or use only lyrics, recordings, images and other material you own or have permission to use. '
        'Using Song List does not grant copyright or redistribution rights to songs or library content. '
        'You authorize storage and processing of your submitted content to provide synchronization and app features. '
        'Send copyright concerns to ${Env.privacyContactEmail} with details identifying the material.',
  ),
  LegalSection(
    title: 'Subscriptions',
    body:
        'The initial app-access trial lasts 60 calendar days in U.S. Eastern time and does not itself start a paid subscription. '
        'Android in-app purchases use Google Play. Price and billing period are shown before purchase. '
        'Auto-renewing subscriptions continue until canceled in Google Play; cancel before renewal to avoid the next charge. '
        'Refunds are handled under the billing provider’s applicable rules. '
        'A subscription acquired separately remains subject to its original provider’s terms. '
        'Account deletion does not automatically cancel subscription renewal.',
  ),
  LegalSection(
    title: 'Availability and account deletion',
    body:
        'Internet is required for synchronization and periodic subscription verification. '
        'Offline access is limited; unsynced changes can be lost if local app data is removed. '
        'Request account deletion from Settings > Request account deletion or email ${Env.privacyContactEmail}. '
        'We aim to fulfill verified requests within 30 days. We will explain any records retained for legal, security or payment obligations.',
  ),
  LegalSection(
    title: 'Changes and contact',
    body:
        'Review the published version of these terms before use. Questions about service, subscriptions, '
        'content rights or these terms can be sent to ${Env.privacyContactEmail}.',
  ),
];

List<LegalSection> privacyPolicySections() => const [
  LegalSection(
    title: 'Operator and contact',
    body:
        'Updated 17 November 2026. Song List is operated by Anthony Crausus. '
        'For privacy questions or account/data deletion requests, email ${Env.privacyContactEmail}.',
  ),
  LegalSection(
    title: 'Data handled by the app',
    body:
        'Google sign-in provides account identifiers and profile information, including your email, name and avatar when available. '
        'Song List stores your profile, preferences, subscription status, boards, song lists, personal edits, '
        'files you choose to attach, support messages and support images. '
        'The app keeps local copies and a queue of unsynced changes to support offline work.',
  ),
  LegalSection(
    title: 'Purposes and service providers',
    body:
        'Google provides sign-in and Google Play purchases. Supabase provides account authentication, '
        'database, file storage and synchronization. Your account information and submitted content are processed '
        'to sign you in, provide app features, synchronize devices, validate access and respond to support requests. '
        'Support personnel can access submitted support messages and attachments to assist you. '
        'When connected, synchronization may also run in the background.',
  ),
  LegalSection(
    title: 'Payments',
    body:
        'Google Play processes Android in-app payments. Song List receives purchase identifiers, product and subscription '
        'state, and expiry information to verify access; payment credentials are not entered into Song List. '
        'Subscriptions acquired separately are handled by their original provider, which may be Stripe. '
        'Those providers maintain their own privacy policies and payment records.',
  ),
  LegalSection(
    title: 'Files and security',
    body:
        'Only files you choose through the system picker are attached or uploaded by the app. '
        'Network requests use HTTPS to configured services; access to account data is controlled by authentication '
        'and server authorization. No storage or security system is risk free. '
        'Do not include passwords, payment credentials or unnecessary sensitive information in support messages.',
  ),
  LegalSection(
    title: 'Retention and deletion',
    body:
        'Account content is retained while your account is in use. Request deletion in Settings > Request account deletion, '
        'from the expired-access screen, or by emailing ${Env.privacyContactEmail} with “Song List account deletion” and your account email. '
        'No app installation or active subscription is needed to email a request. We may verify ownership without asking for your password. '
        'We aim to fulfill verified requests within 30 days, deleting your account, profile, personal boards, songs, edits, attachments '
        'and support history. Shared library content remains. Records required for legal, payment or security obligations may be retained; '
        'we will explain the reason and applicable period. Service-provider backups follow their retention processes. '
        'Submitting a request does not mean deletion has finished. Cancel subscription renewals separately with the original provider. '
        'After fulfillment, clear app data on your devices to remove remaining local copies.',
  ),
];
