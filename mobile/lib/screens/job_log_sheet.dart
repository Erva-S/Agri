import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../l10n/app_strings.dart';
import '../models/operator_models.dart';
import '../repositories/operator_repository.dart';
import '../services/draft_store.dart';
import '../theme/app_theme.dart';

Future<bool> showJobLogSheet(
  BuildContext context, {
  required OperatorJob job,
  required bool diesel,
  required OperatorRepository repository,
  required DraftStore drafts,
}) async {
  final s = AppStrings.of(context);
  final machines = job.equipment
      .where((m) => !diesel || m.acceptsDiesel)
      .toList();
  if (diesel && machines.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          s.t(
            'No diesel machine assigned. Contact dispatch.',
            'डीज़ल मशीन उपलब्ध नहीं है। डिस्पैच से संपर्क करें।',
          ),
        ),
      ),
    );
    return false;
  }

  final key = 'log_${job.operatorId}_${job.id}_${diesel ? "fuel" : "downtime"}';
  final pending = await drafts.loadDraft(key);
  if (!context.mounted) return false;
  final request = pending?['id'] as String? ?? const Uuid().v4();
  var machine =
      pending?['machine'] as String? ??
      machines.where((m) => m.isPrimary).firstOrNull?.id ??
      machines.firstOrNull?.id;
  var at =
      DateTime.tryParse(pending?['time'] ?? '')?.toLocal() ?? DateTime.now();
  var quantity = pending?['quantity'] as String? ?? '';
  var reason = pending?['reason'] as String? ?? '';
  var note = pending?['note'] as String? ?? '';
  var cost = pending?['cost'] as String? ?? '';
  var saving = false;
  var uncertain = pending != null && machines.any((m) => m.id == machine);
  if (!machines.any((m) => m.id == machine)) machine = machines.firstOrNull?.id;
  final unconfirmed = s.t(
    'Save not confirmed. Retry this entry to check it.',
    'पुष्टि नहीं हुई। इस प्रविष्टि के लिए फिर प्रयास करें।',
  );
  String? error = uncertain ? unconfirmed : null;

  return await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        enableDrag: false,
        isDismissible: false,
        builder: (_) => StatefulBuilder(
          builder: (ctx, update) {
            final locked = saving || uncertain;
            Future<void> save() async {
              if (saving) return;
              final litres = double.tryParse(quantity.trim());
              final minutes = int.tryParse(quantity.trim());
              final amount = cost.trim().isEmpty
                  ? null
                  : double.tryParse(cost.trim());
              final decimal = RegExp(r'^[0-9]+([.][0-9]{1,2})?$');
              if (diesel &&
                  (litres == null ||
                      !decimal.hasMatch(quantity.trim()) ||
                      litres <= 0 ||
                      litres >= 100000000)) {
                update(
                  () => error = s.t(
                    'Enter 0.01 to 99999999.99 litres.',
                    '0.01 से 99999999.99 लीटर दर्ज करें।',
                  ),
                );
                return;
              }
              if (diesel &&
                  cost.trim().isNotEmpty &&
                  (amount == null ||
                      !decimal.hasMatch(cost.trim()) ||
                      amount >= 10000000000)) {
                update(
                  () => error = s.t(
                    'Enter a valid cost or leave it blank.',
                    'सही कीमत दर्ज करें या खाली छोड़ें।',
                  ),
                );
                return;
              }
              if (!diesel &&
                  (reason.trim().isEmpty ||
                      minutes == null ||
                      minutes <= 0 ||
                      minutes > 2147483647 ||
                      !RegExp(r'^[0-9]+$').hasMatch(quantity.trim()))) {
                update(
                  () => error = s.t(
                    'Enter a reason and positive whole minutes.',
                    'कारण और पूरे मिनट दर्ज करें।',
                  ),
                );
                return;
              }

              update(() {
                saving = true;
                error = null;
              });
              try {
                // Persist the submission before sending so even a lost response can be retried.
                await drafts.saveDraft(key, {
                  'id': request,
                  'machine': machine,
                  'time': at.toUtc().toIso8601String(),
                  'quantity': quantity,
                  'reason': reason,
                  'note': note,
                  'cost': cost,
                });
                if (diesel) {
                  await repository.logFuelFill(
                    jobId: job.id,
                    machineId: machine!,
                    litres: litres!,
                    filledAt: at,
                    costInr: amount,
                    note: note.trim(),
                    clientRequestId: request,
                  );
                } else {
                  await repository.logDowntime(
                    jobId: job.id,
                    machineId: machine,
                    reason: reason.trim(),
                    durationMinutes: minutes!,
                    startedAt: at,
                    notes: note.trim(),
                    clientRequestId: request,
                  );
                }
                await drafts.clearDraft(key);
              } catch (e) {
                if (!ctx.mounted) return;
                update(() {
                  saving = false;
                  uncertain = e is! OperatorException;
                  error = e is OperatorException ? e.message : unconfirmed;
                });
                return;
              }
              if (ctx.mounted) Navigator.pop(ctx, true);
            }

            return PopScope(
              canPop: !saving,
              child: SafeArea(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    12,
                    16,
                    MediaQuery.viewInsetsOf(ctx).bottom + 16,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: AppTheme.border,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              diesel ? s.logFuel : s.logDowntime,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          CloseButton(
                            onPressed: saving
                                ? () {}
                                : () => Navigator.pop(ctx, false),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (machines.isNotEmpty) ...[
                        DropdownButtonFormField<String>(
                          initialValue: machine,
                          isExpanded: true,
                          decoration: InputDecoration(
                            labelText: s.t('Machine', 'मशीन'),
                          ),
                          items: machines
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
                              : (v) => update(() => machine = v),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (diesel)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.schedule),
                          label: Text(
                            '${s.t("Refuelled", "डीज़ल भरा")} · ${DateFormat("d MMM yyyy, h:mm a").format(at)}',
                          ),
                          onPressed: locked
                              ? null
                              : () async {
                                  final date = await showDatePicker(
                                    context: ctx,
                                    initialDate: at,
                                    firstDate: DateTime(2000),
                                    lastDate: DateTime.now(),
                                  );
                                  if (date == null || !ctx.mounted) return;
                                  final time = await showTimePicker(
                                    context: ctx,
                                    initialTime: TimeOfDay.fromDateTime(at),
                                  );
                                  if (time != null && ctx.mounted) {
                                    update(
                                      () => at = DateTime(
                                        date.year,
                                        date.month,
                                        date.day,
                                        time.hour,
                                        time.minute,
                                      ),
                                    );
                                  }
                                },
                        )
                      else
                        TextFormField(
                          initialValue: reason,
                          enabled: !locked,
                          onChanged: (v) => reason = v,
                          decoration: InputDecoration(
                            labelText: s.t('Reason', 'कारण'),
                            hintText: s.t(
                              'Tractor stuck in wet soil',
                              'ट्रैक्टर गीली मिट्टी में फँसा',
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: quantity,
                        enabled: !locked,
                        onChanged: (v) => quantity = v,
                        keyboardType: TextInputType.numberWithOptions(
                          decimal: diesel,
                        ),
                        decoration: InputDecoration(
                          labelText: diesel
                              ? s.t('Diesel (litres)', 'डीज़ल (लीटर)')
                              : s.t('Duration (minutes)', 'अवधि (मिनट)'),
                        ),
                      ),
                      if (diesel) ...[
                        const SizedBox(height: 12),
                        TextFormField(
                          initialValue: cost,
                          enabled: !locked,
                          onChanged: (v) => cost = v,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: s.t(
                              'Cost (INR, optional)',
                              'कीमत (₹, वैकल्पिक)',
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextFormField(
                        initialValue: note,
                        enabled: !locked,
                        onChanged: (v) => note = v,
                        decoration: InputDecoration(
                          labelText: s.t('Note (optional)', 'नोट (वैकल्पिक)'),
                        ),
                      ),
                      if (error != null)
                        Text(
                          error!,
                          style: const TextStyle(color: AppTheme.dangerRed),
                        ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: saving ? null : save,
                        child: Text(
                          saving
                              ? s.t('Saving…', 'सहेज रहे हैं…')
                              : error == null
                              ? s.t('Save', 'सहेजें')
                              : s.retry,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ) ??
      false;
}
