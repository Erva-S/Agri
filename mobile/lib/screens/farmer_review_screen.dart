import '../widgets/field_photo.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/operator_models.dart';
import '../repositories/operator_repository.dart';
import '../theme/app_theme.dart';

class FarmerReviewScreen extends StatefulWidget {
  final OperatorJob job;
  final WorkRevision revision;
  final OperatorRepository repository;
  final bool readOnly;

  const FarmerReviewScreen({
    super.key,
    required this.job,
    required this.revision,
    required this.repository,
    this.readOnly = false,
  });

  @override
  State<FarmerReviewScreen> createState() => _FarmerReviewScreenState();
}

class _FarmerReviewScreenState extends State<FarmerReviewScreen> {
  final _uuid = const Uuid();
  bool _submitting = false;
  bool _localHindi = false;
  String? _error;
  bool _photoReady = false;
  String _reason = '';
  String? _retryDecision;
  late final String _confirmRequestId;

  @override
  void initState() {
    super.initState();
    _confirmRequestId = _uuid.v4();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _localHindi = Localizations.localeOf(context).languageCode == 'hi';
  }

  Future<void> _record(String decision, {String? note}) async {
    if (_submitting || widget.readOnly || !_photoReady) return;
    _retryDecision = decision;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.repository.recordFarmerConfirmation(
        jobId: widget.job.id,
        revisionId: widget.revision.id,
        decision: decision,
        correctionNote: note,
        clientRequestId: _confirmRequestId,
      );
      if (!mounted) return;
      final s = AppStrings(
        _localHindi ? const Locale('hi') : const Locale('en'),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: decision == 'confirmed'
              ? AppTheme.primaryGreen
              : AppTheme.accentAmber,
          content: Text(
            decision == 'confirmed'
                ? s.t(
                    'Farmer confirmation saved. Job completed.',
                    'किसान की पुष्टि सहेजी गई। काम पूरा हुआ।',
                  )
                : s.t(
                    'Correction requested. Previous confirmation history preserved.',
                    'सुधार का अनुरोध दर्ज किया गया।',
                  ),
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } on OperatorException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _askCorrection(AppStrings s) async {
    final note = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(s.requestCorrection),
        content: TextFormField(
          initialValue: _reason,
          onChanged: (v) => _reason = v,
          maxLines: 3,
          decoration: InputDecoration(hintText: s.correctionReasonHint),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(s.cancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(110, 44),
              backgroundColor: AppTheme.accentAmber,
            ),
            onPressed: () => Navigator.of(ctx).pop(_reason.trim()),
            child: Text(s.submit),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (note != null && note.isEmpty) {
      setState(() => _error = s.correctionReasonHint);
    }
    if (note != null && note.isNotEmpty) {
      await _record('correction_requested', note: note);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings(_localHindi ? const Locale('hi') : const Locale('en'));
    final rev = widget.revision;
    final dateFmt = DateFormat('d MMM yyyy, h:mm a');
    final service =
        (s.isHindi ? rev.serviceNameHi : rev.serviceName) ??
        widget.job.serviceDisplay(s.isHindi);
    final start = rev.startedAt;
    final end = rev.endedAt;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.farmerReviewTitle),
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: () => setState(() => _localHindi = !_localHindi),
            icon: const Icon(Icons.translate, size: 18),
            label: Text(_localHindi ? 'EN' : 'हिन्दी'),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFECFDF5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppTheme.primaryGreen.withValues(alpha: 0.4),
              ),
            ),
            child: Text(
              widget.readOnly
                  ? s.t('Saved work details', 'सहेजे गए काम का विवरण')
                  : s.farmerReviewHint,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppTheme.primaryGreen,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Text(
                        widget.job.farmerName,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Chip(
                        label: Text(
                          '${s.confirmedVersionLabel} v${rev.revisionVersion}',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$service • ${s.billingUnitLabel(rev.billingUnitSnapshot)}',
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Divider(height: 24),
                  _ReviewRow(
                    label: s.t('Area Covered', 'पूरा क्षेत्रफल'),
                    value: '${rev.actualAcres.toStringAsFixed(2)} ${s.acres}',
                  ),
                  _ReviewRow(
                    label: s.startMeter,
                    value: '${rev.startMeterReading.toStringAsFixed(2)} hrs',
                  ),
                  _ReviewRow(
                    label: s.endMeter,
                    value: '${rev.endMeterReading.toStringAsFixed(2)} hrs',
                  ),
                  _ReviewRow(
                    label: s.meterHours,
                    value: '${rev.meterHours.toStringAsFixed(2)} hrs',
                  ),
                  _ReviewRow(
                    label: s.loggedDowntime,
                    value: '${rev.totalDowntimeMinutes} min',
                  ),
                  if (end != null && start != null) ...[
                    _ReviewRow(
                      label: s.t('Work ended', 'काम समाप्त'),
                      value: dateFmt.format(end),
                    ),
                    _ReviewRow(
                      label: s.t('Elapsed time', 'कुल समय'),
                      value: '${end.difference(start).inMinutes} min',
                    ),
                  ],
                  _ReviewRow(
                    label: s.t('Submitted At', 'जमा समय'),
                    value: dateFmt.format(rev.submittedAt),
                  ),
                  if (rev.workNotes != null && rev.workNotes!.isNotEmpty) ...[
                    const Divider(height: 20),
                    Text(rev.workNotes!, style: const TextStyle(fontSize: 14)),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.t('Completed Field Photo', 'पूरे खेत की फोटो'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  FieldPhoto(
                    path: rev.completionPhotoPath,
                    repository: widget.repository,
                    onLoaded: () {
                      if (mounted) setState(() => _photoReady = true);
                    },
                  ),
                ],
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(
              _error!,
              style: const TextStyle(
                color: AppTheme.dangerRed,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
          const SizedBox(height: 20),
          if (widget.readOnly) ...[
            for (final c in widget.job.confirmations.where(
              (c) => c.revisionId == rev.id,
            ))
              Text(
                '${c.decision == "confirmed" ? s.t("Confirmed", "पुष्टि हुई") : s.requestCorrection} · ${dateFmt.format(c.confirmedAt)}\n${c.correctionNote ?? ""}',
              ),
          ] else if (_retryDecision != null && _error != null)
            ElevatedButton(
              onPressed: _submitting
                  ? null
                  : () => _record(
                      _retryDecision!,
                      note: _retryDecision == 'confirmed'
                          ? null
                          : _reason.trim(),
                    ),
              child: Text(s.retry),
            )
          else ...[
            ElevatedButton.icon(
              onPressed: !_photoReady || _submitting
                  ? null
                  : () => _record('confirmed'),
              icon: const Icon(Icons.check_circle_outline),
              label: Text(s.confirm),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.accentAmber,
                side: const BorderSide(color: AppTheme.accentAmber, width: 1.5),
              ),
              onPressed: !_photoReady || _submitting
                  ? null
                  : () => _askCorrection(s),
              icon: const Icon(Icons.edit_note),
              label: Text(s.requestCorrection),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  final String label;
  final String value;

  const _ReviewRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 14.5,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: 15.5,
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
