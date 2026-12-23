import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/pill.dart';
import '../../auth/providers/auth_provider.dart';

/// Title, search field and category chips shared by the live, film and series
/// tabs.
class BrowseHeader extends ConsumerStatefulWidget {
  const BrowseHeader({
    super.key,
    required this.title,
    required this.summary,
    required this.searchHint,
    required this.query,
    required this.onQuery,
    required this.categories,
    required this.selectedCategoryId,
    required this.onSelectCategory,
    this.isRefreshing = false,
  });

  final String title;
  final String? summary;
  final String searchHint;
  final String query;
  final ValueChanged<String> onQuery;
  final List<({String id, String name})> categories;

  /// Null shows every category.
  final String? selectedCategoryId;
  final ValueChanged<String?> onSelectCategory;
  final bool isRefreshing;

  @override
  ConsumerState<BrowseHeader> createState() => _BrowseHeaderState();
}

class _BrowseHeaderState extends ConsumerState<BrowseHeader> {
  late final _controller = TextEditingController(text: widget.query);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDemo = ref.watch(authProvider.select((s) => s.isDemo));
    final colors = AppColors.of(context);
    final textTheme = Theme.of(context).textTheme;
    final categories = widget.categories;

    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.title, style: textTheme.displayMedium),
        if (widget.summary != null)
          Text(widget.summary!, style: textTheme.bodySmall),
      ],
    );
    final search = SearchBar(
      controller: _controller,
      hintText: widget.searchHint,
      onChanged: widget.onQuery,
      leading: const Icon(Icons.search_rounded),
      trailing: [
        if (widget.query.isNotEmpty)
          IconButton(
            tooltip: 'Temizle',
            onPressed: () {
              _controller.clear();
              widget.onQuery('');
            },
            icon: const Icon(Icons.close_rounded),
          ),
      ],
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(colors.surface),
      side: WidgetStatePropertyAll(BorderSide(color: colors.border)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 14),
      ),
    );

    // A phone on its side: one row instead of two.
    final isShort = MediaQuery.sizeOf(context).height < 500;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(20, isShort ? 8 : 16, 16, 10),
          child: Row(
            spacing: 16,
            children: [
              Expanded(child: title),
              if (isShort) Expanded(flex: 2, child: search),
              if (isDemo) const Pill(label: 'DEMO'),
            ],
          ),
        ),
        if (!isShort)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: search,
          ),
        if (widget.query.trim().isEmpty && categories.isNotEmpty)
          SizedBox(
            height: 40,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: categories.length + 1,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final category = index == 0 ? null : categories[index - 1];
                return ChoiceChip(
                  label: Text(category?.name ?? 'Tümü'),
                  selected: widget.selectedCategoryId == category?.id,
                  onSelected: (_) => widget.onSelectCategory(category?.id),
                );
              },
            ),
          ),
        SizedBox(
          height: 2,
          child: widget.isRefreshing
              ? const LinearProgressIndicator(minHeight: 2)
              : null,
        ),
      ],
    );
  }
}

/// A titled horizontal strip of cards.
class Rail extends StatelessWidget {
  const Rail({
    super.key,
    required this.title,
    required this.height,
    required this.itemCount,
    required this.itemBuilder,
    this.onSeeAll,
  });

  final String title;
  final double height;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (onSeeAll == null)
                  const SizedBox(height: 48)
                else
                  TextButton(
                    onPressed: onSeeAll,
                    child: Text(
                      'Tümü ($itemCount)',
                      style: TextStyle(
                        color: AppColors.of(context).accent,
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: height,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: itemCount,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: itemBuilder,
            ),
          ),
        ],
      ),
    );
  }
}
