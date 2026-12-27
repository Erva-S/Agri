import 'dart:async';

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
import '../widgets/rental/rental_header.dart';
import 'finish_job_screen.dart';
import 'job_log_sheet.dart';
import 'report_breakdown_screen.dart';

class ActiveJobScreen extends StatefulWidget {
  final OperatorJob job;
  final OperatorRepository repository;
  final DraftStore draftStore;

  const ActiveJobScreen({
    super.key,
    required this.job,
    required this.repository,
    required this.draftStore,
  });

  @override
  State<ActiveJobScreen> createState() => _ActiveJobScreenState();
}

class _ActiveJobScreenState extends State<ActiveJobScreen> {
  late OperatorJob _job;
  Timer? _timer;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _job = widget.job;
    _updateElapsed();
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => _updateElapsed(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _updateElapsed() {
    final started = _job.workLog?.startedAt ?? DateTime.now();
    final diff = DateTime.now().difference(started);
    if (mounted) {
      setState(() => _elapsed = diff.isNegative ? Duration.zero : diff);
    }
  }

  Future<void> _refresh() async {
    final fresh = await widget.repository.fetchJobById(_job.id);
    if (mounted) setState(() => _job = fresh);
  }

  String _formatDuration(Duration d) {
    final h = d.inHours.toString().padLeft(2, '0');
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  Future<void> _openPauseBreakMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(
                  LucideIcons.timerOff,
                  color: AppTheme.primaryGreen,
                ),
                title: const Text('Log Downtime / Break'),
                onTap: () => Navigator.of(ctx).pop('downtime'),
              ),
              ListTile(
                leading: const Icon(
                  LucideIcons.fuel,
                  color: AppTheme.primaryGreen,
                ),
                title: const Text('Log Diesel Fill'),
                onTap: () => Navigator.of(ctx).pop('fuel'),
              ),
              ListTile(
                leading: const Icon(
                  LucideIcons.triangleAlert,
                  color: AppTheme.dangerRed,
                ),
                title: const Text('Report Breakdown'),
                onTap: () => Navigator.of(ctx).pop('breakdown'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;

    if (choice == 'downtime' || choice == 'fuel') {
      final changed = await showJobLogSheet(
        context,
        job: _job,
        diesel: choice == 'fuel',
        repository: widget.repository,
        drafts: widget.draftStore,
      );
      if (changed) await _refresh();
    } else if (choice == 'breakdown') {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ReportBreakdownScreen(
            job: _job,
            repository: widget.repository,
            draftStore: widget.draftStore,
          ),
        ),
      );
      await _refresh();
    }
  }

  Future<void> _openFinish() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FinishJobScreen(
          job: _job,
          repository: widget.repository,
          draftStore: widget.draftStore,
        ),
      ),
    );
    await _refresh();
    if (mounted && _job.status != 'in_progress') {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final inrFmt = NumberFormat('#,##,###', 'en_IN');
    final accrued =
        ((_elapsed.inMinutes / 60.0) * OperatorMockData.hourlyRateEstimateInr)
            .round();

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            RentalHeader(
              title: 'Active Job • #${_job.jobCode}',
              trailing: IconButton(
                icon: const Icon(
                  LucideIcons.triangleAlert,
                  size: 20,
                  color: AppTheme.dangerRed,
                ),
                tooltip: 'Report Breakdown',
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ReportBreakdownScreen(
                        job: _job,
                        repository: widget.repository,
                        draftStore: widget.draftStore,
                      ),
                    ),
                  );
                  await _refresh();
                },
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCFCE7),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(
                            Icons.circle,
                            size: 8,
                            color: AppTheme.primaryGreen,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Working at Farm',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _formatDuration(_elapsed),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Text(
                    'Hours:Minutes:Seconds',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Current Job',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '${_job.serviceName} • ₹${OperatorMockData.hourlyRateEstimateInr} / Hour',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 14),
                  InfoCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Accrued:',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: AppTheme.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '₹${inrFmt.format(accrued)}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  InfoCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 20,
                          backgroundColor: const Color(0xFFDCFCE7),
                          child: Text(
                            _job.farmerName[0].toUpperCase(),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryGreen,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Farmer',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                              Text(
                                _job.farmerName,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${_job.fieldName}, ${_job.village}',
                                style: const TextStyle(
                                  fontSize: 12,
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
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(AppTheme.radius),
                    onTap: _openPauseBreakMenu,
                    child: InfoCard(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: const [
                          Icon(
                            LucideIcons.pause,
                            size: 20,
                            color: AppTheme.primaryGreen,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Pause Work',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Break / Refuel / Breakdown',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            LucideIcons.chevronRight,
                            size: 18,
                            color: AppTheme.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  InfoCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.check,
                          size: 18,
                          color: AppTheme.primaryGreen,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _job.workLog != null
                              ? 'Start Meter Verified (${_job.workLog!.startMeterReading.toStringAsFixed(2)} hrs)'
                              : 'Customer OTP Verified',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(AppTheme.radius),
                    onTap: _openFinish,
                    child: InfoCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: const [
                          Icon(
                            LucideIcons.camera,
                            size: 18,
                            color: AppTheme.primaryGreen,
                          ),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Take Work Photo',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Icon(
                            LucideIcons.chevronRight,
                            size: 18,
                            color: AppTheme.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              decoration: const BoxDecoration(
                color: AppTheme.surface,
                border: Border(top: BorderSide(color: AppTheme.border)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RentalButton(
                    label: 'Complete Job · काम पूरा करें',
                    onPressed: _openFinish,
                  ),
                  TextButton(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Dharti Dispatch Support: +91 1800-120-3456',
                          ),
                        ),
                      );
                    },
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 30),
                      foregroundColor: AppTheme.textSecondary,
                    ),
                    child: const Text(
                      'Need Help? Contact Support',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
