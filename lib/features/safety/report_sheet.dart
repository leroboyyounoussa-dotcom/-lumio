import 'package:flutter/material.dart';

import '../../core/errors.dart';
import '../../core/widgets.dart';
import 'safety_repository.dart';

const _reasons = [
  'Spam ou arnaque',
  'Harcèlement ou intimidation',
  'Contenu sexuel ou nudité',
  'Violence ou contenu choquant',
  'Discours haineux',
  'Autre problème',
];

/// Demande le motif puis enregistre le signalement (examiné par l'administrateur).
Future<void> showReportSheet(
  BuildContext context, {
  required String targetType,
  required String targetId,
}) async {
  final reason = await showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Pourquoi signalez-vous ceci ?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
          for (final r in _reasons)
            ListTile(
              title: Text(r),
              onTap: () => Navigator.of(ctx).pop(r),
            ),
        ],
      ),
    ),
  );
  if (reason == null || !context.mounted) return;
  try {
    await SafetyRepository()
        .report(type: targetType, targetId: targetId, reason: reason);
    if (context.mounted) {
      showInfo(context, 'Merci, votre signalement a été envoyé.');
    }
  } catch (e) {
    if (context.mounted) showError(context, friendlyError(e));
  }
}
