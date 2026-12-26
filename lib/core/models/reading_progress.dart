class ReadingProgress {
  const ReadingProgress({
    required this.page,
    required this.zoom,
    this.zoomRatio = 1,
    this.offsetX = 0,
    this.offsetY = 0,
  });

  final int page;
  final double zoom;
  final double zoomRatio;
  final double offsetX;
  final double offsetY;

  Map<String, Object?> toJson() => {
    'page': page,
    'zoom': zoom,
    'zoomRatio': zoomRatio,
    'offsetX': offsetX,
    'offsetY': offsetY,
  };

  factory ReadingProgress.fromJson(Map<String, dynamic> json) {
    return ReadingProgress(
      page: json['page'] as int? ?? 1,
      zoom: (json['zoom'] as num?)?.toDouble() ?? 1,
      zoomRatio: (json['zoomRatio'] as num?)?.toDouble() ?? 0,
      offsetX: (json['offsetX'] as num?)?.toDouble() ?? 0,
      offsetY: (json['offsetY'] as num?)?.toDouble() ?? 0,
    );
  }
}
