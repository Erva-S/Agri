import 'dart:typed_data';
import 'dart:io';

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

  final _progress = TextEditingController();
  final _acres = TextEditingController();
  bool _restoring = true;
  bool _uncertain = false;
  String? _localPath;
  MachineInfo get _machine =>
      widget.job.equipment.firstWhere((m) => m.id == _selectedMachineId);
  String get _draftKey => 'breakdown_${widget.job.operatorId}_${widget.job.id}';

  @override
  void initState() {
    super.initState();
    _requestId = _uuid.v4();
    _selectedMachineId = widget.job.primaryMachine.id;
    _meterCtrl = TextEditingController();
    _descCtrl = TextEditingController();
    _restoreDraft();
  }

  @override
  void dispose() {
    for (final c in [_meterCtrl, _descCtrl, _progress, _acres]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _restoreDraft() async {
    final d = await widget.draftStore.loadDraft(_draftKey);
    if (!mounted) return;
    if (d != null &&
        !widget.job.breakdowns.any((b) => b.requestId == d['request_id'])) {
      final assigned = widget.job.equipment.any((m) => m.id == d['machine']);
      if (assigned) {
        _selectedMachineId = d['machine'];
        _meterCtrl.text = d['meter'] ?? '';
      } else {
        _submitError =
            'Equipment changed. Check the selected machine before submitting.';
      }
      _requestId = d['request_id'] ?? _requestId;
      _descCtrl.text = d['desc'] ?? '';
      _progress.text = d['notes'] ?? '';
      _acres.text = d['acres'] ?? '';
      _canContinue = d['can_continue'] ?? false;
      _uploadedPhotoPath = d['photo'];
      _localPath = d['local'];
      _uncertain = assigned && d['sent'] == true;
      if (_uncertain) {
        _submitError = 'Save not confirmed. Retry or refresh Job Details.';
      }
      if (_uploadedPhotoPath != null) {
        _uploadState = 'saved';
      } else if (_localPath != null) {
        _uploadState = 'failed';
        try {
          _photoBytes = await File(_localPath!).readAsBytes();
          _photoFileName = _localPath!.split('/').last;
          _uploadError = 'Retry the photo upload.';
        } on FileSystemException {
          _uploadError = 'Select the photo again or remove it.';
        }
      }
    }
    if (mounted) setState(() => _restoring = false);
  }

  Future<void> _persistDraft() async {
    if (_restoring) return;
    await widget.draftStore.saveDraft(_draftKey, {
      'machine': _selectedMachineId,
      'meter': _meterCtrl.text,
      'desc': _descCtrl.text,
      'notes': _progress.text,
      'acres': _acres.text,
      'can_continue': _canContinue,
      'request_id': _requestId,
      'photo': _uploadedPhotoPath,
      'local': _localPath,
      'sent': _uncertain,
    });
  }

  void _removePhoto() {
    setState(() {
      _localPath = null;
      _photoBytes = null;
      _photoFileName = null;
      _uploadedPhotoPath = null;
      _uploadState = 'idle';
      _uploadError = null;
    });
    _persistDraft();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 80,
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photoBytes = bytes;
        _photoFileName = file.name;
        _localPath = file.path;
        _uploadedPhotoPath = null;
        _uploadState = 'pending';
        _uploadError = null;
      });
      await _persistDraft();
      if (mounted) await _uploadPhoto();
    } catch (e) {
      if (mounted) {
        setState(() {
          _uploadState = 'failed';
          _uploadError = 'Could not attach photo. Try again or remove it.';
        });
      }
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
        _localPath = null;
        _uploadState = 'saved';
      });
      await _persistDraft();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _uploadState = 'failed';
        _uploadError = '$e';
      });
    }
  }

  Future<void> _submit() async {
    if (_submitting || _uploadState == 'pending' || _uploadState == 'failed') {
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      _uncertain = true;
      await _persistDraft();
      if (!mounted) return;
      await widget.repository.reportBreakdown(
        jobId: widget.job.id,
        machineId: _selectedMachineId,
        meterReading: _machine.meterUnit == 'hours'
            ? double.parse(_meterCtrl.text.trim())
            : null,
        progressNotes: _progress.text.trim(),
        acresCompleted: double.tryParse(_acres.text.trim()),
        description: _descCtrl.text.trim(),
        photoPath: _uploadedPhotoPath,
        canContinue: _canContinue,
        clientRequestId: _requestId,
      );
      if (!mounted) return;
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
      if (mounted) {
        _uncertain = false;
        await _persistDraft();
      }
      if (mounted) setState(() => _submitError = e.message);
    } catch (e) {
      if (mounted) {
        setState(
          () => _submitError =
              'Save not confirmed. Retry or refresh Job Details.',
        );
      }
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
    final locked = _submitting || _uncertain || _uploadState == 'pending';
    String? validateDecimal(String? value) {
      if (!RegExp(r'^[0-9]{1,8}([.][0-9]{1,2})?$')
          .hasMatch(value?.trim() ?? '')) {
        return s.t('Use up to two decimals', 'दो दशमलव तक दर्ज करें');
      }
      return null;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(s.reportBreakdown),
        backgroundColor: AppTheme.dangerRed,
      ),
      body: Form(
        key: _formKey,
        onChanged: _persistDraft,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(
            AppTheme.gutter,
            AppTheme.space16,
            AppTheme.gutter,
            AppTheme.space32,
          ),
          children: [
            if (widget.job.equipment.length == 1)
              Text(
                '${_machine.machineCode} · ${_machine.name}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              )
            else
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: _selectedMachineId,
                decoration: InputDecoration(
                  labelText: s.t('Affected Machine', 'खराब मशीन चुनें'),
                ),
                items: widget.job.equipment
                    .map(
                      (m) => DropdownMenuItem(
                        value: m.id,
                        child: Text(
                          '${m.machineCode} · ${m.name}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: locked
                    ? null
                    : (v) {
                        if (v == null || v == _selectedMachineId) return;
                        setState(() {
                          _selectedMachineId = v;
                          _meterCtrl.clear();
                        });
                        _persistDraft();
                      },
              ),
            const SizedBox(height: 14),
            if (_machine.meterUnit == 'hours')
              TextFormField(
                enabled: !locked,
                controller: _meterCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: s.t(
                    'Current Meter Reading',
                    'वर्तमान मीटर रीडिंग',
                  ),
                  suffixText: 'hrs',
                  helperText:
                      '${s.latestMeter}: ${_machine.lastMeterReading.toStringAsFixed(2)}',
                ),
                validator: (v) {
                  final error = validateDecimal(v);
                  if (error != null) return error;
                  return double.parse(v!.trim()) < _machine.lastMeterReading
                      ? 'Reading below latest meter'
                      : null;
                },
              ),
            const SizedBox(height: 14),
            TextFormField(
              enabled: !locked,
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
            TextFormField(
              controller: _progress,
              enabled: !locked,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: s.t(
                  'Progress notes (optional)',
                  'अब तक का काम (वैकल्पिक)',
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _acres,
              enabled: !locked,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: s.t(
                  'Acres so far (optional)',
                  'अब तक एकड़ (वैकल्पिक)',
                ),
              ),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? null : validateDecimal(v),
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
                onChanged: locked
                    ? null
                    : (v) {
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
                        Expanded(
                          child: Text(
                            s.t('Photo (Optional)', 'फोटो (वैकल्पिक)'),
                            style: const TextStyle(fontWeight: FontWeight.w700),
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
                          height: 150,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (_photoBytes == null && _uploadedPhotoPath != null)
                      FieldPhoto(
                        key: ValueKey(_uploadedPhotoPath),
                        path: _uploadedPhotoPath!,
                        repository: widget.repository,
                      ),
                    if (_uploadState != 'idle')
                      TextButton(
                        onPressed: locked ? null : _removePhoto,
                        child: Text(s.t('Remove photo', 'फोटो हटाएँ')),
                      ),
                    if (_uploadError != null) ...[
                      Text(
                        _uploadError!,
                        style: const TextStyle(color: AppTheme.dangerRed),
                      ),
                      OutlinedButton.icon(
                        onPressed: locked || _photoBytes == null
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
                            onPressed: locked
                                ? null
                                : () => _pickPhoto(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt_outlined),
                            label: Text(s.takePhoto),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: locked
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
              onPressed:
                  (_submitting ||
                      _uploadState == 'pending' ||
                      _uploadState == 'failed')
                  ? null
                  : _submit,
              icon: const Icon(Icons.report_problem_outlined),
              label: Text(_submitError == null ? s.submit : s.retry),
            ),
          ],
        ),
      ),
    );
  }
}
