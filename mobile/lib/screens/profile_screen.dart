import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_strings.dart';
import '../models/operator_models.dart';
import '../repositories/operator_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/rental/info_card.dart';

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
      padding: const EdgeInsets.fromLTRB(
        AppTheme.gutter,
        AppTheme.space16,
        AppTheme.gutter,
        AppTheme.space24,
      ),
      children: [
        InfoCard(
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: AppTheme.primaryGreen,
                child: Text(
                  profile.fullName.isNotEmpty
                      ? profile.fullName[0].toUpperCase()
                      : 'O',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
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
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      profile.phone ?? '—',
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: repository.isLiveBackend
                            ? AppTheme.primaryGreenSoft
                            : AppTheme.accentAmberSoft,
                        borderRadius: BorderRadius.circular(
                          AppTheme.radiusPill,
                        ),
                      ),
                      child: Text(
                        repository.isLiveBackend
                            ? s.liveModeBadge
                            : s.demoModeBadge,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: repository.isLiveBackend
                              ? AppTheme.primaryGreen
                              : AppTheme.accentAmber,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTheme.space12),
        InfoCard(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppTheme.primaryGreenSoft,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              ),
              child: const Icon(
                LucideIcons.languages,
                size: 20,
                color: AppTheme.primaryGreen,
              ),
            ),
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
        const SizedBox(height: AppTheme.space12),
        InfoCard(
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppTheme.infoBlueSoft,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              ),
              child: const Icon(
                Icons.badge_outlined,
                size: 20,
                color: AppTheme.infoBlue,
              ),
            ),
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
        const SizedBox(height: AppTheme.space24),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.dangerRed,
            side: const BorderSide(color: AppTheme.dangerRed, width: 1.5),
          ),
          onPressed: onSignOut,
          icon: const Icon(LucideIcons.logOut),
          label: Text(s.signOut),
        ),
      ],
    );
  }
}
