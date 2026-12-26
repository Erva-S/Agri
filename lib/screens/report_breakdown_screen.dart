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

class ReportBreakdownScreen extends StatefulWidget {
  final OperatorJob job;
  final OperatorRepository repository;
  final DraftStore draftStore;

  const ReportBreakdownScreen({
    super.key,
    required this.job,
    required this.repository,
    required this.draftStore,
  });

  @override
  State<ReportBreakdownScreen> createState() => _ReportBreakdownScreenState();
}

class _ReportBreakdownScreenState extends State<ReportBreakdownScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();
  final _uuid = const Uuid();

  late String _selectedMachineId;
  late final TextEditingController _meterCtrl;
  late final TextEditingController _descCtrl;
  bool _canContinue = false;

  Uint8List? _photoBytes;
  String? _photoFileName;
  String? _uploadedPhotoPath;
  String _uploadState = 'idle';
  String? _uploadError;
  bool _submitting = false;
  String? _submitError;
  late String _requestId;

  String get _draftKey => 'breakdown_${widget.job.id}';

  @override
  void initState() {
    super.initState();
    _requestId = _uuid.v4();
    final primary = widget.job.primaryMachine;
    _selectedMachineId = primary.id;
    _meterCtrl = TextEditingController(
      text: (widget.job.workLog?.startMeterReading ?? primary.lastMeterReading)
          .toString(),
    );
    _descCtrl = TextEditingController();
    _restoreDraft();
    _meterCtrl.addListener(_persistDraft);
    _descCtrl.addListener(_persistDraft);
  }

  @override
  void dispose() {
    _meterCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _restoreDraft() async {
    final draft = await widget.draftStore.loadDraft(_draftKey);
    if (draft == null || !mounted) return;
    setState(() {
      if ((draft['meter'] as String?)?.isNotEmpty == true) {
        _meterCtrl.text = draft['meter'] as String;
      }
      if ((draft['desc'] as String?)?.isNotEmpty == true) {
        _descCtrl.text = draft['desc'] as String;
      }
      if (draft['can_continue'] is bool) {
        _canContinue = draft['can_continue'] as bool;
      }
      if ((draft['request_id'] as String?)?.isNotEmpty == true) {
        _requestId = draft['request_id'] as String;
      }
    });
  }

  void _persistDraft() {
    widget.draftStore.saveDraft(_draftKey, {
      'meter': _meterCtrl.text,
      'desc': _descCtrl.text,
      'can_continue': _canContinue,
      'request_id': _requestId,
    });
  }

  Future<void> _pickPhoto(ImageSource source) async {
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
      _photoFileName = file.name.isEmpty ? 'breakdown.jpg' : file.name;
      _uploadedPhotoPath = null;
      _uploadState = 'pending';
      _uploadError = null;
    });
    await _uploadPhoto();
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
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      await widget.repository.reportBreakdown(
        jobId: widget.job.id,
        machineId: _selectedMachineId,
        meterReading: double.parse(_meterCtrl.text.trim()),
        description: _descCtrl.text.trim(),
        photoPath: _uploadedPhotoPath,
        canContinue: _canContinue,
        clientRequestId: _requestId,
      );
      await widget.draftStore.clearDraft(_draftKey);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AppTheme.dangerRed,
          content: Text('Breakdown reported'),
        ),
      );
      Navigator.of(context).pop(true);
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
    return Scaffold(
      appBar: AppBar(
        title: Text(s.reportBreakdown),
        backgroundColor: AppTheme.dangerRed,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DropdownButtonFormField<String>(
              initialValue: _selectedMachineId,
              decoration: InputDecoration(
                labelText: s.t('Affected Machine', 'खराब मशीन चुनें'),
              ),
              items: widget.job.equipment
                  .map(
                    (m) => DropdownMenuItem(
                      value: m.id,
                      child: Text('${m.name} (${m.roleLabel})'),
                    ),
                  )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedMachineId = v);
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _meterCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: s.t('Current Meter Reading', 'वर्तमान मीटर रीडिंग'),
                suffixText: 'hrs',
              ),
              validator: (v) {
                final num = double.tryParse(v?.trim() ?? '');
                if (num == null || num < 0) {
                  return 'Enter a valid meter reading';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _descCtrl,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: s.t('Issue Description', 'खराबी का विवरण'),
                hintText: 'e.g. Cutter bar belt snapped during harvesting',
                alignLabelWithHint: true,
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Describe the issue' : null,
            ),
            const SizedBox(height: 14),
            Card(
              child: SwitchListTile(
                title: Text(
                  s.t('Can the job continue?', 'क्या काम जारी रह सकता है?'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  _canContinue
                      ? s.t('Job stays active.', 'काम चालू रहेगा।')
                      : s.t(
                          'Machine will be marked unavailable and this job will be paused.',
                          'मशीन अनुपलब्ध होगी और यह काम रुक जाएगा।',
                        ),
                ),
                value: _canContinue,
                onChanged: (v) {
                  setState(() => _canContinue = v);
                  _persistDraft();
                },
              ),
            ),
            const SizedBox(height: 14),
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
                          s.t('Photo (Optional)', 'फोटो (वैकल्पिक)'),
                          style: const TextStyle(fontWeight: FontWeight.w700),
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
                          height: 150,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (_uploadError != null) ...[
                      Text(
                        _uploadError!,
                        style: const TextStyle(color: AppTheme.dangerRed),
                      ),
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
                            onPressed: () => _pickPhoto(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt_outlined),
                            label: Text(s.takePhoto),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _pickPhoto(ImageSource.gallery),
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
              Text(
                _submitError!,
                style: const TextStyle(
                  color: AppTheme.dangerRed,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            const SizedBox(height: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.dangerRed,
              ),
              onPressed: (_submitting || _uploadState == 'pending')
                  ? null
                  : _submit,
              icon: const Icon(Icons.report_problem_outlined),
              label: Text(s.submit),
            ),
          ],
        ),
      ),
    );
  }
}
