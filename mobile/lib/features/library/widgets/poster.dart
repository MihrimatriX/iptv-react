import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/monogram.dart';
import '../../../core/xtream/xtream_models.dart';

/// Network artwork cropped to its parent, or the monogram without one.
class Artwork extends StatelessWidget {
  const Artwork({
    super.key,
    required this.name,
    required this.url,
    required this.cacheWidth,
    this.fontSize = 32,
  });

  final String name;
  final String? url;

  /// Logical width it is shown at; bounds the decoded image in memory.
  final double cacheWidth;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final monogram = Monogram(name: name, fontSize: fontSize);
    if (url == null) return monogram;
    return CachedNetworkImage(
      imageUrl: url!,
      fit: BoxFit.cover,
      memCacheWidth: (cacheWidth * MediaQuery.devicePixelRatioOf(context))
          .round(),
      placeholder: (context, _) =>
          ColoredBox(color: AppColors.of(context).surface),
      errorWidget: (_, _, _) => monogram,
    );
  }
}

/// Film or series card: poster, rating, title and, when started, how far.
class PosterCard extends StatelessWidget {
  const PosterCard({
    super.key,
    required this.item,
    required this.onTap,
    this.progress,
  });

  static const double width = 116;

  /// Poster (2:3), gap and two title lines.
  static double heightFor(BuildContext context, [double width = width]) =>
      width * 1.5 + 8 + MediaQuery.textScalerOf(context).scale(13) * 1.25 * 2;

  final MediaItem item;
  final VoidCallback onTap;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Artwork(
                      name: item.name,
                      url: item.poster,
                      cacheWidth: width,
                    ),
                    if (item.rating case final rating?)
                      Positioned(
                        top: 6,
                        left: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '★ ${rating.toStringAsFixed(1)}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    if (progress case final progress?)
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 4,
                          backgroundColor: Colors.black54,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: MediaQuery.textScalerOf(context).scale(13) * 1.25 * 2,
              child: Text(
                item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                  height: 1.25,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Posters in as many columns as fit.
class PosterGrid extends StatelessWidget {
  const PosterGrid({super.key, required this.items, required this.onOpen});

  final List<MediaItem> items;
  final ValueChanged<MediaItem> onOpen;

  @override
  Widget build(BuildContext context) {
    const padding = 16.0;
    const gap = 12.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth - padding * 2;
        final columns = ((available + gap) / (PosterCard.width + gap))
            .floor()
            .clamp(2, 12);
        final cell = (available - gap * (columns - 1)) / columns;
        return GridView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(padding, 12, padding, 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: gap,
            mainAxisSpacing: 16,
            mainAxisExtent: PosterCard.heightFor(context, cell),
          ),
          itemCount: items.length,
          itemBuilder: (context, i) =>
              PosterCard(item: items[i], onTap: () => onOpen(items[i])),
        );
      },
    );
  }
}
