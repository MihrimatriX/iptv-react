import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/search.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/xtream/xtream_models.dart';
import '../../browse/widgets/browse_header.dart';
import '../providers/library_provider.dart';
import '../widgets/poster.dart';

/// Films or series: rails per category, a grid for one category, and search.
class LibraryTab extends ConsumerStatefulWidget {
  const LibraryTab({super.key, required this.kind});

  final MediaKind kind;

  @override
  ConsumerState<LibraryTab> createState() => _LibraryTabState();
}

class _LibraryTabState extends ConsumerState<LibraryTab> {
  String _query = '';
  String? _categoryId;

  bool get _isMovies => widget.kind == MediaKind.movie;
  String get _noun => _isMovies ? 'film' : 'dizi';

  void _open(MediaItem item) => context.push('/details', extra: item);

  Future<void> _refresh() => ref.refresh(libraryProvider(widget.kind).future);

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider(widget.kind));
    final categories = library.value ?? const [];
    final total = categories.fold<int>(0, (sum, c) => sum + c.items.length);

    MediaCategory<MediaItem>? selected;
    for (final category in categories) {
      if (category.id == _categoryId) selected = category;
    }

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BrowseHeader(
            title: _isMovies ? 'Filmler' : 'Diziler',
            summary: categories.isEmpty
                ? null
                : '${categories.length} kategori · $total $_noun',
            searchHint: _isMovies ? 'Film ara' : 'Dizi ara',
            query: _query,
            onQuery: (value) => setState(() => _query = value),
            categories: [for (final c in categories) (id: c.id, name: c.name)],
            selectedCategoryId: selected?.id,
            onSelectCategory: (id) => setState(() => _categoryId = id),
            isRefreshing: library.isLoading && library.hasValue,
          ),
          Expanded(child: _buildBody(library, categories, selected)),
        ],
      ),
    );
  }

  Widget _buildBody(
    AsyncValue<List<MediaCategory<MediaItem>>> library,
    List<MediaCategory<MediaItem>> categories,
    MediaCategory<MediaItem>? selected,
  ) {
    if (categories.isEmpty) {
      if (library.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }
      if (library.hasError) {
        return ErrorState(message: '${library.error}', onRetry: _refresh);
      }
      return EmptyState(
        icon: _isMovies ? Icons.movie_outlined : Icons.video_library_outlined,
        title: _isMovies ? 'Film yok' : 'Dizi yok',
        message: 'Aboneliğinde $_noun arşivi bulunmuyor olabilir.',
        actionLabel: 'Yenile',
        onAction: _refresh,
      );
    }

    if (_query.trim().isNotEmpty) {
      final results = searchByName(
        // A set: panels list new titles under several categories.
        {for (final category in categories) ...category.items},
        _query,
        (item) => item.name,
      );
      return results.isEmpty
          ? EmptyState(
              icon: Icons.search_off_rounded,
              title: 'Sonuç yok',
              message: 'Aramanla eşleşen $_noun bulunamadı.',
            )
          : PosterGrid(items: results, onOpen: _open);
    }

    if (selected != null) {
      return RefreshIndicator(
        onRefresh: _refresh,
        child: PosterGrid(
          key: ValueKey(selected.id),
          items: selected.items,
          onOpen: _open,
        ),
      );
    }

    final started = ref.watch(continueWatchingProvider(widget.kind));
    final height = PosterCard.heightFor(context);
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 8, bottom: 24),
        itemCount: categories.length + (started.isEmpty ? 0 : 1),
        itemBuilder: (context, i) {
          if (started.isNotEmpty) {
            if (i == 0) {
              return Rail(
                title: 'İzlemeye devam et',
                height: height,
                itemCount: started.length,
                itemBuilder: (context, i) => PosterCard(
                  item: started[i].$1,
                  progress: started[i].$2,
                  onTap: () => _open(started[i].$1),
                ),
              );
            }
            i--;
          }
          final category = categories[i];
          return Rail(
            title: category.name,
            height: height,
            itemCount: category.items.length,
            onSeeAll: () => setState(() => _categoryId = category.id),
            itemBuilder: (context, i) => PosterCard(
              item: category.items[i],
              onTap: () => _open(category.items[i]),
            ),
          );
        },
      ),
    );
  }
}
