import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/operator_models.dart';
import '../repositories/operator_repository.dart';
import '../services/draft_store.dart';
import '../theme/app_theme.dart';
import '../widgets/rental/info_card.dart';
import '../widgets/status_badge.dart';
import '../widgets/field_photo.dart';
import 'active_job_screen.dart';
import 'farmer_review_screen.dart';
import 'finish_job_screen.dart';
import 'job_log_sheet.dart';
import 'report_breakdown_screen.dart';

class JobDetailScreen extends StatefulWidget {
  final String jobId;
  final OperatorJob initialJob;
  final OperatorRepository repository;
  final DraftStore draftStore;

  const JobDetailScreen({
    super.key,
    required this.jobId,
    required this.initialJob,
    required this.repository,
    required this.draftStore,
  });

  @override
  State<JobDetailScreen> createState() => _JobDetailScreenState();
}

class _JobDetailScreenState extends State<JobDetailScreen> {
  final _uuid = const Uuid();
  late OperatorJob _job;
  bool _refreshing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _job = widget.initialJob;
  }

  Future<void> _refresh() async {
    if (!mounted || _refreshing) return;
    setState(() {
      _refreshing = true;
      _error = null;
    });
    try {
      final fresh = await widget.repository.fetchJobById(widget.jobId);
      if (mounted) setState(() => _job = fresh);
    } on OperatorException catch (e) {
      if (mounted &&
          e.isPermissionDenied &&
          ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
        return;
      }
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = AppStrings.of(context).loadError);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _callFarmer() async {
    final uri = Uri(scheme: 'tel', path: _job.farmerPhone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Phone number: ${_job.farmerPhone}')),
      );
    }
  }

  Future<void> _openStartJobSheet() async {
    final s = AppStrings.of(context);
    final primary = _job.hourMeter;
    if (primary == null) return;
    final draftKey = 'start_${_job.operatorId}_${_job.id}';
    final drafts = widget.draftStore;
    final draft = await drafts.loadDraft(draftKey);
    final requestId = (draft?['request_id'] as String?) ?? _uuid.v4();
    var reading = (draft?['start_meter'] as String?) ?? '';
    String? sheetError;
    bool saving = false;

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SingleChildScrollView(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                s.startJob,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${primary.name} • ${s.latestMeter}: ${primary.lastMeterReading.toStringAsFixed(2)} hrs',
                style: const TextStyle(color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 14),
              TextFormField(
                initialValue: reading,
                enabled: !saving,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: s.startMeter,
                  suffixText: 'hrs',
                ),
                onChanged: (v) {
                  reading = v;
                  widget.draftStore.saveDraft(draftKey, {
                    'start_meter': v,
                    'request_id': requestId,
                  });
                },
              ),
              if (sheetError != null) ...[
                const SizedBox(height: 10),
                Text(
                  sheetError!,
                  style: const TextStyle(
                    color: AppTheme.dangerRed,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (saving) return;
                        final input = reading.trim();
                        final meter = double.tryParse(input);
                        if (meter == null ||
                            !RegExp(r'^[0-9]{1,8}([.][0-9]{1,2})?$')
                                .hasMatch(input)) {
                          setSheetState(
                            () => sheetError = s.t(
                              'Enter hours with up to two decimals.',
                              'दो दशमलव तक घंटे दर्ज करें।',
                            ),
                          );
                          return;
                        }
                        setSheetState(() {
                          saving = true;
                          sheetError = null;
                        });
                        try {
                          await widget.repository.startJob(
                            jobId: _job.id,
                            startMeterReading: meter,
                            startedAt: DateTime.now(),
                            clientRequestId: requestId,
                          );
                        } catch (e) {
                          if (!ctx.mounted) return;
                          setSheetState(() {
                            saving = false;
                            sheetError = e is OperatorException
                                ? e.message
                                : s.t(
                                    'Could not confirm start. Retry or refresh.',
                                    'पुष्टि नहीं हुई। फिर प्रयास करें या रीफ़्रेश करें।',
                                  );
                          });
                          return;
                        }
                        if (ctx.mounted &&
                            ModalRoute.of(ctx)?.isCurrent == true) {
                          Navigator.of(ctx).pop();
                        }
                        await _refresh();
                        await drafts.clearDraft(draftKey);
                      },
                child: saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(s.startJob),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _log({required bool diesel}) async {
    final saved = await showJobLogSheet(
      context,
      job: _job,
      diesel: diesel,
      repository: widget.repository,
      drafts: widget.draftStore,
    );
    if (!mounted || !saved) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          AppStrings.of(context).t('Entry saved.', 'प्रविष्टि सहेजी गई।'),
        ),
      ),
    );
    await _refresh();
  }

  String _alertLabel(String? status, AppStrings s) {
    if (!widget.repository.isLiveBackend) {
      return s.t('Pending (demo only)', 'लंबित (केवल डेमो)');
    }
    return switch (status) {
      'pending' => s.t('Pending', 'लंबित'),
      'sending' => s.t('Sending', 'भेज रहे हैं'),
      'failed' => s.t('Failed · retry scheduled', 'विफल · दोबारा प्रयास होगा'),
      'accepted' => s.t('Accepted by webhook', 'वेबहुक ने स्वीकार किया'),
      _ => s.t('No recorded delivery', 'कोई जानकारी नहीं'),
    };
  }

  String _machineLabel(String id) {
    final machine = _job.equipment.where((m) => m.id == id).firstOrNull;
    return machine == null ? id : '${machine.machineCode} · ${machine.name}';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final timeFmt = DateFormat('d MMM, h:mm a');
    final isActive = _job.status == 'in_progress';
    final isAssigned = _job.status == 'assigned';
    final isAwaiting = _job.status == 'awaiting_farmer_confirmation';
    final isPaused = _job.status == 'paused';

    return Scaffold(
      appBar: AppBar(
        title: Text('Job Details • #${_job.jobCode}'),
        actions: [
          IconButton(
            tooltip: s.retry,
            onPressed: _refreshing ? null : _refresh,
            icon: _refreshing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(LucideIcons.refreshCw, size: 20),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppTheme.gutter,
            AppTheme.space16,
            AppTheme.gutter,
            AppTheme.space32,
          ),
          children: [
            // Header card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            _job.serviceDisplay(s.isHindi),
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Flexible(child: StatusBadge(status: _job.status)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${s.scheduledSlot}: ${timeFmt.format(_job.scheduledStart)} - ${DateFormat('h:mm a').format(_job.scheduledEnd)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${s.billingUnit}: ${s.billingUnitLabel(_job.billingUnit)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryGreen,
                      ),
                    ),
                    if (_job.staffNote != null &&
                        _job.staffNote!.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF6FF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _job.staffNote!,
                          style: const TextStyle(
                            color: AppTheme.infoBlue,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(
                  color: AppTheme.dangerRed,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if (isPaused) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.dangerRed),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.breakdownReportedBanner,
                      style: const TextStyle(
                        color: AppTheme.dangerRed,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (_job.pausedReason != null &&
                        _job.pausedReason!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(_job.pausedReason!),
                    ],
                    if (!widget.repository.isLiveBackend) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await widget.repository.simulateStaffClearance(
                            _job.id,
                          );
                          await _refresh();
                        },
                        icon: const Icon(Icons.build_circle_outlined),
                        label: const Text('Demo: Simulate Staff Clearance'),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            // Route Map + Pre-trip Checklist matching reference UI
            InfoCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  Container(
                    height: 112,
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: Color(0xFFE7EDE0),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(11),
                      ),
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          left: 28,
                          bottom: 24,
                          child: Row(
                            children: const [
                              Icon(
                                Icons.circle,
                                size: 12,
                                color: AppTheme.infoBlue,
                              ),
                              SizedBox(width: 4),
                              Text(
                                'Current location',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Positioned(
                          right: 32,
                          top: 22,
                          child: Column(
                            children: [
                              const Icon(
                                LucideIcons.mapPin,
                                size: 22,
                                color: AppTheme.primaryGreen,
                              ),
                              Text(
                                _job.village,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.navigation,
                          size: 14,
                          color: AppTheme.primaryGreen,
                        ),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            '22 mins • 3.2 km',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          'Navigate with GPS',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primaryGreen,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            InfoCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Row(
                    children: [
                      Icon(
                        LucideIcons.check,
                        size: 15,
                        color: AppTheme.primaryGreen,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Machine inspected',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(
                        LucideIcons.check,
                        size: 15,
                        color: AppTheme.primaryGreen,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Equipment attached',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(
                        LucideIcons.check,
                        size: 15,
                        color: AppTheme.primaryGreen,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Fuel tank full',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Primary Actions
            if (_job.workLog != null)
              Text(
                '${s.startMeter}: ${_job.workLog!.startMeterReading.toStringAsFixed(2)} hrs • ${timeFmt.format(_job.workLog!.startedAt.toLocal())}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            if (isActive) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ActiveJobScreen(
                        job: _job,
                        repository: widget.repository,
                        draftStore: widget.draftStore,
                      ),
                    ),
                  );
                  await _refresh();
                },
                icon: const Icon(LucideIcons.timer),
                label: const Text('Open Active Job View'),
              ),
              const SizedBox(height: 8),
            ],
            if (_error != null)
              OutlinedButton(onPressed: _refresh, child: Text(s.retry))
            else if (isAssigned &&
                _job.equipment.any(
                  (m) => m.status == 'unavailable' || m.status == 'maintenance',
                ))
              Text(
                s.t(
                  'Machine unavailable. Contact dispatch.',
                  'मशीन अनुपलब्ध है। डिस्पैच से संपर्क करें।',
                ),
              )
            else if (isAssigned && _job.hourMeter == null)
              Text(
                s.t(
                  'No hour meter assigned. Contact dispatch.',
                  'घंटा मीटर उपलब्ध नहीं है। डिस्पैच से संपर्क करें।',
                ),
              )
            else if (isAssigned)
              ElevatedButton.icon(
                onPressed: _refreshing ? null : _openStartJobSheet,
                icon: const Icon(Icons.play_arrow),
                label: Text(s.startJob),
              ),
            if (isActive) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _refreshing || _error != null
                          ? null
                          : () => _log(diesel: false),
                      icon: const Icon(Icons.timer_off_outlined),
                      label: Text(s.logDowntime),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _refreshing || _error != null
                          ? null
                          : () => _log(diesel: true),
                      icon: const Icon(Icons.local_gas_station_outlined),
                      label: Text(s.logFuel),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: () async {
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
                },
                icon: const Icon(Icons.check_circle_outline),
                label: Text(s.finishJob),
              ),
            ],
            if (isAwaiting && _job.latestRevision != null) ...[
              ElevatedButton.icon(
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => FarmerReviewScreen(
                        job: _job,
                        revision: _job.latestRevision!,
                        repository: widget.repository,
                      ),
                    ),
                  );
                  await _refresh();
                },
                icon: const Icon(Icons.how_to_reg_outlined),
                label: Text(s.reviewWithFarmer),
              ),
            ],
            if (isActive && _job.equipment.isNotEmpty) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.dangerRed,
                  side: const BorderSide(color: AppTheme.dangerRed, width: 1.5),
                ),
                onPressed: _refreshing || _error != null
                    ? null
                    : () async {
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
                icon: const Icon(Icons.report_problem_outlined),
                label: Text(s.reportBreakdown),
              ),
            ],
            const SizedBox(height: 14),
            // Farmer Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 22,
                      backgroundColor: AppTheme.primaryGreenSoft,
                      child: Icon(Icons.person, color: AppTheme.primaryGreen),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _job.farmerName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _job.farmerPhone,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: _callFarmer,
                      icon: const Icon(Icons.call, size: 17),
                      label: Text(
                        s.callFarmer,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Field Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.fieldDetails,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _InfoLine(label: 'Field', value: _job.fieldName),
                    _InfoLine(label: 'Village', value: _job.village),
                    _InfoLine(
                      label: s.area,
                      value:
                          '${_job.savedAreaAcres.toStringAsFixed(2)} ${s.acres}',
                    ),
                    _InfoLine(label: s.crop, value: _job.crop),
                    if (_job.landmark != null && _job.landmark!.isNotEmpty)
                      _InfoLine(label: 'Landmark', value: _job.landmark!),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            // Equipment Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.equipment,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ..._job.equipment.map(
                      (m) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.agriculture,
                              color: AppTheme.primaryGreen,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${m.name} (${m.roleLabel})',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    m.meterUnit == 'hours'
                                        ? '${m.machineCode} • ${s.latestMeter}: ${m.lastMeterReading.toStringAsFixed(2)} hrs'
                                        : '${m.machineCode} • ${m.makeModel}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Chip(
                              label: Text(m.status),
                              backgroundColor: m.status == 'unavailable'
                                  ? const Color(0xFFFEF2F2)
                                  : const Color(0xFFF3F4F6),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_job.workLog != null ||
                _job.downtimeLogs.isNotEmpty ||
                _job.fuelLogs.isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.workSummary,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (_job.workLog != null) ...[
                        _InfoLine(
                          label: s.startMeter,
                          value:
                              '${_job.workLog!.startMeterReading.toStringAsFixed(2)} hrs',
                        ),
                        if (_job.workLog!.actualAcres != null)
                          _InfoLine(
                            label: s.t('Area covered', 'पूरा क्षेत्रफल'),
                            value:
                                '${_job.workLog!.actualAcres!.toStringAsFixed(2)} ${s.acres}',
                          ),
                        if (_job.workLog!.endMeterReading != null)
                          _InfoLine(
                            label: s.endMeter,
                            value:
                                '${_job.workLog!.endMeterReading!.toStringAsFixed(2)} hrs',
                          ),
                        if (_job.workLog!.endedAt != null)
                          _InfoLine(
                            label: s.t(
                              'Operator elapsed time',
                              'ऑपरेटर का कुल समय',
                            ),
                            value:
                                '${_job.workLog!.endedAt!.difference(_job.workLog!.startedAt).inMinutes} min',
                          ),
                        if (_job.workLog!.meterHours != null)
                          _InfoLine(
                            label: s.meterHours,
                            value:
                                '${_job.workLog!.meterHours!.toStringAsFixed(2)} hrs',
                          ),
                      ],
                      _InfoLine(
                        label: s.loggedDowntime,
                        value: '${_job.totalDowntimeMinutes} min',
                      ),
                      _InfoLine(
                        label: s.t('Diesel logged', 'दर्ज डीज़ल'),
                        value: '${_job.totalFuelLitres.toStringAsFixed(2)} L',
                      ),
                      if (_job.downtimeLogs.isNotEmpty) ...[
                        const Divider(height: 18),
                        ..._job.downtimeLogs.map(
                          (d) => Text(
                            '• ${s.loggedDowntime}: ${d.reason} (${d.durationMinutes} min)',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                      if (_job.fuelLogs.isNotEmpty) ...[
                        const Divider(height: 18),
                        ..._job.fuelLogs.map(
                          (f) => Text(
                            '• ${_machineLabel(f.machineId)} · ${timeFmt.format(f.filledAt)} · ${f.litres.toStringAsFixed(2)} L${f.costInr != null ? ' (₹${f.costInr!.toStringAsFixed(0)})' : ''}${f.note != null ? ' — ${f.note}' : ''}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            for (final rev in _job.revisions)
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => FarmerReviewScreen(
                      job: _job,
                      revision: rev,
                      repository: widget.repository,
                      readOnly: true,
                    ),
                  ),
                ),
                icon: const Icon(Icons.history),
                label: Text(
                  '${s.t("View work", "काम देखें")} v${rev.revisionVersion} · ${rev.actualAcres.toStringAsFixed(2)} ${s.acres}',
                ),
              ),
            if (_job.confirmations.isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.t('Confirmation History', 'पुष्टि का इतिहास'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._job.confirmations.map(
                        (c) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text(
                            '• v${c.revisionVersion}: ${c.decision == "confirmed" ? s.t("Confirmed on device", "फ़ोन पर पुष्टि हुई") : s.t("Correction requested", "सुधार माँगा गया")} (${timeFmt.format(c.confirmedAt)})${c.correctionNote != null ? ' — ${c.correctionNote}' : ''}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_job.breakdowns.isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.t('Breakdown Reports', 'खराबी की रिपोर्ट'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final b in _job.breakdowns) ...[
                        const Divider(),
                        Text(
                          '${b.machineLabel ?? _machineLabel(b.machineId)} · ${b.status.replaceAll("_", " ")}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        Text(
                          '${timeFmt.format(b.reportedAt)} · ${b.jobPaused ? s.t("Work stopped", "काम रुका") : s.t("Work continued", "काम जारी रहा")}',
                        ),
                        Text(b.description),
                        if (b.meterReading != null)
                          Text(
                            '${s.t("Meter at report", "रिपोर्ट पर मीटर")}: ${b.meterReading!.toStringAsFixed(2)} hrs',
                          ),
                        if (b.acresCompleted != null)
                          Text(
                            '${s.t("Progress", "प्रगति")}: ${b.acresCompleted!.toStringAsFixed(2)} ${s.acres}',
                          ),
                        if (b.progressNotes?.isNotEmpty == true)
                          Text(b.progressNotes!),
                        Text(
                          '${s.t("Mechanic alert", "मैकेनिक सूचना")}: ${_alertLabel(b.alertStatus, s)}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        if (b.staffResolutionNote != null)
                          Text(b.staffResolutionNote!),
                        if (b.photoPath != null)
                          FieldPhoto(
                            key: ValueKey(b.id),
                            path: b.photoPath!,
                            repository: widget.repository,
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  final String label;
  final String value;

  const _InfoLine({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppTheme.textSecondary)),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
