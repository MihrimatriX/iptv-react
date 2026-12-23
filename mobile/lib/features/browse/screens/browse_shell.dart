import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/media_source.dart';
import '../../../core/search.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/xtream/xtream_models.dart';
import '../../library/providers/library_provider.dart';
import '../../library/screens/library_tab.dart';
import '../../library/widgets/poster.dart';
import '../../player/play_queue.dart';
import '../../settings/screens/settings_screen.dart';
import '../providers/catalog_provider.dart';
import '../widgets/browse_header.dart';
import '../widgets/channel_tile.dart';

typedef OpenChannel = void Function(ChannelStream, List<ChannelStream>);

const _destinations = [
  (Icons.live_tv_outlined, Icons.live_tv_rounded, 'Canlı TV'),
  (Icons.movie_outlined, Icons.movie_rounded, 'Filmler'),
  (Icons.video_library_outlined, Icons.video_library_rounded, 'Diziler'),
  (Icons.favorite_border_rounded, Icons.favorite_rounded, 'Favoriler'),
  (Icons.settings_outlined, Icons.settings_rounded, 'Ayarlar'),
];

class BrowseShell extends ConsumerStatefulWidget {
  const BrowseShell({super.key});

  @override
  ConsumerState<BrowseShell> createState() => _BrowseShellState();
}

class _BrowseShellState extends ConsumerState<BrowseShell> {
  int _tab = 0;

  /// Tabs are built on first visit: films and series are big downloads that
  /// someone who only watches live TV should never wait for.
  final _visited = {0};

  void _openChannel(ChannelStream channel, List<ChannelStream> playlist) {
    final source = ref.read(mediaSourceProvider);
    if (source == null) return;
    context.push('/player', extra: PlayQueue.live(source, playlist, channel));
  }

  void _select(int tab) => setState(() {
    _visited.add(tab);
    _tab = tab;
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    // A bottom bar would leave a phone on its side no room for the list.
    final size = MediaQuery.sizeOf(context);
    final useRail = size.width >= 700 || size.width > size.height;
    final tabs = [
      _LiveTab(onOpen: _openChannel),
      const LibraryTab(kind: MediaKind.movie),
      const LibraryTab(kind: MediaKind.series),
      _FavoritesTab(onOpen: _openChannel),
      const SettingsScreen(),
    ];

    return PopScope(
      // Back returns to live TV before it leaves the app.
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = 0);
      },
      child: Scaffold(
        backgroundColor: colors.background,
        body: Row(
          children: [
            if (useRail)
              DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(right: BorderSide(color: colors.border)),
                ),
                child: NavigationRail(
                  scrollable: true,
                  labelType: NavigationRailLabelType.all,
                  selectedIndex: _tab,
                  onDestinationSelected: _select,
                  destinations: [
                    for (final (icon, selectedIcon, label) in _destinations)
                      NavigationRailDestination(
                        icon: Icon(icon),
                        selectedIcon: Icon(selectedIcon),
                        label: Text(label),
                      ),
                  ],
                ),
              ),
            // Keyed so that rotating the phone keeps the tabs' state.
            Expanded(
              key: const ValueKey('tabs'),
              child: MediaQuery.removePadding(
                context: context,
                removeLeft: useRail,
                child: IndexedStack(
                  index: _tab,
                  children: [
                    for (final (i, tab) in tabs.indexed)
                      _visited.contains(i) ? tab : const SizedBox.shrink(),
                  ],
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: useRail
            ? null
            : DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: colors.border)),
                ),
                child: NavigationBar(
                  selectedIndex: _tab,
                  onDestinationSelected: _select,
                  destinations: [
                    for (final (icon, selectedIcon, label) in _destinations)
                      NavigationDestination(
                        icon: Icon(icon),
                        selectedIcon: Icon(selectedIcon),
                        label: label,
                      ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _LiveTab extends ConsumerStatefulWidget {
  const _LiveTab({required this.onOpen});

  final OpenChannel onOpen;

  @override
  ConsumerState<_LiveTab> createState() => _LiveTabState();
}

class _LiveTabState extends ConsumerState<_LiveTab> {
  String _query = '';

  Future<void> _refresh() => ref.read(catalogProvider.notifier).refresh();

  void _select(String? id) =>
      ref.read(lastCategoryIdProvider.notifier).setCategoryId(id);

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider);
    final categories = catalog.categories;
    final savedId = ref.watch(lastCategoryIdProvider);

    // A saved category that no longer exists falls back to "Tümü".
    ChannelCategory? selected;
    for (final category in categories) {
      if (category.id == savedId) selected = category;
    }
    final total = categories.fold<int>(0, (sum, c) => sum + c.streams.length);

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BrowseHeader(
            title: 'Canlı TV',
            summary: categories.isEmpty
                ? null
                : '${categories.length} kategori · $total kanal',
            searchHint: 'Kanal ara',
            query: _query,
            onQuery: (value) => setState(() => _query = value),
            categories: [for (final c in categories) (id: c.id, name: c.name)],
            selectedCategoryId: selected?.id,
            onSelectCategory: _select,
            isRefreshing: catalog.isRefreshing,
          ),
          Expanded(child: _buildBody(catalog, selected)),
        ],
      ),
    );
  }

  Widget _buildBody(CatalogState catalog, ChannelCategory? selected) {
    final categories = catalog.categories;
    if (categories.isEmpty) {
      if (catalog.isLoading) return const CatalogSkeleton();
      if (catalog.error != null) {
        return ErrorState(message: catalog.error!, onRetry: _refresh);
      }
      return EmptyState(
        icon: Icons.tv_off_rounded,
        title: 'Kanal bulunamadı',
        message: 'Sunucudan canlı kategori veya kanal gelmedi.',
        actionLabel: 'Yenile',
        onAction: _refresh,
      );
    }

    if (_query.trim().isNotEmpty) {
      final results = searchByName(
        ref.watch(allChannelsProvider),
        _query,
        (channel) => channel.name,
      );
      return results.isEmpty
          ? const EmptyState(
              icon: Icons.search_off_rounded,
              title: 'Sonuç yok',
              message: 'Aramanla eşleşen kanal bulunamadı.',
            )
          : _ChannelList(channels: results, onOpen: widget.onOpen);
    }

    final recents = ref.watch(recentStreamsProvider);
    final list = selected == null
        ? ListView.builder(
            key: const ValueKey('rails'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 8, bottom: 24),
            itemCount: categories.length + (recents.isEmpty ? 0 : 1),
            itemBuilder: (context, i) {
              if (recents.isNotEmpty) {
                if (i == 0) return _channelRail('Son izlenenler', recents);
                i--;
              }
              final category = categories[i];
              return _channelRail(
                category.name,
                category.streams,
                onSeeAll: () => _select(category.id),
              );
            },
          )
        : _ChannelList(
            key: ValueKey(selected.id),
            channels: selected.streams,
            onOpen: widget.onOpen,
          );

    return RefreshIndicator(
      onRefresh: _refresh,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOut,
        child: list,
      ),
    );
  }

