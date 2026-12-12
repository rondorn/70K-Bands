import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promoter_admin/src/widgets/layout_breakpoints.dart';

void main() {
  group('isPhoneLayoutForShortestSide', () {
    test('desktop never uses phone chrome', () {
      expect(
        isPhoneLayoutForShortestSide(
          400,
          isDesktopPlatform: true,
          isIos: false,
        ),
        isFalse,
      );
    });

    test('classic iPhone uses phone chrome', () {
      expect(
        isPhoneLayoutForShortestSide(
          390,
          isDesktopPlatform: false,
          isIos: true,
        ),
        isTrue,
      );
    });

    test('open Duo uses phone chrome on iOS', () {
      expect(
        isPhoneLayoutForShortestSide(
          650,
          isDesktopPlatform: false,
          isIos: true,
        ),
        isTrue,
        reason: 'Open Duo exceeds classic phone width but is still a phone',
      );
    });

    test('iPad mini and larger keep desktop/iPad chrome', () {
      expect(
        isPhoneLayoutForShortestSide(
          744,
          isDesktopPlatform: false,
          isIos: true,
        ),
        isFalse,
      );
      expect(
        isPhoneLayoutForShortestSide(
          1024,
          isDesktopPlatform: false,
          isIos: true,
        ),
        isFalse,
      );
    });

    test('Android keeps the classic phone threshold', () {
      expect(
        isPhoneLayoutForShortestSide(
          650,
          isDesktopPlatform: false,
          isIos: false,
        ),
        isFalse,
      );
      expect(
        isPhoneLayoutForShortestSide(
          400,
          isDesktopPlatform: false,
          isIos: false,
        ),
        isTrue,
      );
    });
  });

  group('displayHasOpenHinge', () {
    test('flat or half-open hinge and fold count as unfolded', () {
      expect(
        displayHasOpenHinge(const [
          DisplayFeature(
            bounds: Rect.fromLTWH(400, 0, 20, 800),
            type: DisplayFeatureType.hinge,
            state: DisplayFeatureState.postureFlat,
          ),
        ]),
        isTrue,
      );
      expect(
        displayHasOpenHinge(const [
          DisplayFeature(
            bounds: Rect.fromLTWH(0, 400, 800, 20),
            type: DisplayFeatureType.fold,
            state: DisplayFeatureState.postureHalfOpened,
          ),
        ]),
        isTrue,
      );
    });

    test('cutouts and unknown posture are not an open hinge', () {
      expect(
        displayHasOpenHinge(const [
          DisplayFeature(
            bounds: Rect.fromLTWH(0, 0, 200, 40),
            type: DisplayFeatureType.cutout,
            state: DisplayFeatureState.unknown,
          ),
          DisplayFeature(
            bounds: Rect.fromLTWH(400, 0, 20, 800),
            type: DisplayFeatureType.hinge,
            state: DisplayFeatureState.unknown,
          ),
        ]),
        isFalse,
      );
      expect(displayHasOpenHinge(const []), isFalse);
    });
  });

  group('isTruncatedListLayoutFor', () {
    test('classic iPhone and folded Duo stay truncated', () {
      expect(
        isTruncatedListLayoutFor(
          shortestSide: 390,
          isDesktopPlatform: false,
          isIos: true,
          hingeOpen: false,
        ),
        isTrue,
      );
      expect(
        isTruncatedListLayoutFor(
          shortestSide: 599,
          isDesktopPlatform: false,
          isIos: true,
          hingeOpen: false,
        ),
        isTrue,
      );
    });

    test('open Duo uses full field lists without a hinge report', () {
      expect(
        isTruncatedListLayoutFor(
          shortestSide: 600,
          isDesktopPlatform: false,
          isIos: true,
          hingeOpen: false,
        ),
        isFalse,
      );
      expect(
        isTruncatedListLayoutFor(
          shortestSide: 650,
          isDesktopPlatform: false,
          isIos: true,
          hingeOpen: false,
        ),
        isFalse,
        reason: 'Open Duo inner display is still under the iPad threshold',
      );
    });

    test('open hinge uses full field lists even if the window looks like a phone', () {
      expect(
        isTruncatedListLayoutFor(
          shortestSide: 390,
          isDesktopPlatform: false,
          isIos: true,
          hingeOpen: true,
        ),
        isFalse,
      );
      expect(
        isTruncatedListLayoutFor(
          shortestSide: 536,
          isDesktopPlatform: false,
          isIos: false,
          hingeOpen: true,
        ),
        isFalse,
      );
    });

    test('iPad, desktop, and non-Duo Android keep the existing list choice', () {
      expect(
        isTruncatedListLayoutFor(
          shortestSide: 744,
          isDesktopPlatform: false,
          isIos: true,
          hingeOpen: false,
        ),
        isFalse,
      );
      expect(
        isTruncatedListLayoutFor(
          shortestSide: 650,
          isDesktopPlatform: true,
          isIos: false,
          hingeOpen: false,
        ),
        isTrue,
        reason: 'A desktop window in the Duo size band stays compact',
      );
      expect(
        isTruncatedListLayoutFor(
          shortestSide: 400,
          isDesktopPlatform: true,
          isIos: false,
          hingeOpen: false,
        ),
        isTrue,
      );
      expect(
        isTruncatedListLayoutFor(
          shortestSide: 650,
          isDesktopPlatform: false,
          isIos: false,
          hingeOpen: false,
        ),
        isTrue,
        reason: 'Android without a hinge is not treated as a Duo',
      );
      expect(
        isTruncatedListLayoutFor(
          shortestSide: 400,
          isDesktopPlatform: false,
          isIos: false,
          hingeOpen: false,
        ),
        isTrue,
      );
    });
  });

  group('status icon safe inset', () {
    test('unfolded Duo portrait locks the table to the viewport', () {
      final portrait = dataTableLayoutConstraints(
        viewportWidth: 640,
        duoPortrait: true,
      );
      expect(portrait.minWidth, 640);
      expect(portrait.maxWidth, 640);
      final landscape = dataTableLayoutConstraints(
        viewportWidth: 1100,
        duoPortrait: false,
      );
      expect(landscape.minWidth, 1100);
      expect(landscape.maxWidth, double.infinity);
      expect(
        dataTableLayoutConstraints(viewportWidth: 0, duoPortrait: true),
        const BoxConstraints(),
      );
    });

    test('only unfolded Duo portrait ignores the Wi-Fi gutter', () {
      expect(
        ignoreStatusIconSafeInset(unfoldedDuo: true, isLandscape: false),
        isTrue,
      );
      expect(
        ignoreStatusIconSafeInset(unfoldedDuo: true, isLandscape: true),
        isFalse,
      );
      expect(
        ignoreStatusIconSafeInset(unfoldedDuo: false, isLandscape: false),
        isFalse,
      );
      expect(
        ignoreStatusIconSafeInset(unfoldedDuo: false, isLandscape: true),
        isFalse,
      );
    });

    test('ignoring the gutter clears horizontal insets and keeps vertical ones', () {
      const insets = EdgeInsets.fromLTRB(12, 47, 54, 21);
      expect(
        edgeInsetsIgnoringStatusIcon(insets, ignore: true),
        const EdgeInsets.fromLTRB(0, 47, 0, 21),
      );
      expect(
        edgeInsetsIgnoringStatusIcon(insets, ignore: false),
        insets,
      );
    });
  });
}
