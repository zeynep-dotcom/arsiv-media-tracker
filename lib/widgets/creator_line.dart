import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/models/content_type.dart';
import 'package:arsiv_app/screens/book/author_screen.dart';

/// Detaydaki "Yazar: ... · 412 sayfa" satırı. Kitaplarda her yazar adı
/// dokunulabilir ve yazar sayfasını açar (Abdulkadir); film ve oyunda
/// satır eskisi gibi düz yazıdır.
class CreatorLine extends StatelessWidget {
  const CreatorLine({super.key, required this.item});

  final ContentItem item;

  static const _style = TextStyle(color: AppColors.textSecondary);

  @override
  Widget build(BuildContext context) {
    final creator = item.creator;
    final length = item.lengthLabel;
    if (creator == null && length == null) return const SizedBox.shrink();

    if (item.type != ContentType.book || creator == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          [
            if (creator != null) '${item.creatorLabel}: $creator',
            ?length,
          ].join(' · '),
          style: _style,
        ),
      );
    }

    final authors = creator
        .split(',')
        .map((a) => a.trim())
        .where((a) => a.isNotEmpty)
        .toList();

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('${item.creatorLabel}: ', style: _style),
          for (var i = 0; i < authors.length; i++) ...[
            if (i > 0) const Text(', ', style: _style),
            InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      AuthorScreen(author: authors[i], currentBook: item),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  authors[i],
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    decoration: TextDecoration.underline,
                    decorationColor: Colors.white54,
                  ),
                ),
              ),
            ),
          ],
          if (length != null) Text(' · $length', style: _style),
        ],
      ),
    );
  }
}
