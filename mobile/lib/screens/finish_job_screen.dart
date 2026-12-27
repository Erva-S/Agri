import 'dart:typed_data';
import 'dart:io';

import 'package:intl/intl.dart';

import '../widgets/field_photo.dart';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/operator_models.dart';
import '../repositories/operator_repository.dart';
import '../services/draft_store.dart';
import '../theme/app_theme.dart';
import '../widgets/status_badge.dart';
import 'farmer_review_screen.dart';

class FinishJobScreen extends StatefulWidget {
  final OperatorJob job;
  final OperatorRepository repository;
  final DraftStore draftStore;

  const FinishJobScreen({
    super.key,
    required this.job,
    required this.repository,
    required this.draftStore,
  });

  @override
  State<FinishJobScreen> createState() => _FinishJobScreenState();
}

class _FinishJobScreenState extends State<FinishJobScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();
  final _uuid = const Uuid();

  late final TextEditingController _endMeterCtrl;
  late final TextEditingController _acresCtrl;
  late final TextEditingController _notesCtrl;

  Uint8List? _photoBytes;
  String? _photoFileName;
  String? _uploadedPhotoPath;
  String _uploadState = 'idle'; // 'idle' | 'pending' | 'saved' | 'failed'
  String? _uploadError;
  bool _submitting = false;
  String? _submitError;
  late String _submitRequestId;

  DateTime? _endedAt;
  String? _pendingFile;
  bool _restoring = true;
  String get _draftKey =>
      'finish_${widget.job.operatorId}_${widget.job.id}_${widget.job.workLog?.currentRevisionVersion}';

  @override
  void initState() {
    super.initState();
    _submitRequestId = _uuid.v4();
    final work = widget.job.workLog;
    _endedAt = work?.endedAt;
    _endMeterCtrl = TextEditingController(
      text: work?.endMeterReading?.toString() ?? '',
    );
    _acresCtrl = TextEditingController(
      text: (work?.actualAcres ?? widget.job.savedAreaAcres).toString(),
    );
    _notesCtrl = TextEditingController(text: work?.workNotes ?? '');
    _uploadedPhotoPath = work?.completionPhotoPath;
    if (_uploadedPhotoPath != null && _uploadedPhotoPath!.isNotEmpty) {
      _uploadState = 'saved';
    }
    _restoreDraft();
    _endMeterCtrl.addListener(_persistDraft);
    _acresCtrl.addListener(_persistDraft);
    _notesCtrl.addListener(_persistDraft);
  }

  @override
  void dispose() {
    _endMeterCtrl.dispose();
    _acresCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _restoreDraft() async {
    final draft = await widget.draftStore.loadDraft(_draftKey);
    if (!mounted) return;
    if (draft != null) {
      _endMeterCtrl.text = draft['end_meter'] ?? '';
      _acresCtrl.text = draft['acres'] ?? '';
      _notesCtrl.text = draft['notes'] ?? '';
      _submitRequestId = draft['request_id'] ?? _submitRequestId;
      _endedAt = DateTime.tryParse(draft['ended_at'] ?? '')?.toLocal();
      _uploadedPhotoPath = draft['uploaded_photo_path'];
      _pendingFile = draft['pending_file'];
      _uploadState = _uploadedPhotoPath == null ? 'idle' : 'saved';
      if (_pendingFile != null) {
        try {
          _photoBytes = await File(_pendingFile!).readAsBytes();
          _photoFileName = _pendingFile!.split('/').last;
          _uploadError = 'Retry the pending field photo upload.';
        } on FileSystemException {
          _uploadError = 'Select the photo again to upload it.';
        }
        _uploadState = 'failed';
      }
    }
    if (mounted) setState(() => _restoring = false);
  }

  Future<void> _pickEnd() async {
    final now = DateTime.now();
    final start = widget.job.workLog!.startedAt;
    if (start.isAfter(now)) {
      setState(
        () => _submitError =
            'The start time is later than the current device time.',
      );
      return;
    }
    final initial = (_endedAt == null || _endedAt!.isAfter(now))
        ? now
        : _endedAt!;
    final day = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: start,
      lastDate: now,
    );
    if (!mounted || day == null) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (!mounted || time == null) return;
    final end = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    setState(() {
      _endedAt = end.isBefore(start) && start.difference(end).inSeconds < 60
          ? start
          : end;
    });
    _persistDraft();
  }

  Future<void> _persistDraft() async {
    if (_restoring) return;
    await widget.draftStore.saveDraft(_draftKey, {
      'end_meter': _endMeterCtrl.text,
      'acres': _acresCtrl.text,
      'notes': _notesCtrl.text,
      'request_id': _submitRequestId,
      'uploaded_photo_path': _uploadedPhotoPath,
      'pending_file': _pendingFile,
      'ended_at': _endedAt?.toUtc().toIso8601String(),
    });
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 80,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pendingFile = file.path;
        _photoBytes = bytes;
        _photoFileName = file.name.isEmpty ? 'field_photo.jpg' : file.name;
        _uploadedPhotoPath = null;
        _uploadState = 'pending';
        _uploadError = null;
      });
      await _persistDraft();
      if (mounted) await _uploadPhoto();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploadState = 'failed';
        _uploadError = 'Could not capture photo: $e';
      });
    }
  }

  Future<void> _uploadPhoto() async {
    if (_photoBytes == null || _photoFileName == null || _submitting) return;
    setState(() {
      _uploadState = 'pending';
      _uploadError = null;
    });
    try {
      final path = await widget.repository.uploadFieldPhoto(
        jobId: widget.job.id,
        bytes: _photoBytes!,
        fileName: _photoFileName!,
      );
      if (!mounted) return;
      setState(() {
        _pendingFile = null;
        _uploadedPhotoPath = path;
        _uploadState = 'saved';
      });
      _persistDraft();
    } on OperatorException catch (e) {
      if (!mounted) return;
      setState(() {
        _uploadState = 'failed';
        _uploadError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploadState = 'failed';
        _uploadError = '$e';
      });
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_uploadState != 'saved' ||
        _uploadedPhotoPath == null ||
        _uploadedPhotoPath!.isEmpty) {
      setState(() {
        _submitError = 'Upload a completed field photo before submitting.';
      });
      return;
    }
    setState(() {
      _submitting = true;
      _submitError = null;
    });

    try {
      await _persistDraft();
      if (!mounted) return;
      final endMeter = double.parse(_endMeterCtrl.text.trim());
      final acres = double.parse(_acresCtrl.text.trim());
      final revision = await widget.repository.submitJobForConfirmation(
        jobId: widget.job.id,
        endMeterReading: endMeter,
        endedAt: _endedAt,
        expectedVersion: widget.job.workLog!.currentRevisionVersion,
        actualAcres: acres,
        workNotes: _notesCtrl.text.trim(),
        completionPhotoPath: _uploadedPhotoPath!,
        clientRequestId: _submitRequestId,
      );
      if (!mounted) return;
      final refreshed = await widget.repository.fetchJobById(widget.job.id);
      if (!mounted) return;
      if (refreshed.latestRevision?.id != revision.id ||
          refreshed.status != 'awaiting_farmer_confirmation') {
        throw const OperatorException('The job changed. Reopen it.');
      }
      await widget.draftStore.clearDraft(_draftKey);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => FarmerReviewScreen(
            job: refreshed,
            revision: revision,
            repository: widget.repository,
          ),
        ),
      );
      if (mounted) Navigator.pop(context);
    } on OperatorException catch (e) {
      if (mounted) setState(() => _submitError = e.message);
    } catch (e) {
      if (mounted) setState(() => _submitError = '$e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (_restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final job = widget.job;
    final meter =
        job.equipment
            .where((m) => m.id == job.workLog?.meterMachineId)
            .firstOrNull ??
        job.hourMeter;
    final startMeter = widget.job.workLog?.startMeterReading ?? 0;
    final parsedEnd = double.tryParse(_endMeterCtrl.text.trim());
    final derivedHours = (parsedEnd != null && parsedEnd >= startMeter)
        ? (parsedEnd - startMeter).toStringAsFixed(2)
        : '—';

    return Scaffold(
      appBar: AppBar(title: Text(s.finishJob)),
      body: Form(
        key: _formKey,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(
            AppTheme.gutter,
            AppTheme.space16,
            AppTheme.gutter,
            AppTheme.space32,
          ),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${widget.job.jobCode} • ${widget.job.serviceDisplay(s.isHindi)}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${meter?.name ?? "Machine"} · ${s.startMeter}: ${startMeter.toStringAsFixed(2)} hrs',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: _MetricTile(
                            label: s.meterHours,
                            value: '$derivedHours hrs',
                            color: AppTheme.primaryGreen,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _MetricTile(
                            label: s.loggedDowntime,
                            value: '${widget.job.totalDowntimeMinutes} min',
                            color: AppTheme.accentAmber,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      s.billableNote,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (job.confirmations.firstOrNull?.decision ==
                'correction_requested') ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.dangerRedSoft,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  border: Border.all(
                    color: AppTheme.dangerRed.withValues(alpha: 0.4),
                  ),
                ),
                child: Text(
                  '${s.requestCorrection} · ${job.confirmations.first.correctionNote}',
                  style: const TextStyle(
                    color: AppTheme.dangerRed,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              '${s.t("Saved field size", "खेत का दर्ज क्षेत्रफल")}: ${job.savedAreaAcres.toStringAsFixed(2)} ${s.acres}',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _submitting ? null : _pickEnd,
              icon: const Icon(Icons.schedule),
              label: Text(
                '${s.t("Work ended", "काम समाप्त")} · ${_endedAt == null ? s.t("At submission", "जमा करते समय") : DateFormat("d MMM, h:mm a").format(_endedAt!)}',
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              enabled: !_submitting,
              controller: _endMeterCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: s.endMeter,
                suffixText: 'hrs',
              ),
              onChanged: (_) => setState(() {}),
              validator: (v) {
                if (!RegExp(r'^[0-9]{1,8}([.][0-9]{1,2})?$')
                    .hasMatch(v?.trim() ?? '')) {
                  return 'Use up to two decimals';
                }
                final num = double.tryParse(v?.trim() ?? '');
                if (num == null) return 'Enter a valid reading';
                if (num < startMeter) {
                  return 'Must be >= start reading ($startMeter)';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              enabled: !_submitting,
              controller: _acresCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: s.t(
                  'Actual Acres Covered',
                  'वास्तविक एकड़ पूरा हुआ',
                ),
                suffixText: s.acres,
              ),
              validator: (v) {
                if (!RegExp(r'^[0-9]{1,8}([.][0-9]{1,2})?$')
                    .hasMatch(v?.trim() ?? '')) {
                  return 'Use up to two decimals';
                }
                final num = double.tryParse(v?.trim() ?? '');
                if (num == null || num <= 0) {
                  return 'Enter acres greater than 0';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              enabled: !_submitting,
              controller: _notesCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: s.t('Work Notes', 'काम का नोट'),
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 18),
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
                            s.t('Completed Field Photo', 'पूरे खेत की फोटो'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        if (_uploadState != 'idle')
                          SyncStateChip(state: _uploadState),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_photoBytes != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(
                          _photoBytes!,
                          height: 180,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ] else if (_uploadedPhotoPath != null &&
                        _uploadedPhotoPath!.isNotEmpty) ...[
                      FieldPhoto(
                        key: ValueKey(_uploadedPhotoPath),
                        path: _uploadedPhotoPath!,
                        repository: widget.repository,
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (_uploadError != null) ...[
                      Text(
                        _uploadError!,
                        style: const TextStyle(
                          color: AppTheme.dangerRed,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed:
                            _photoBytes == null || _uploadState == "pending"
                            ? null
                            : _uploadPhoto,
                        icon: const Icon(Icons.refresh),
                        label: Text(s.retry),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _submitting || _uploadState == 'pending'
                                ? null
                                : () => _pickPhoto(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt_outlined),
                            label: Text(s.takePhoto),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _submitting || _uploadState == 'pending'
                                ? null
                                : () => _pickPhoto(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library_outlined),
                            label: Text(s.t('Gallery', 'गैलरी')),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (_submitError != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.dangerRed),
                ),
                child: Text(
                  _submitError!,
                  style: const TextStyle(
                    color: AppTheme.dangerRed,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: (_submitting || _uploadState == 'pending')
                  ? null
                  : _submit,
              icon: _submitting
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.how_to_reg_outlined),
              label: Text(s.reviewWithFarmer),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _MetricTile({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11.5,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
