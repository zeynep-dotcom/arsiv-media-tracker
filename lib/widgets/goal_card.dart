import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/widgets/goal_dialog.dart';

/// Keşfet'e eklenecek yıllık hedef kartı. Veriler üst ekrandan gelir.
/// [completed], GoalStore.progress tarafından hesaplanan gerçek sayıdır.
/// Hedef değişince üst ekran yeni değerlerle bu kartı yeniden oluşturur.
class GoalCard extends StatefulWidget {
  const GoalCard({
    super.key,
    required this.year,
    this.type = ContentType.book,
    this.target,
    this.completed = 0,
    required this.onSave,
  }) : assert(target == null || (target >= 1 && target <= 500)),
       assert(completed >= 0);

  final int year;
  final ContentType type;
  final int? target;
  final int completed;
  final Future<void> Function(ContentType type, int target) onSave;

  @override
  State<GoalCard> createState() => _GoalCardState();
}

class _GoalCardState extends State<GoalCard> {
  bool _dialogOpen = false;

  Future<void> _edit() async {
    if (_dialogOpen) return;
    setState(() => _dialogOpen = true);
    try {
      await showGoalDialog(
        context,
        year: widget.year,
        initialType: widget.type,
        initialTarget: widget.target,
        onSave: widget.onSave,
      );
    } finally {
      if (mounted) setState(() => _dialogOpen = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final target = widget.target;
    final color = AppColors.forType(widget.type);
    final progress = target == null
        ? 0.0
        : (widget.completed / target).clamp(0.0, 1.0).toDouble();
    final reached = target != null && widget.completed >= target;
    final summary = target == null
        ? 'Yıl boyunca tamamladıklarını takip et.'
        : '${widget.completed} / $target ${widget.type.label.toLowerCase()}';

    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Semantics(
              label: target == null
                  ? 'Henüz yıllık hedef belirlenmedi'
                  : '${widget.year} hedefi: $summary',
              child: ExcludeSemantics(
                child: SizedBox.square(
                  dimension: 72,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 6,
                          color: reached ? AppColors.green : color,
                          backgroundColor: AppColors.divider,
                          strokeCap: StrokeCap.round,
                        ),
                      ),
                      Icon(
                        reached ? Icons.check_rounded : Icons.flag_outlined,
                        color: reached ? AppColors.green : color,
                        size: 28,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${widget.year} hedefim',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    summary,
                    style: TextStyle(
                      color: target == null
                          ? AppColors.textSecondary
                          : Colors.white,
                      fontWeight: target == null
                          ? FontWeight.normal
                          : FontWeight.w600,
                    ),
                  ),
                  if (reached) ...[
                    const SizedBox(height: 4),
                    const Text(
                      'Hedefini tamamladın!',
                      style: TextStyle(color: AppColors.green),
                    ),
                  ],
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: _dialogOpen ? null : _edit,
                    style: TextButton.styleFrom(
                      foregroundColor: color,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(
                      target == null ? 'Bir hedef koy' : 'Hedefi düzenle',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
