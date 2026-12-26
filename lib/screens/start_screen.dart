import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../l10n/app_strings.dart';
import '../theme/app_theme.dart';
import '../widgets/rental/info_card.dart';
import '../widgets/tractor_logo.dart';

/// Entry screen letting the user choose between Farmer and Operator sign-in.
class StartScreen extends StatelessWidget {
  final VoidCallback onSelectFarmer;
  final VoidCallback onSelectOperator;
  final VoidCallback onToggleLanguage;

  const StartScreen({
    super.key,
    required this.onSelectFarmer,
    required this.onSelectOperator,
    required this.onToggleLanguage,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final h = s.isHindi;

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      onPressed: onToggleLanguage,
                      icon: const Icon(Icons.translate, size: 18),
                      label: Text(h ? 'English' : 'हिन्दी'),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryGreen,
                      borderRadius: BorderRadius.circular(18),
                      boxShadow: AppTheme.softShadow,
                    ),
                    child: Column(
                      children: [
                        const TractorLogo(
                          size: 54,
                          color: Colors.white,
                          accentColor: AppTheme.primaryGreen,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          h ? 'धरती एग्री रेंटल्स' : 'Dharti Agri Rentals',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          h
                              ? 'लॉगिन करने के लिए अपनी भूमिका चुनें'
                              : 'Choose how you want to sign in',
                          style: const TextStyle(
                            color: Color(0xFFD1FAE5),
                            fontSize: 13.5,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  _RoleCard(
                    icon: LucideIcons.sprout,
                    title: h ? 'किसान' : 'Farmer',
                    subtitle: h
                        ? 'कृषि उपकरण किराए पर लें • फिंगरप्रिंट या फेस लॉगिन'
                        : 'Rent equipment • Sign in with fingerprint or face',
                    onTap: onSelectFarmer,
                  ),
                  const SizedBox(height: 14),
                  _RoleCard(
                    icon: LucideIcons.wrench,
                    title: h ? 'ऑपरेटर' : 'Operator',
                    subtitle: h
                        ? 'सौंपे गए काम, डीज़ल और ब्रेकडाउन प्रबंधन'
                        : 'Assigned jobs, logs & breakdown reporting',
                    onTap: onSelectOperator,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _RoleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppTheme.radius),
      onTap: onTap,
      child: InfoCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: const Color(0xFFDCFCE7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 26, color: AppTheme.primaryGreen),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              LucideIcons.chevronRight,
              size: 20,
              color: AppTheme.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
