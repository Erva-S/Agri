import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/operator_models.dart';
import '../repositories/operator_repository.dart';
import '../services/draft_store.dart';
import '../theme/app_theme.dart';
import '../widgets/status_badge.dart';
import 'farmer_review_screen.dart';
import 'finish_job_screen.dart';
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
    setState(() {
      _refreshing = true;
      _error = null;
    });
    try {
      final fresh = await widget.repository.fetchJobById(widget.jobId);
      if (mounted) setState(() => _job = fresh);
    } on OperatorException catch (e) {
      if (mounted) setState(() => _error = e.message);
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
    final primary = _job.primaryMachine;
    final draftKey = 'start_${_job.id}';
    final draft = await widget.draftStore.loadDraft(draftKey);
    final requestId = (draft?['request_id'] as String?) ?? _uuid.v4();
    final ctrl = TextEditingController(
      text:
          (draft?['start_meter'] as String?) ??
          primary.lastMeterReading.toString(),
    );
    String? sheetError;
    bool saving = false;

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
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
              TextField(
                controller: ctrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: s.startMeter,
                  suffixText: 'hrs',
                ),
                onChanged: (v) => widget.draftStore.saveDraft(draftKey, {
                  'start_meter': v,
                  'request_id': requestId,
                }),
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
                        final meter = double.tryParse(ctrl.text.trim());
                        if (meter == null || meter < 0) {
                          setSheetState(
                            () => sheetError = 'Enter a valid start reading.',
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
                          await widget.draftStore.clearDraft(draftKey);
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          await _refresh();
                        } on OperatorException catch (e) {
                          setSheetState(() {
                            saving = false;
                            sheetError = e.message;
                          });
                        }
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
    ctrl.dispose();
  }

  Future<void> _openDowntimeSheet() async {
    final s = AppStrings.of(context);
    final requestId = _uuid.v4();
    final reasonCtrl = TextEditingController();
    final minutesCtrl = TextEditingController(text: '30');
    final noteCtrl = TextEditingController();
    String? selectedMachineId = _job.primaryMachine.id;
    String? sheetError;
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.logDowntime,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                if (_job.equipment.length > 1) ...[
                  DropdownButtonFormField<String>(
                    initialValue: selectedMachineId,
                    decoration: const InputDecoration(labelText: 'Machine'),
                    items: _job.equipment
                        .map(
                          (m) => DropdownMenuItem(
                            value: m.id,
                            child: Text('${m.name} (${m.roleLabel})'),
                          ),
                        )
                        .toList(),
                    onChanged: (v) =>
                        setSheetState(() => selectedMachineId = v),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: reasonCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Reason',
                    hintText: 'e.g. Tractor stuck in wet soil',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: minutesCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Duration (minutes)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                  ),
                ),
                if (sheetError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    sheetError!,
                    style: const TextStyle(color: AppTheme.dangerRed),
                  ),
                ],
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final mins = int.tryParse(minutesCtrl.text.trim());
                          if (reasonCtrl.text.trim().isEmpty ||
                              mins == null ||
                              mins <= 0) {
                            setSheetState(
                              () => sheetError =
                                  'Enter a reason and valid minutes.',
                            );
                            return;
                          }
                          setSheetState(() => saving = true);
                          try {
                            await widget.repository.logDowntime(
                              jobId: _job.id,
                              machineId: selectedMachineId,
                              reason: reasonCtrl.text.trim(),
                              durationMinutes: mins,
                              startedAt: DateTime.now(),
                              notes: noteCtrl.text.trim(),
                              clientRequestId: requestId,
                            );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            await _refresh();
                          } on OperatorException catch (e) {
                            setSheetState(() {
                              saving = false;
                              sheetError = e.message;
                            });
                          }
                        },
                  child: Text(s.submit),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    reasonCtrl.dispose();
    minutesCtrl.dispose();
    noteCtrl.dispose();
  }

  Future<void> _openFuelSheet() async {
    final s = AppStrings.of(context);
    final requestId = _uuid.v4();
    final litresCtrl = TextEditingController();
    final costCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    String selectedMachineId = _job.primaryMachine.id;
    String? sheetError;
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  s.logFuel,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: selectedMachineId,
                  decoration: const InputDecoration(labelText: 'Machine'),
                  items: _job.equipment
                      .map(
                        (m) => DropdownMenuItem(
                          value: m.id,
                          child: Text('${m.name} (${m.roleLabel})'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setSheetState(() => selectedMachineId = v);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: litresCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Diesel (litres)',
                    suffixText: 'L',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: costCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Cost (INR, optional)',
                    prefixText: '₹ ',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                  ),
                ),
                if (sheetError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    sheetError!,
                    style: const TextStyle(color: AppTheme.dangerRed),
                  ),
                ],
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: saving
                      ? null
                      : () async {
                          final litres = double.tryParse(
                            litresCtrl.text.trim(),
                          );
                          final cost = costCtrl.text.trim().isEmpty
                              ? null
                              : double.tryParse(costCtrl.text.trim());
                          if (litres == null || litres <= 0) {
                            setSheetState(
                              () => sheetError =
                                  'Enter fuel litres greater than 0.',
                            );
                            return;
                          }
                          setSheetState(() => saving = true);
                          try {
                            await widget.repository.logFuelFill(
                              jobId: _job.id,
                              machineId: selectedMachineId,
                              litres: litres,
                              filledAt: DateTime.now(),
                              costInr: cost,
                              note: noteCtrl.text.trim(),
                              clientRequestId: requestId,
                            );
                            if (ctx.mounted) Navigator.of(ctx).pop();
                            await _refresh();
                          } on OperatorException catch (e) {
                            setSheetState(() {
                              saving = false;
                              sheetError = e.message;
                            });
                          }
                        },
                  child: Text(s.submit),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    litresCtrl.dispose();
    costCtrl.dispose();
    noteCtrl.dispose();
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
        title: Text(_job.jobCode),
        actions: [
          IconButton(
            onPressed: _refreshing ? null : _refresh,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(14),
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
                        StatusBadge(status: _job.status),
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
            // Primary Actions
            if (isAssigned)
              ElevatedButton.icon(
                onPressed: _openStartJobSheet,
                icon: const Icon(Icons.play_arrow),
                label: Text(s.startJob),
              ),
            if (isActive) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _openDowntimeSheet,
                      icon: const Icon(Icons.timer_off_outlined),
                      label: Text(s.logDowntime),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _openFuelSheet,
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
            if (isActive || isAssigned || isAwaiting) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.dangerRed,
                  side: const BorderSide(color: AppTheme.dangerRed, width: 1.5),
                ),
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
                icon: const Icon(Icons.report_problem_outlined),
                label: Text(s.reportBreakdown),
              ),
            ],
            const SizedBox(height: 14),
            // Farmer Card
            Card(
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFECFDF5),
                  child: Icon(Icons.person, color: AppTheme.primaryGreen),
                ),
                title: Text(
                  _job.farmerName,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text(_job.farmerPhone),
                trailing: FilledButton.icon(
                  onPressed: _callFarmer,
                  icon: const Icon(Icons.call, size: 18),
                  label: Text(s.callFarmer),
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
                        if (_job.workLog!.endMeterReading != null)
                          _InfoLine(
                            label: s.endMeter,
                            value:
                                '${_job.workLog!.endMeterReading!.toStringAsFixed(2)} hrs',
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
                        label: 'Diesel Logged',
                        value: '${_job.totalFuelLitres.toStringAsFixed(2)} L',
                      ),
                      if (_job.downtimeLogs.isNotEmpty) ...[
                        const Divider(height: 18),
                        ..._job.downtimeLogs.map(
                          (d) => Text(
                            '• Downtime: ${d.reason} (${d.durationMinutes} min)',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                      if (_job.fuelLogs.isNotEmpty) ...[
                        const Divider(height: 18),
                        ..._job.fuelLogs.map(
                          (f) => Text(
                            '• Fuel: ${f.litres.toStringAsFixed(2)} L${f.costInr != null ? ' (₹${f.costInr!.toStringAsFixed(0)})' : ''}${f.note != null ? ' — ${f.note}' : ''}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            if (_job.confirmations.isNotEmpty) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Confirmation History',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._job.confirmations.map(
                        (c) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text(
                            '• v${c.revisionVersion}: ${c.decision} (${timeFmt.format(c.confirmedAt)})${c.correctionNote != null ? ' — ${c.correctionNote}' : ''}',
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
                      const Text(
                        'Breakdown Reports',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._job.breakdowns.map(
                        (b) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Text(
                            '• ${b.status.toUpperCase()}: ${b.description} (meter ${b.meterReading.toStringAsFixed(2)})${b.staffResolutionNote != null ? '\n  ${b.staffResolutionNote}' : ''}',
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ),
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
