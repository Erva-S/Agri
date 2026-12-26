import 'dart:typed_data';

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

  String get _draftKey => 'finish_${widget.job.id}';

  @override
  void initState() {
    super.initState();
    _submitRequestId = _uuid.v4();
    final work = widget.job.workLog;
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
    if (draft == null || !mounted) return;
    setState(() {
      if ((draft['end_meter'] as String?)?.isNotEmpty == true) {
        _endMeterCtrl.text = draft['end_meter'] as String;
      }
      if ((draft['acres'] as String?)?.isNotEmpty == true) {
        _acresCtrl.text = draft['acres'] as String;
      }
      if ((draft['notes'] as String?)?.isNotEmpty == true) {
        _notesCtrl.text = draft['notes'] as String;
      }
      if ((draft['request_id'] as String?)?.isNotEmpty == true) {
        _submitRequestId = draft['request_id'] as String;
      }
      if ((draft['uploaded_photo_path'] as String?)?.isNotEmpty == true) {
        _uploadedPhotoPath = draft['uploaded_photo_path'] as String;
        _uploadState = 'saved';
      }
    });
  }

  void _persistDraft() {
    widget.draftStore.saveDraft(_draftKey, {
      'end_meter': _endMeterCtrl.text,
      'acres': _acresCtrl.text,
      'notes': _notesCtrl.text,
      'request_id': _submitRequestId,
      'uploaded_photo_path': _uploadedPhotoPath ?? '',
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
        _photoBytes = bytes;
        _photoFileName = file.name.isEmpty ? 'field_photo.jpg' : file.name;
        _uploadedPhotoPath = null;
        _uploadState = 'pending';
        _uploadError = null;
      });
      await _uploadPhoto();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploadState = 'failed';
        _uploadError = 'Could not capture photo: $e';
      });
    }
  }

  Future<void> _uploadPhoto() async {
    if (_photoBytes == null || _photoFileName == null) return;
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
    if (_uploadedPhotoPath == null || _uploadedPhotoPath!.isEmpty) {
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
      final endMeter = double.parse(_endMeterCtrl.text.trim());
      final acres = double.parse(_acresCtrl.text.trim());
      final revision = await widget.repository.submitJobForConfirmation(
        jobId: widget.job.id,
        endMeterReading: endMeter,
        actualAcres: acres,
        workNotes: _notesCtrl.text.trim(),
        completionPhotoPath: _uploadedPhotoPath!,
        clientRequestId: _submitRequestId,
      );
      await widget.draftStore.clearDraft(_draftKey);
      if (!mounted) return;
      final refreshed = await widget.repository.fetchJobById(widget.job.id);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => FarmerReviewScreen(
            job: refreshed,
            revision: revision,
            repository: widget.repository,
            localPhotoBytes: _photoBytes,
          ),
        ),
      );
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
          padding: const EdgeInsets.all(16),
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
                      '${s.startMeter}: ${startMeter.toStringAsFixed(2)} hrs',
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
            const SizedBox(height: 16),
            TextFormField(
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
                final num = double.tryParse(v?.trim() ?? '');
                if (num == null || num <= 0) {
                  return 'Enter acres greater than 0';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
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
                        Text(
                          s.t('Completed Field Photo', 'पूरे खेत की फोटो'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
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
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.check_circle,
                              color: AppTheme.primaryGreen,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Photo uploaded: ${_uploadedPhotoPath!.split('/').last}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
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
                        onPressed: _uploadPhoto,
                        icon: const Icon(Icons.refresh),
                        label: Text(s.retry),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _uploadState == 'pending'
                                ? null
                                : () => _pickPhoto(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt_outlined),
                            label: Text(s.takePhoto),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _uploadState == 'pending'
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
