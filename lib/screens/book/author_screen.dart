import 'package:flutter/material.dart';

import 'package:arsiv_app/core/theme/app_theme.dart';
import 'package:arsiv_app/models/content_item.dart';
import 'package:arsiv_app/services/app_services.dart';
import 'package:arsiv_app/services/google_books_service.dart';
import 'package:arsiv_app/widgets/content_card.dart';

/// Yazarın kitaplarını sayfa sayfa getiren fonksiyon. Testlerde sahtesi
/// verilebilir.
typedef AuthorBooksLoader = Future<List<ContentItem>> Function(
  String author,
  int page,
);

Future<List<ContentItem>> _defaultLoader(String author, int page) {
  final books = AppServices.books;
  final service = books is GoogleBooksService ? books : GoogleBooksService();
  return service.getByAuthor(author, page: page);
}

/// Yazar sayfası (Abdulkadir): kitap Detayında yazar adına dokununca açılır,
/// "Yazarın diğer kitapları"nı listeler. Sona kaydırınca sonraki sayfa gelir.
class AuthorScreen extends StatefulWidget {
  const AuthorScreen({
    super.key,
    required this.author,
    this.currentBook,
    this.loader = _defaultLoader,
  });

  final String author;

  /// Detayından gelinen kitap; listede (ve farklı baskıları) tekrar görünmez.
  final ContentItem? currentBook;
  final AuthorBooksLoader loader;

  @override
  State<AuthorScreen> createState() => _AuthorScreenState();
}

class _AuthorScreenState extends State<AuthorScreen> {
  final _scroll = ScrollController();
  final _books = <ContentItem>[];
  final _seenTitles = <String>{};
  int _page = 0;
  bool _loading = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    final current = widget.currentBook;
    if (current != null) _seenTitles.add(current.title.toLowerCase());
    _scroll.addListener(_onScroll);
    _loadMore();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 400) _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || !_hasMore) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await widget.loader(widget.author, _page + 1);
      if (!mounted) return;
      setState(() {
        _page++;
        _hasMore = items.isNotEmpty;
        for (final book in items) {
          if (book.id == widget.currentBook?.id) continue;
          if (_seenTitles.add(book.title.toLowerCase())) _books.add(book);
        }
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.author)),
      body: _body(),
    );
  }

  Widget _body() {
    if (_books.isEmpty) {
      if (_loading) {
        return const Center(
          child: CircularProgressIndicator(color: AppColors.red),
        );
      }
      return _Message(
        text: _error != null
            ? 'Kitaplar yüklenemedi: $_error'
            : 'Bu yazarın başka kitabı bulunamadı.',
        onRetry: _error != null ? _loadMore : null,
      );
    }

    return CustomScrollView(
      controller: _scroll,
      slivers: [
        const SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
          sliver: SliverToBoxAdapter(
            child: Text(
              'Yazarın diğer kitapları',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverGrid.builder(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 10,
              mainAxisSpacing: 14,
              childAspectRatio: 0.52,
            ),
            itemCount: _books.length,
            itemBuilder: (_, i) =>
                ContentCard(item: _books[i], width: double.infinity),
          ),
        ),
        SliverToBoxAdapter(child: _footer()),
      ],
    );
  }

  /// Liste altı: sonraki sayfa yükleniyor ya da yüklenemedi.
  Widget _footer() {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.red,
            ),
          ),
        ),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text(
              'Daha fazla kitap yüklenemedi.',
              style: TextStyle(color: AppColors.textSecondary),
            ),
            TextButton(onPressed: _loadMore, child: const Text('Tekrar dene')),
          ],
        ),
      );
    }
    return const SizedBox(height: 24);
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.menu_book_outlined,
              size: 48,
              color: AppColors.textSecondary,
            ),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 12),
              FilledButton(
                onPressed: onRetry,
                child: const Text('Tekrar dene'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
