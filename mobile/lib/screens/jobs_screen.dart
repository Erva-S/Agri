import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_strings.dart';
import '../models/operator_models.dart';
import '../repositories/operator_repository.dart';
import '../services/draft_store.dart';
import '../theme/app_theme.dart';
import '../widgets/status_badge.dart';
import 'job_detail_screen.dart';

class JobsScreen extends StatefulWidget {
  final OperatorRepository repository;
  final DraftStore draftStore;

  const JobsScreen({
    super.key,
    required this.repository,
    required this.draftStore,
  });

  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  int _generation = 0;
  late final TabController _tabController;
  List<OperatorJob> _jobs = const [];
  bool _loading = true;
  String? _error;
  bool _permissionDenied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController = TabController(length: 3, vsync: this);
    _loadJobs();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.repository.isLiveBackend) {
      _loadJobs();
    }
  }

  Future<void> _loadJobs() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _permissionDenied = false;
    });
    try {
      final jobs = await widget.repository.fetchJobs();
      if (mounted && generation == _generation) setState(() => _jobs = jobs);
    } on OperatorException catch (e) {
      if (mounted && generation == _generation) {
        setState(() {
          _error = e.message;
          _permissionDenied = e.isPermissionDenied;
        });
      }
    } catch (e) {
      if (mounted && generation == _generation) setState(() => _error = '$e');
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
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
    if (mounted) await _loadJobs();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final today = _jobs.where((j) => !j.isUpcoming && !j.isCompleted).toList();
    final upcoming = _jobs.where((j) => j.isUpcoming).toList();
    final completed = _jobs.where((j) => j.isCompleted).toList();

    return Column(
      children: [
        Material(
          color: AppTheme.primaryGreen,
          child: TabBar(
            controller: _tabController,
            indicatorColor: Colors.white,
            indicatorWeight: 3.5,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            labelStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
            tabs: [
              Tab(text: '${s.tabToday} (${today.length})'),
              Tab(text: '${s.tabUpcoming} (${upcoming.length})'),
              Tab(text: '${s.tabCompleted} (${completed.length})'),
            ],
          ),
        ),
        Expanded(child: _buildBody(context, today, upcoming, completed)),
      ],
    );
  }

  Widget _buildBody(
    BuildContext context,
    List<OperatorJob> today,
    List<OperatorJob> upcoming,
    List<OperatorJob> completed,
  ) {
    final s = AppStrings.of(context);
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _permissionDenied
                    ? Icons.lock_outline
                    : Icons.cloud_off_outlined,
                size: 52,
                color: AppTheme.dangerRed,
              ),
              const SizedBox(height: 12),
              Text(
                _permissionDenied ? s.permissionDenied : s.loadError,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.textSecondary),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _loadJobs,
                icon: const Icon(Icons.refresh),
                label: Text(s.retry),
              ),
            ],
          ),
        ),
      );
    }

    return TabBarView(
      controller: _tabController,
      children: [
        _JobList(jobs: today, onRefresh: _loadJobs, onTap: _openJob),
        _JobList(jobs: upcoming, onRefresh: _loadJobs, onTap: _openJob),
        _JobList(jobs: completed, onRefresh: _loadJobs, onTap: _openJob),
      ],
    );
  }
}

class _JobList extends StatelessWidget {
  final List<OperatorJob> jobs;
  final Future<void> Function() onRefresh;
  final ValueChanged<OperatorJob> onTap;

  const _JobList({
    required this.jobs,
    required this.onRefresh,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (jobs.isEmpty) {
      return RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 90),
            const Icon(
              Icons.inbox_outlined,
              size: 52,
              color: AppTheme.textSecondary,
            ),
            const SizedBox(height: 10),
            Text(
              s.noJobsFound,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          AppTheme.gutter,
          AppTheme.space16,
          AppTheme.gutter,
          AppTheme.space24,
        ),
        itemCount: jobs.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppTheme.space12),
        itemBuilder: (context, index) =>
            _JobCard(job: jobs[index], onTap: () => onTap(jobs[index])),
      ),
    );
  }
}

class _JobCard extends StatelessWidget {
  final OperatorJob job;
  final VoidCallback onTap;

  const _JobCard({required this.job, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final timeFmt = DateFormat('h:mm a');
    final dateFmt = DateFormat('d MMM');
    final equipNames = job.equipment.map((e) => e.name).join(' + ');

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      job.serviceDisplay(s.isHindi),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(child: StatusBadge(status: job.status)),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.schedule,
                    size: 16,
                    color: AppTheme.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${dateFmt.format(job.scheduledStart)} • ${timeFmt.format(job.scheduledStart)} - ${timeFmt.format(job.scheduledEnd)}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: AppTheme.primaryGreen,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${job.village} • ${job.fieldName}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(
                    Icons.agriculture_outlined,
                    size: 16,
                    color: AppTheme.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      equipNames,
                      style: const TextStyle(
                        fontSize: 13.5,
                        color: AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F6),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${job.jobCode} • ${s.billingUnitLabel(job.billingUnit)}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '${(job.latestRevision?.actualAcres ?? job.savedAreaAcres).toStringAsFixed(2)} ${s.acres}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryGreen,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_right,
                    color: AppTheme.textSecondary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
