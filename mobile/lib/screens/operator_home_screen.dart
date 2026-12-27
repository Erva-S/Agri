import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/operator_mock_data.dart';
import '../models/operator_models.dart';
import '../repositories/operator_repository.dart';
import '../services/draft_store.dart';
import '../theme/app_theme.dart';
import '../widgets/rental/info_card.dart';
import '../widgets/rental/rental_button.dart';
import 'job_detail_screen.dart';

class OperatorHomeScreen extends StatefulWidget {
  final OperatorProfile profile;
  final OperatorRepository repository;
  final DraftStore draftStore;
  final VoidCallback onOpenJobsTab;

  const OperatorHomeScreen({
    super.key,
    required this.profile,
    required this.repository,
    required this.draftStore,
    required this.onOpenJobsTab,
  });

  @override
  State<OperatorHomeScreen> createState() => _OperatorHomeScreenState();
}

class _OperatorHomeScreenState extends State<OperatorHomeScreen> {
  bool _online = true;
  bool _showRequest = true;
  List<OperatorJob> _jobs = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadJobs();
  }

  Future<void> _loadJobs() async {
    try {
      final list = await widget.repository.fetchJobs();
      if (mounted) {
        setState(() {
          _jobs = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openJob(OperatorJob job) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => JobDetailScreen(
          jobId: job.id,
          initialJob: job,
          repository: widget.repository,
          draftStore: widget.draftStore,
        ),
      ),
    );
    await _loadJobs();
  }

  @override
  Widget build(BuildContext context) {
    final inrFmt = NumberFormat('#,##,###', 'en_IN');
    final todayJobs = _jobs
        .where((j) => !j.isUpcoming && !j.isCompleted)
        .toList();
    final primaryMachineName = todayJobs.isNotEmpty
        ? todayJobs.first.primaryMachine.name
        : OperatorMockData.primaryVehicleName;
    final primaryRegNo =
        todayJobs.isNotEmpty &&
            (todayJobs.first.primaryMachine.registrationNo?.isNotEmpty == true)
        ? todayJobs.first.primaryMachine.registrationNo!
        : OperatorMockData.primaryVehicleReg;

    return RefreshIndicator(
      onRefresh: _loadJobs,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          // Equipment-led rounded photo hero matching Farmer Home
          ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(22),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/hero_tractor.jpg',
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        Container(color: AppTheme.primaryGreen),
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          const Color(0xCC12391A),
                          const Color(0x99164E21),
                          const Color(0xEB143E1C),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Dharti Rental',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 21,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: const [
                                    Icon(
                                      LucideIcons.mapPin,
                                      size: 13,
                                      color: Color(0xFFD9F2DE),
                                    ),
                                    SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        OperatorMockData.partnerLocation,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Color(0xFFD9F2DE),
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(
                              LucideIcons.bell,
                              color: Colors.white,
                            ),
                            onPressed: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'New rental request nearby (2.8 km).',
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(
                            AppTheme.radiusPill,
                          ),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: _online
                                    ? const Color(0xFF4ADE80)
                                    : const Color(0xFFD1D5DB),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _online
                                  ? 'Online • Ready for Jobs'
                                  : 'Offline • Paused',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTheme.gutter,
              AppTheme.space16,
              AppTheme.gutter,
              AppTheme.space24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Operator Partner Profile Card
                InfoCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: const Color(0xFFDCFCE7),
                        child: Text(
                          widget.profile.fullName.isNotEmpty
                              ? widget.profile.fullName[0].toUpperCase()
                              : 'R',
                          style: const TextStyle(
                            color: AppTheme.primaryGreen,
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${widget.profile.fullName} • Partner',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              primaryMachineName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                            Text(
                              primaryRegNo,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        LucideIcons.chevronRight,
                        size: 18,
                        color: AppTheme.textSecondary,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Online status + Today's metrics
                InfoCard(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: _online
                                  ? AppTheme.primaryGreen
                                  : AppTheme.textSecondary,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _online
                                  ? 'Online (Ready for Jobs)'
                                  : 'Offline (Paused)',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Switch(
                            value: _online,
                            activeThumbColor: Colors.white,
                            activeTrackColor: AppTheme.primaryGreen,
                            onChanged: (v) => setState(() => _online = v),
                          ),
                        ],
                      ),
                      const Divider(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: _StatCol(
                              label: "Today's Earnings",
                              value:
                                  '₹${inrFmt.format(OperatorMockData.todayEarningsInr)}',
                            ),
                          ),
                          Expanded(
                            child: _StatCol(
                              label: 'Hours',
                              value: '${OperatorMockData.todayHours} hrs',
                            ),
                          ),
                          Expanded(
                            child: _StatCol(
                              label: 'Jobs Done',
                              value: '${OperatorMockData.todayJobsDone}',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_showRequest) ...[
                  const SizedBox(height: 12),
                  // New Rental Request Card (cream / amber outline)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBF2),
                      borderRadius: BorderRadius.circular(AppTheme.radius),
                      border: Border.all(
                        color: const Color(0xFFF59E0B),
                        width: 1.2,
                      ),
                      boxShadow: AppTheme.softShadow,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'New Rental Request (${OperatorMockData.incomingRequestDistanceKm})',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => setState(() => _showRequest = false),
                              child: const Icon(
                                LucideIcons.x,
                                size: 18,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _ReqRow(
                          label: 'Farmer:',
                          value: OperatorMockData.incomingFarmerName,
                          sub: OperatorMockData.incomingFarmerLocation,
                        ),
                        const SizedBox(height: 6),
                        const _ReqRow(
                          label: 'Equipment:',
                          value: OperatorMockData.incomingEquipment,
                        ),
                        const SizedBox(height: 6),
                        const _ReqRow(
                          label: 'Work:',
                          value: OperatorMockData.incomingWork,
                        ),
                        const SizedBox(height: 6),
                        const _ReqRow(
                          label: 'Earnings:',
                          value: OperatorMockData.incomingEarnings,
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Flexible(
                              flex: 2,
                              child: RentalButton(
                                label: 'Decline',
                                variant: RentalButtonVariant.outline,
                                onPressed: () =>
                                    setState(() => _showRequest = false),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 3,
                              child: RentalButton(
                                label: 'Accept Job',
                                onPressed: () {
                                  setState(() => _showRequest = false);
                                  if (todayJobs.isNotEmpty) {
                                    _openJob(todayJobs.first);
                                  } else {
                                    widget.onOpenJobsTab();
                                  }
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        "Today's Schedule",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onOpenJobsTab,
                      child: const Text('See All'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (_loading)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else if (todayJobs.isEmpty)
                  InfoCard(
                    child: Row(
                      children: const [
                        Icon(
                          LucideIcons.calendarCheck,
                          color: AppTheme.primaryGreen,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'No pending jobs for today.',
                            style: TextStyle(color: AppTheme.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...todayJobs
                      .take(3)
                      .map(
                        (job) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                              AppTheme.radius,
                            ),
                            onTap: () => _openJob(job),
                            child: InfoCard(
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDCFCE7),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: const Icon(
                                      LucideIcons.calendarDays,
                                      size: 20,
                                      color: AppTheme.primaryGreen,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Job #${job.jobCode}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          job.serviceName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: AppTheme.primaryGreen,
                                          ),
                                        ),
                                        Text(
                                          '${DateFormat("h:mm a").format(job.scheduledStart)} • ${job.village} (${job.status})',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: AppTheme.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Icon(
                                    LucideIcons.chevronRight,
                                    size: 18,
                                    color: AppTheme.textSecondary,
                                  ),
                                ],
                              ),
                            ),
                          ),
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

class _StatCol extends StatelessWidget {
  final String label;
  final String value;

  const _StatCol({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}

class _ReqRow extends StatelessWidget {
  final String label;
  final String value;
  final String? sub;

  const _ReqRow({required this.label, required this.value, this.sub});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 82,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppTheme.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (sub != null)
                Text(
                  sub!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppTheme.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
