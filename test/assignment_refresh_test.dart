import 'package:dharti_operator/models/operator_models.dart';
import 'package:dharti_operator/repositories/seeded_operator_repository.dart';
import 'package:dharti_operator/screens/jobs_screen.dart';
import 'package:dharti_operator/services/draft_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Assignments extends SeededOperatorRepository {
  List<OperatorJob> rows = [];
  @override
  Future<List<OperatorJob>> fetchJobs() async => rows;
}

void main() {
  testWidgets('My Jobs refresh moves a new slot and drops a reassigned row', (
    tester,
  ) async {
    final repo = _Assignments();
    OperatorJob row(DateTime start) => OperatorJob.fromSupabaseMap({
      'id': 'id',
      'job_code': 'TEST-106',
      'operator_id': 'op',
      'scheduled_start': start.toIso8601String(),
      'scheduled_end': start.add(const Duration(hours: 2)).toIso8601String(),
      'services': {'name': 'Harvest'},
    });
    Future<void> refresh() async {
      await tester.drag(find.byType(ListView).first, const Offset(0, 400));
      await tester.pumpAndSettle();
    }

    repo.rows = [row(DateTime.now())];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: JobsScreen(repository: repo, draftStore: DraftStore()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Due (1)'), findsOneWidget);
    repo.rows = [row(DateTime.now().add(const Duration(days: 2)))];
    await refresh();
    expect(find.text('Due (0)'), findsOneWidget);
    await tester.tap(find.text('Upcoming (1)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('TEST-106'), findsOneWidget);
    repo.rows = [];
    await refresh();
    expect(find.text('Upcoming (0)'), findsOneWidget);
    expect(find.textContaining('TEST-106'), findsNothing);
  });
}
