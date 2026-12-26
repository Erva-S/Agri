import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

class TimelineStepData {
  final String title;
  final bool isDone;
  final bool isActive;

  const TimelineStepData({
    required this.title,
    this.isDone = false,
    this.isActive = false,
  });
}

class StatusTimeline extends StatelessWidget {
  final List<TimelineStepData> steps;

  const StatusTimeline({super.key, required this.steps});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(steps.length, (i) {
        final step = steps[i];
        final isLast = i == steps.length - 1;
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                child: Column(
                  children: [
                    _Indicator(step: step),
                    if (!isLast)
                      Expanded(
                        child: Container(
                          width: 2,
                          margin: const EdgeInsets.symmetric(vertical: 2),
                          color: step.isDone
                              ? AppTheme.primaryGreen
                              : AppTheme.border,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
                  child: Text(
                    step.title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: (step.isDone || step.isActive)
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: step.isActive
                          ? AppTheme.primaryGreen
                          : step.isDone
                          ? AppTheme.textPrimary
                          : AppTheme.textSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class _Indicator extends StatelessWidget {
  final TimelineStepData step;

  const _Indicator({required this.step});

  @override
  Widget build(BuildContext context) {
    if (step.isDone) {
      return Container(
        width: 20,
        height: 20,
        decoration: const BoxDecoration(
          color: AppTheme.primaryGreen,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.check, size: 13, color: Colors.white),
      );
    }
    if (step.isActive) {
      return Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: const Color(0xFFDCFCE7),
          shape: BoxShape.circle,
          border: Border.all(color: AppTheme.primaryGreen, width: 2),
        ),
        child: Center(
          child: Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: AppTheme.primaryGreen,
              shape: BoxShape.circle,
            ),
          ),
        ),
      );
    }
    return Container(
      width: 20,
      height: 20,
      alignment: Alignment.center,
      child: Container(
        width: 10,
        height: 10,
        decoration: const BoxDecoration(
          color: Color(0xFFD1D5DB),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
