import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../models/operator_models.dart';
import '../repositories/operator_repository.dart';
import '../theme/app_theme.dart';

class ProfileScreen extends StatelessWidget {
  final OperatorProfile profile;
  final OperatorRepository repository;
  final VoidCallback onToggleLanguage;
  final VoidCallback onSignOut;

  const ProfileScreen({
    super.key,
    required this.profile,
    required this.repository,
    required this.onToggleLanguage,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: AppTheme.primaryGreen,
                  child: Text(
                    profile.fullName.isNotEmpty
                        ? profile.fullName[0].toUpperCase()
                        : 'O',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.fullName,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        profile.phone ?? '—',
                        style: const TextStyle(color: AppTheme.textSecondary),
                      ),
                      const SizedBox(height: 6),
                      Chip(
                        label: Text(
                          repository.isLiveBackend
                              ? s.liveModeBadge
                              : s.demoModeBadge,
                        ),
                        backgroundColor: repository.isLiveBackend
                            ? const Color(0xFFECFDF5)
                            : const Color(0xFFFFFBEB),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: ListTile(
            leading: const Icon(Icons.translate, color: AppTheme.primaryGreen),
            title: Text(
              s.t('Language', 'भाषा'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(s.isHindi ? 'हिन्दी (Hindi)' : 'English'),
            trailing: FilledButton.tonal(
              onPressed: onToggleLanguage,
              child: Text(s.isHindi ? 'English' : 'हिन्दी'),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: ListTile(
            leading: const Icon(Icons.badge_outlined, color: AppTheme.infoBlue),
            title: Text(
              s.t('Role & Access', 'भूमिका और अनुमति'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              s.t(
                'Operator (${profile.role}) — restricted to assigned jobs only',
                'ऑपरेटर (${profile.role}) — केवल सौंपे गए काम',
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.dangerRed,
            side: const BorderSide(color: AppTheme.dangerRed, width: 1.5),
          ),
          onPressed: onSignOut,
          icon: const Icon(Icons.logout),
          label: Text(s.signOut),
        ),
      ],
    );
  }
}
