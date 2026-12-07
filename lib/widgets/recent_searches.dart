import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';

/// Ara ekranı boşken görünen "Son aramalar" listesi (Abdulkadir).
/// Yalnızca gösterir; kaydetme ve silme işini RecentSearchStore yapar.
class RecentSearches extends StatelessWidget {
  const RecentSearches({
    super.key,
    required this.searches,
    required this.onTap,
    required this.onRemove,
    required this.onClear,
  });

  final List<String> searches;
  final ValueChanged<String> onTap;
  final ValueChanged<String> onRemove;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    if (searches.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Son aramalar',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              TextButton(
                onPressed: onClear,
                child: const Text('Tümünü temizle'),
              ),
            ],
          ),
          for (final query in searches)
            InkWell(
              onTap: () => onTap(query),
              borderRadius: BorderRadius.circular(8),
              child: Row(
                children: [
                  const Icon(Icons.history,
                      size: 20, color: AppColors.textSecondary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      query,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    tooltip: 'Sil',
                    color: AppColors.textSecondary,
                    onPressed: () => onRemove(query),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}