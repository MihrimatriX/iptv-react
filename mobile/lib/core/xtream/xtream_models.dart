/// Normalised shapes the screens work with. Mirrors packages/core/src/types.ts.
library;

class ChannelStream {
  const ChannelStream({
    required this.id,
    required this.name,
    this.icon,
    this.number,
    this.categoryId,
    this.demoUrl,
  });

  final int id;
  final String name;
  final String? icon;

  /// Channel number from the panel, when it sends one.
  final int? number;
  final String? categoryId;

  /// Only demo channels carry a URL. Panel URLs contain the password, so they
  /// are built when playing and never reach the on-disk catalog cache.
  final String? demoUrl;

  factory ChannelStream.fromJson(Map<String, dynamic> json) => ChannelStream(
    id: json['id'] as int,
    name: json['name'] as String,
    icon: json['icon'] as String?,
    number: json['number'] as int?,
    categoryId: json['categoryId'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'number': number,
    'categoryId': categoryId,
  };

  @override
  bool operator ==(Object other) => other is ChannelStream && other.id == id;

  @override
  int get hashCode => id;
}

class ChannelCategory {
  const ChannelCategory({
    required this.id,
    required this.name,
    required this.streams,
  });

  final String id;
  final String name;
  final List<ChannelStream> streams;

  factory ChannelCategory.fromJson(Map<String, dynamic> json) =>
      ChannelCategory(
        id: json['id'] as String,
        name: json['name'] as String,
        streams: (json['streams'] as List<dynamic>? ?? [])
            .map((e) => ChannelStream.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'streams': streams.map((s) => s.toJson()).toList(),
  };
}

enum MediaKind { movie, series }

/// A film or a series as it appears in a list.
sealed class MediaItem {
  const MediaItem({
    required this.id,
    required this.name,
    required this.categoryId,
    this.poster,
    this.rating,
  });

  final int id;
  final String name;
  final String categoryId;
  final String? poster;

  /// 0–10.
  final double? rating;

  MediaKind get kind;

  @override
  bool operator ==(Object other) =>
      other is MediaItem && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);
}

final class VodItem extends MediaItem {
  const VodItem({
    required super.id,
    required super.name,
    required super.categoryId,
    super.poster,
    super.rating,
    this.extension = 'mp4',
  });

  final String extension;

  @override
  MediaKind get kind => MediaKind.movie;
}

final class SeriesItem extends MediaItem {
  const SeriesItem({
    required super.id,
    required super.name,
    required super.categoryId,
    super.poster,
    super.rating,
    this.plot,
    this.genre,
    this.releaseDate,
  });

  final String? plot;
  final String? genre;
  final String? releaseDate;

  @override
  MediaKind get kind => MediaKind.series;
}

class MediaCategory<T extends MediaItem> {
  const MediaCategory({
    required this.id,
    required this.name,
    required this.items,
  });

  final String id;
  final String name;
  final List<T> items;
}

class MediaDetails {
  const MediaDetails({
    this.title,
    this.plot,
    this.cast,
    this.director,
    this.genre,
    this.releaseDate,
    this.duration,
    this.rating,
    this.poster,
    this.backdrop,
    this.extension,
    this.seasons = const [],
  });

  final String? title;
  final String? plot;
  final String? cast;
  final String? director;
  final String? genre;
  final String? releaseDate;
  final Duration? duration;
  final double? rating;
  final String? poster;
  final String? backdrop;

  /// Films only: container of the file, when the panel corrects the list's one.
  final String? extension;

  /// Series only.
  final List<Season> seasons;
}

class Season {
  const Season({
    required this.number,
    required this.name,
    required this.episodes,
  });

  final int number;
  final String name;
  final List<Episode> episodes;
}

class Episode {
  const Episode({
    required this.id,
    required this.title,
    required this.season,
    required this.number,
    this.extension = 'mp4',
    this.plot,
    this.duration,
    this.still,
  });

  final int id;
  final String title;
  final int season;
  final int number;
  final String extension;
  final String? plot;
  final Duration? duration;
  final String? still;
}

class EpgEntry {
  const EpgEntry({
    required this.title,
    required this.description,
    required this.start,
    required this.end,
  });

  final String title;
  final String description;
  final DateTime start;
  final DateTime end;

  bool isOnAir(DateTime now) => !start.isAfter(now) && now.isBefore(end);

  /// 0–1 through the programme.
  double progress(DateTime now) =>
      (now.difference(start).inSeconds / end.difference(start).inSeconds).clamp(
        0.0,
        1.0,
      );
}

class AccountInfo {
  const AccountInfo({
    required this.username,
    required this.status,
    this.expiresAt,
    this.isTrial = false,
    this.activeConnections,
    this.maxConnections,
  });

  final String username;
  final String status;

  /// Null when the subscription doesn't expire.
  final DateTime? expiresAt;
  final bool isTrial;
  final int? activeConnections;
  final int? maxConnections;
}
