import 'dart:math' as math;
import 'dart:ui';

List<Rect> mergeSelectionRects(Iterable<Rect> rects, {bool vertical = false}) {
  final lines = <Rect>[];
  for (final rect in rects) {
    if (rect.isEmpty || !rect.isFinite) continue;
    var merged = rect;
    for (var index = 0; index < lines.length;) {
      final other = lines[index];
      final overlap = vertical
          ? math.min(merged.right, other.right) -
                math.max(merged.left, other.left)
          : math.min(merged.bottom, other.bottom) -
                math.max(merged.top, other.top);
      final thickness = vertical
          ? math.min(merged.width, other.width)
          : math.min(merged.height, other.height);
      final gap = vertical
          ? math.max(merged.top, other.top) -
                math.min(merged.bottom, other.bottom)
          : math.max(merged.left, other.left) -
                math.min(merged.right, other.right);
      if (overlap >= thickness * 0.5 && gap <= thickness * 3) {
        merged = merged.expandToInclude(other);
        lines.removeAt(index);
        index = 0;
      } else {
        index++;
      }
    }
    lines.add(merged);
  }
  return lines;
}
