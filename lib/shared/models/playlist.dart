class MediaPlaylist {
  const MediaPlaylist({
    required this.id,
    required this.name,
    this.description,
    this.itemIds = const [],
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String? description;
  final List<String> itemIds;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  MediaPlaylist copyWith({
    String? name,
    String? description,
    List<String>? itemIds,
    DateTime? updatedAt,
  }) => MediaPlaylist(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        itemIds: itemIds ?? this.itemIds,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}
