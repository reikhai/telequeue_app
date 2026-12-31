import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/doctor_illustration.dart';
import '../../../core/widgets/telequeue_card.dart';
import 'doctor_listing_screen.dart';

/// How many are served before the patient at [position]. A patient already in
/// a call is not waiting, so does not count.
String patientsAhead(int position) => switch (position - 1) {
  <= 0 => 'No one ahead of you',
  1 => '1 patient ahead of you',
  final ahead => '$ahead patients ahead of you',
};

/// The patient's place as a row of people: the doctor, those ahead, then them.
class QueueLine extends StatelessWidget {
  const QueueLine({
    super.key,
    required this.position,
    required this.isDoctorOnline,
  });
  final int position;
  final bool isDoctorOnline;

  /// More than this many ahead end in a count, so the row always fits.
  static const _mostShown = 3;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ahead = position - 1;
    final shown = ahead > _mostShown ? _mostShown - 1 : ahead;
    return Column(
      children: [
        Text(
          'Position $position',
          semanticsLabel: 'Position $position. ${patientsAhead(position)}',
          textAlign: TextAlign.center,
          style: text.titleLarge?.copyWith(color: AppColors.primaryDark),
        ),
        // The row does not fit beside large text, so words replace it.
        if (hasLargeText(context))
          ExcludeSemantics(
            child: Text(patientsAhead(position), textAlign: TextAlign.center),
          )
        else
          ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _Person(
                    doctorName,
                    DoctorAvatar(radius: 20, isEnabled: isDoctorOnline),
                  ),
                  for (var i = 1; i <= shown; i++)
                    _Person(
                      '$i',
                      const IconBadge(
                        Icons.person,
                        size: 40,
                        color: AppColors.onNeutralSoft,
                        background: AppColors.neutralSoft,
                      ),
                    ),
                  if (ahead > shown)
                    _Person(
                      'more',
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: AppColors.neutralSoft,
                        child: Text(
                          '+${ahead - shown}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.onNeutralSoft,
                          ),
                        ),
                      ),
                    ),
                  const _Person(
                    'You',
                    IconBadge(
                      Icons.person,
                      size: 40,
                      color: Colors.white,
                      background: AppColors.primary,
                    ),
                    isYou: true,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Person extends StatelessWidget {
  const _Person(this.label, this.picture, {this.isYou = false});
  final String label;
  final Widget picture;
  final bool isYou;

  @override
  Widget build(BuildContext context) => Flexible(
    child: SizedBox(
      width: 50, // narrower when the screen is
      child: Column(
        children: [
          picture,
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isYou ? FontWeight.w600 : FontWeight.w400,
              color: isYou ? AppColors.primaryDark : AppColors.textSecondary,
            ),
          ),
        ],
      ),
    ),
  );
}
