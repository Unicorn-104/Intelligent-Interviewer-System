import 'package:flutter/material.dart';
import '../domain/exam_invitation.dart';
import 'interview_invitation_card.dart';

class ExamInvitationCard extends StatelessWidget {
  const ExamInvitationCard({
    super.key,
    required this.invitation,
    required this.onTap,
  });

  final ExamInvitation invitation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InvitationMessageCard(
    heading: '笔试邀请',
    icon: Icons.assignment_outlined,
    title: invitation.title,
    description: invitation.description,
    descriptionMaxLines: null,
    actionLabel: '进入笔试',
    onTap: onTap,
  );
}
