import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:study_pdf/core/pdf/selection_highlight.dart';

void main() {
  test('selection joins words and mixed-height fragments on the same line', () {
    expect(
      mergeSelectionRects(const [
        Rect.fromLTRB(0, 0, 30, 10),
        Rect.fromLTRB(35, 1, 60, 9),
        Rect.fromLTRB(65, 0, 90, 10),
      ]),
      const [Rect.fromLTRB(0, 0, 90, 10)],
    );
  });

  test('selection keeps lines and distant columns separate', () {
    expect(
      mergeSelectionRects(const [
        Rect.fromLTRB(0, 0, 30, 10),
        Rect.fromLTRB(0, 15, 40, 25),
        Rect.fromLTRB(100, 0, 130, 10),
      ]),
      hasLength(3),
    );
  });

  test('selection joins fragments after a quarter-turn rotation', () {
    expect(
      mergeSelectionRects(const [
        Rect.fromLTRB(0, 0, 10, 30),
        Rect.fromLTRB(1, 35, 9, 60),
      ], vertical: true),
      const [Rect.fromLTRB(0, 0, 10, 60)],
    );
  });
}