  Widget _channelRail(
    String title,
    List<ChannelStream> channels, {
    VoidCallback? onSeeAll,
  }) => Rail(
    title: title,
    height:
        ChannelCard.width +
        8 +
        MediaQuery.textScalerOf(context).scale(13) * 1.25 * 2 +
        4,
    itemCount: channels.length,
    onSeeAll: onSeeAll,
    itemBuilder: (context, i) => ChannelCard(
      stream: channels[i],
      onTap: () => widget.onOpen(channels[i], channels),
    ),
  );
}

class _ChannelList extends StatelessWidget {
  const _ChannelList({super.key, required this.channels, required this.onOpen});

  final List<ChannelStream> channels;
  final OpenChannel onOpen;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: channels.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, i) => ChannelTile(
        stream: channels[i],
        onTap: () => onOpen(channels[i], channels),
      ),
    );
  }
}

class _FavoritesTab extends ConsumerWidget {
  const _FavoritesTab({required this.onOpen});

  final OpenChannel onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final channels = ref.watch(favoriteStreamsProvider);
    final movies = ref.watch(favoriteItemsProvider(MediaKind.movie));
    final series = ref.watch(favoriteItemsProvider(MediaKind.series));
    final posterHeight = PosterCard.heightFor(context);

    Widget posters(String title, List<MediaItem> items) => Rail(
      title: title,
      height: posterHeight,
      itemCount: items.length,
      itemBuilder: (context, i) => PosterCard(
        item: items[i],
        onTap: () => context.push('/details', extra: items[i]),
      ),
    );

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
            child: Text(
              'Favoriler',
              style: Theme.of(context).textTheme.displayMedium,
            ),
          ),
          Expanded(
            child: channels.isEmpty && movies.isEmpty && series.isEmpty
                ? const EmptyState(
                    icon: Icons.favorite_border_rounded,
                    title: 'Henüz favori yok',
                    message: 'Kanal satırındaki, film ya da dizi sayfasındaki kalbe dokun.',
                  )
                : CustomScrollView(
                    slivers: [
                      if (movies.isNotEmpty)
                        SliverToBoxAdapter(child: posters('Filmler', movies)),
                      if (series.isNotEmpty)
                        SliverToBoxAdapter(child: posters('Diziler', series)),
                      if (channels.isNotEmpty) ...[
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                          sliver: SliverToBoxAdapter(
                            child: Text(
                              'Kanallar',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                          sliver: SliverList.separated(
                            itemCount: channels.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, i) => ChannelTile(
                              stream: channels[i],
                              onTap: () => onOpen(channels[i], channels),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
