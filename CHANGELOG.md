## 3.9.0
- Draw the Gaussian Blur and Drop Shadow effects on the layer as a whole, like After Effects and lottie-web, instead of on each of its shapes. They now also apply to texts, images, solids and pre-compositions, follow the masks and the opacity of the layer, spread inside its track matte, and are drawn in the order of the effects. A horizontal or vertical blur is supported
- **Breaking:** `ValueDelegate.blurRadius` and `ValueDelegate.dropShadow` apply to the whole layer, even when the key path targets one of its fills or strokes. A key path can now also target the layer itself, e.g. `['Layer']`, but not a pre-composition
- Fix a blur staying on a fill after its `ValueDelegate.blurRadius` is removed
- Support the Fill effect: it recolors the whole layer and applies its opacity, like in lottie-web. An animation that uses it was drawn in its original colors, so its colors change. The effect covers the colors of `ValueDelegate.color`, `ValueDelegate.colorFilter`... on the content of such a layer: they no longer show
- Add `LottieDelegates.textDirection` and `LottieDelegates.textStyleForRange`: when either is set, text is laid out as whole paragraphs with the app's fonts, so right-to-left and connected scripts such as Arabic and Persian render correctly, and ranges of the text can be styled
- Fix time-remapped pre-compositions playing a hair early, which could leave a dot for a frame where a trimmed stroke with round caps closes. Like lottie-web, a remap past the end of its pre-composition now shows nothing instead of the last frame
- Support the `loopOut()` and `loopIn()` expressions (`cycle`, `pingpong`, `offset` and `continue`), without a JavaScript engine: a looping property, like the time remapping of a pre-composition or an opacity, no longer stops on its last keyframe
- Warn that an expression is not supported when it is in the `x` key of a property, where Bodymovin exports it, not only when the whole property is an expression
- Clamp an opacity out of the 0-100% range, e.g. after an overshooting ease, instead of drawing a mask or a pre-composition with another transparency
- Fix an animation failing to load when the base64 of an inline image is wrapped over several lines
- Fix an animation failing to load when its JSON starts with a UTF-8 byte order mark (BOM), as some text editors save it, also in an archive (`.zip`, `.lottie`) or a gzip
- Fix the animations whose colors were changed on LottieFiles before the download being heavily distorted, or failing to load with `Expected a double but was Token.nullToken`. These files were saved after lottie-web processed them (`"__complete": true`), or have a gradient that ends with nulls
- Fix a crash (`Bad state: No element`) when a position is animated between two points so close that the path between them has no length
- Fix a dotLottie 2.0 file failing to load without a custom decoder when a theme or a state machine comes before the animation in the archive
- Fix `RenderCache.raster` crashing when an animation paints with non-finite, zero, or sub-pixel global bounds (e.g. a kept-alive `PageView` item moving off-screen or a zero-scale transform)
- Fix the copies of a repeater being squashed together when its rotation has an anchor point: they now turn around it, like lottie-android and lottie-web
- Fix an animation failing to load when a layer has no transform (`ks`), e.g. an unsupported video layer, or when its transform is `null`
- Fix an animation failing to load, or crashing when it is drawn, when a repeater has no transform (`tr`) or a `null` one, or when its transform has no start or end opacity (`so`, `eo`). A missing transform doesn't move the copies, and a missing opacity is 100%
- Fix the shapes above a hidden repeater (`hd`) disappearing: like lottie-web, a hidden repeater now draws all its copies
- Fix an animation failing to load when a property of a transform, e.g. the rotation of a layer or of a shape group, is `null` or has no value (its `k` is `null` or missing): it now has its default value
- Fix an unrelated layer being used as a track matte, and disappearing, when it is above a matte that is an unsupported layer, e.g. a video. That matte is now ignored: the layer that uses it is drawn without a matte
- Fix the track matte of an unsupported layer, e.g. a video, being drawn as a normal layer
- Fix a track matte that no layer uses being drawn as a normal layer
- Fix the position of a star or a polygon being ignored: it was always drawn at the origin of its group, e.g. the rays of a firework stayed in its center
- Fix Rounded Corners (`rd`) having no effect on a star or a polygon: its sharp corners are now rounded, like in lottie-web, so an animation that has both looks different
- Fix a `ValueDelegate` whose key path starts with a layer's name, e.g. `['Layer', '**']`, also changing the mattes of the other layers, and a crash when `['**', 'Pre-composition']` targets a pre-composition that contains a matte
- Fix the transform delegates, e.g. `ValueDelegate.transformPosition`, having no effect on a shape group that has no transform (`tr`). A wildcard such as `['**']` now also applies to these groups, like to the other ones, so an animation that has some can look different
- Support the orientation (`or`) of 3D layers: it was ignored, so a layer could be drawn upside down or mirrored. The rotations of a 3D layer now also combine in the order of lottie-web, through its parents too: a layer that turns around X or Y as well as around another axis, or that has a 3D parent, can look different
- Fix a layer ignoring the position, rotation and scale of its parent when the parent is an unsupported layer, e.g. a video. The parent itself is still not drawn
- Release the easing curves with the animations that use them: they stayed in memory until the app was closed
- Fix text wrapped in a text box losing the last characters of its lines, which also moved centered and right-aligned lines. A wrapped paragraph now keeps its leading spaces, like lottie-web
- Fix an animated gradient showing the wrong colors, often the same ones for the whole animation, when the number of its stops changes between two keyframes
- Fix a text with a mask, a matte or a blend mode being cut off, or not drawn at all, when the animation is larger than its composition
- Support the position of a text animator, e.g. a text whose letters fly in one after the other: it was ignored, so the text stayed still at its final place. It is not applied when `LottieDelegates.textDirection` or `LottieDelegates.textStyleForRange` is set
- Fix a text animator whose range has a start but no end, e.g. a text that appears letter by letter, always applying to the whole text: the range now goes to the end of the text
- Fix `LottieOptions.enableApplyingOpacityToLayers` drawing a translucent group at the wrong place, or not at all, when it has two or more shapes: its transform was applied twice
- Fix strokes and repeaters being cut off in a layer with a mask, a matte, a blend mode or an effect, and in a translucent group with `enableApplyingOpacityToLayers`: strokes that are scaled up lost their edges, sharp corners lost their tip, and only the first copy of a repeater was sure to be drawn
- Fix `LottieDrawable.antiAliasingSuggested` having no effect when it is `false`: the edges of the fills, the strokes, the solids, the images, the masks and the texts drawn with the glyphs of the animation are no longer smoothed. The texts drawn with a font stay smooth, as Flutter has no setting for them, and nothing changes with the default settings of Impeller. An app that already sets it to `false` now gets hard edges, and its lines thinner than a pixel can look broken
- Fix an image being drawn at the wrong size and place when its resolution is not the size written in the JSON, e.g. when `imageProviderFactory` returns a `ResizeImage` to save memory. Like in lottie-web, it now fills that size, and is cropped around its center if it has another aspect ratio. An app that replaces an image by one of another size, and wants to keep the size of the new one, can use `LottieDelegates.image`, which doesn't change
- Fix the opacity of a solid layer being applied twice, e.g. 50% was drawn as 25%: a translucent solid is now more visible, like in lottie-web
- Fix the opacity of a text layer being applied twice, e.g. 50% was drawn as 25%: a translucent text is now more visible, like in lottie-web
- Fix the opacity of a pre-composition being applied twice to its layers with a track matte: 50% was drawn as 25%, and an inverted matte let the part that it hides show through. It is now applied once, like in lottie-web, so these layers look different while the pre-composition is translucent
- Fix blurs being about twice too strong, and drop shadows about three times too soft: they now have the strength of lottie-android, close to lottie-web. This also applies to `ValueDelegate.blurRadius` and `ValueDelegate.dropShadow`, so a value tuned by eye may need to be raised
- Fix a crash when the key path of a `ValueDelegate` has a wildcard, e.g. `['**']`, and a shape of the animation has no name. Wildcards now also match the groups without a name, like lottie-android
- Fix `ValueDelegate.transformPosition`, and `ValueDelegate.position` for a shape, being ignored when the x and y of the position are animated separately ("Separate Dimensions" in After Effects). The callback receives the current position as both `startValue` and `endValue`, and `overallProgress` as its three progress values. It can go out of the 0-1 range, in a pre-composition that is moved or stretched in time or in a layer oriented along its path, so clamp it before giving it to a `Curve`
- Fix a layer oriented along its path losing its direction when the callback of a `ValueDelegate.transformPosition` uses a `Curve`, e.g. `Curves.easeInOut`, and the animation has no position or has separate x and y. The direction is now taken from the frames before and after the current one, like for the other positions: the callback can receive a progress up to one frame above 1 on the last frame, and below 0 on the first one when x and y are separate, so clamp it before giving it to a `Curve`
- Fix a crash when `ValueDelegate.transformSkew` targets a layer or a group that has no skew
- Fix the skew of a layer or a group leaning along the wrong axis: it is now drawn like lottie-android and lottie-web. This also applies to `ValueDelegate.transformSkew` and `ValueDelegate.transformSkewAngle`, so a value tuned by eye needs to be checked
- Fix `ValueDelegate.transformPosition` having no effect while an animated position stays still, on a hold keyframe or between two equal values: the layer jumped back to its original position. The same goes for `ValueDelegate.transformAnchorPoint`, and for `ValueDelegate.position` on a rectangle, an ellipse or a star
- Fix a text not going back to its original look when its `ValueDelegate.color`, `strokeColor`, `strokeWidth`, `textSize` or `textTracking` is removed: it turned black, or to a size of 10, or lost its stroke or the tracking of its animator. A delegate of these properties without a `value` or a `callback` now also leaves the text as it is in the file
- Fix a `ValueDelegate` with a `relative` value moving at a constant speed instead of with the easing of the animation, e.g. for a rotation, a scale or an opacity. The callbacks received the wrong `linearKeyframeProgress` and `interpolatedKeyframeProgress`, swapped for most properties. If a callback uses them, check it: `linearKeyframeProgress` has no easing, `interpolatedKeyframeProgress` has the easing of the animation and can go out of the 0-1 range when it overshoots
- A `relative` value of `ValueDelegate.rectangleSize` or `ValueDelegate.ellipseSize` now also follows the animation when its width and its height ease differently
- Fix the callback of a transform `ValueDelegate`, e.g. `ValueDelegate.transformRotation`, receiving a progress of 0 when the animation doesn't have the property: always for a shape group or a repeater, and until the progress changed for a layer, so an animation shown at a fixed progress was wrong. The callback now receives the same progress as for a property with a fixed value, which can change what a callback on a layer draws: use `overallProgress`, as `linearKeyframeProgress` and `interpolatedKeyframeProgress` no longer follow it but are 0. In a pre-composition whose start is moved, it also no longer goes out of the 0-1 range, except for a position or an anchor point
- Fix the callback of other delegates, e.g. `ValueDelegate.colorFilter`, receiving a progress of 0 until the progress changed, so an animation shown at a fixed progress was drawn with the wrong value. It was the case of `ValueDelegate.colorFilter` and `ValueDelegate.gradientColor`, of the color, the stroke, the tracking and the size of a text, and of `ValueDelegate.blurRadius` and `ValueDelegate.dropShadow` on a layer without the effect. For the `color` and the `colorFilter` of a solid layer, and the `colorFilter` of an image layer, the progress was always 0: the callback now receives the current one each time the layer is drawn. In a pre-composition whose start is moved, `overallProgress` can go out of the 0-1 range, so clamp it before giving it to a `Curve`
- Fix a rectangle, an ellipse, a star or a polygon not following its `ValueDelegate` while the animation is paused: it stayed as it was when a `ValueDelegate.position`, `ValueDelegate.rectangleSize`, `ValueDelegate.cornerRadius`... was added. When the key path matches several shapes, e.g. `['**']`, only the last one followed a new value
- Fix `ValueDelegate.timeRemap` ignoring the time that the pre-composition plays, whether it has a time remapping or not: a `relative` value froze it, at 1 second plus the offset, and it stayed frozen after the delegate was removed. A `relative` value now plays it ahead or behind, and a delegate added, changed or removed while the animation is paused applies at once. A callback that uses more than `overallProgress` can draw something else, as `startValue` and `endValue` were always 1. With a time remapping, `startFrame`, `endFrame`, `startValue`, `endValue`, `linearKeyframeProgress` and `interpolatedKeyframeProgress` are now the ones of its current keyframe, and `overallProgress` also changes: it no longer goes before the first keyframe or after the last one, except where a `loopOut()` or `loopIn()` repeats them. Without one, `startValue` and `endValue` are the time that the pre-composition plays, in seconds
- Explain why an animation fails to load when its content is empty, its version (`v`) is not like `5.5.7`, its frame rate (`fr`) is missing or not above 0, or its start (`ip`) and end (`op`) frames are missing. The last two were only checked in debug mode: in release mode, `errorBuilder` was not called
- Explain why an animation fails to load when its file is incomplete, e.g. after an interrupted download, or when an archive (`.zip`, `.lottie`) has no animation, instead of errors like `RangeError` or `Bad state: No element`
- Explain why an animation fails to load when its content is not a JSON object, e.g. the HTML page that a server returns instead of the file, rather than suggesting `JsonReader.setLenient(true)`, which an app can't use
- Fix `LottieOptions(enableMergePaths: true)` having no effect: the merge paths were still ignored. An app that already sets it now sees them applied, so its animations can look different. The shapes are also combined correctly when one is cut out of another that surrounds it, when there are three or more of them, and when some are hidden or have trim paths. A `ValueDelegate` still reaches them. The option is still off by default. Add an `enableMergePaths` parameter to the constructor of `LottieDrawable`
- Fix the shapes of a repeater not being combined by the merge paths below it, with `LottieOptions(enableMergePaths: true)`: e.g. a shape was not cut out of another one. The copies of each shape are joined first, then the shapes are combined
- Fix the dashes of a stroke disappearing when its path has a trim path set to "Individually" and the trim reaches the full path: it was drawn as a solid line
- Fix the square caps of a stroke ("Projecting Cap" in After Effects) being drawn as flat ones. Both ends of such a line, and of each of its dashes, are now longer by half the width of the stroke, like in lottie-android and lottie-web, and a line without any length is drawn as a square. An animation that uses them can look different
- Fix the `callback` of a `ValueDelegate` not being drawn while the rest of the animation stays still, when its property has a fixed value in the file or isn't in the file: the animation is now repainted each time the progress changes, like for an animated property. It is also repainted when the callback returns the same value again, so prefer `value` for a value that doesn't change
- Fix the texts of files exported as glyphs by a Bodymovin older than 4.8.0 being unreadable: each character was drawn twice, and once deformed

## 3.8.2
- Fix keyframes with different easing curves sharing one interpolator when their control points hash alike, e.g. a `(1, 0, 0, 1)` ease playing linearly once an animation with linear keyframes was loaded
- Store the sample tables of the easing curves in a `Float64List`, three times smaller

## 3.8.1
- Fix a frame showing the value of the first keyframe when it lands exactly between two keyframes, typically inside a pre-composition (since 3.7.0)
- Sample the exact frame inside pre-compositions too: a hold keyframe or a layer in-point in a pre-composition no longer changes one frame late

## 3.8.0
- Raise the minimum SDK to Dart 3.13 / Flutter 3.47
- Fix fonts embedded in a `.lottie` file overriding the app's fonts of the same family: they now only apply to the animation
- Fix a crash when mounting `Lottie` in a view whose display is no longer known, e.g. on Windows after the displays changed

## 3.7.0
- Support Lottie slots: a property with a `sid` takes its value from the root `slots`, like lottie-web
- Schedule no engine frame while the automatic animation draws the same thing after its first loop, e.g. during a pause (`Lottie.skipUnchangedFrames` turns it off)
- Don't repaint while a keyframe keeps the same value
- Load an animation's images 8 at a time instead of one by one
- Clip cropping fits (`BoxFit.cover`, `fitWidth`, `fitHeight`, `none`) to the widget's box, like `Image`
- Fix auto-oriented layers spinning, and add their Rotation on top, like After Effects
- Fix a one-frame blink when a layer starts exactly on a frame, and a rounding error that could show the previous frame
- Fix a hold keyframe hiding the value of the last keyframe, and a crash on a property with a single keyframe
- Fix a rectangle not following an animated Round Corners, and a constant blur on a fill disappearing after the first frame
- Fix `ValueDelegate.dropShadow` ignoring the alpha of its color, and pass the current colors to `ValueDelegate.gradientColor` callbacks
- Fix crashes with gradient color delegates, and when `LottieDrawable` is created with value delegates

## 3.6.1
- Reduce CPU usage by scheduling frames at the composition frame rate instead of every vsync
- Fix blank frames on pre-compositions using both time remapping and a time stretch
- Fix a CanvasKit stack overflow with animated Trim Paths on Flutter web
- Lower the minimum SDK to Dart 3.11 / Flutter 3.41

## 3.6.0 (retracted)
- Declared support for Flutter 3.32 but failed to compile below 3.41

## 3.5.1
- Fix cropped fits (e.g. `BoxFit.cover`) ignoring `alignment` and always cropping from the top-left
- Fix the raster render cache serving the wrong crop when two animations shared a composition and size but differed in fit/alignment

## 3.5.0
- Throttle the auto-animation to the composition frame rate to reduce rebuilds

## 3.4.0
- Add text animator range selectors (color, stroke, stroke width, tracking and opacity over an animated index/percent range)
- Add `ValueDelegate.path` to override a shape's outline at runtime
- Experimental initial 3D layer support (X/Y rotation approximated as a 2D foreshortening)
- Render strokes correctly under skew by transforming the canvas instead of scaling the stroke width
- Only apply the parent alpha to matte layers
- Fix rounded corners not animating when the shape itself is static
- Fix a flash artifact on polygons with large strokes
- Improve `.lottie`/`.zip` handling: skip `manifest.json` and normalize bundled image paths

## 3.3.3
- Apply the `ShapeFill` fill type consistently when drawing and computing bounds in `FillContent`

## 3.3.2
- Remove usages of deprecated methods in `package:vector_math`

## 3.3.1
- Update `package:archive` to `>=4.0.0` constraint

## 3.3.0
- Requires Flutter 3.27 and fix lints.
- Add conditional imports to prevent importing `dart:io` on Web targets

## 3.2.0
- Apply Blend mode at layer level

## 3.1.3
- Update `package:archive` dependency constraints

## 3.1.2
- Fixes for some animations generated by lottiefiles.com

## 3.1.1
- Fix rounding-off error on progress calculation
- Allow missing end values for integer animations

## 3.1.0
- Use `package:http` for `Lottie.network`. This allows to drop dependency on `dart:html` and be compatible with `wasm`.
- Fix new lints

## 3.0.0
- Add `renderCache` parameter.

```dart
Lottie.asset('assets/complex_animation.json',
  renderCache: RenderCache.raster,
)
```

Opt-in to a special render mode where the frames of the animation are lazily rendered and kept in a cache.  
Subsequent runs of the animation are cheaper to render.

There are 2 kinds of caches:

**RenderCache.raster**: keep the frame rasterized in the cache (as [dart:ui.Image]).
Subsequent runs of the animation are very cheap for both the CPU and GPU but it takes
a lot of memory.  
**RenderCache.drawingCommands**: keep the frame as a list of graphical operations ([dart:ui.Picture]).
Subsequent runs of the animation are cheaper for the CPU but not for the GPU.

- Allow to load Telegram Stickers (.tgs)

```dart
Lottie.asset(
  'sticker.tgs',
  decoder: LottieComposition.decodeGZip,
)
```

- Expose a hook to customize how to decode zip archives. This is useful for dotlottie archives (.lottie) when we want
  to specify a specific .json file inside the archive

```dart
Lottie.asset(
  'animation.lottie',
  decoder: customDecoder,
);

Future<LottieComposition?> customDecoder(List<int> bytes) {
  return LottieComposition.decodeZip(bytes, filePicker: (files) {
    return files.firstWhere((f) => f.name == 'animations/cat.json');
  });
}
```

- Add `backgroundLoading` parameter to `Lottie.asset|network|file|memory`.  
  If `backgroundLoading` is true, the animation will be loaded in a background isolate.  
  This is useful for large animations that can take a long time to parse and block the UI work.

- Remove the name property from `LottieComposition`

- `imageProviderFactory` is not used in .zip file by default anymore.
  To restore the old behaviour, use:
```dart
Future<LottieComposition?> decoder(List<int> bytes) {
  return LottieComposition.decodeZip(bytes, imageProviderFactory: imageProviderFactory);
}

Lottie.asset('anim.json', decoder: decoder)
```

- Disable gradient cache optimization when `ValueDelegate.gradientColor` is used
- Use `DefaultAssetBundle.of` in `AssetLottie` before fallback to `rootBundle`
- Add `BuildContext` optional parameter in `LottieProvider.load`
- Fixed varying opacity stops across keyframes in the same gradient
- Fixed rounded corners for non-closed curves
- Implement auto-orient
- Add support for layer blend mode
- Require Flutter 3.16

## 3.0.0-alpha.4

*See the latest 3.0.0 release*

## 3.0.0-alpha.3

*See the latest 3.0.0 release*

## 3.0.0-alpha.2

*See the latest 3.0.0 release*

## 3.0.0-alpha.1

*See the latest 3.0.0 release*

## 2.7.0
- Support loading Fonts from a zip file
- Fix a bug in Text with strokes
- Fix gradient interpolation for opacity stops beyond the last color stop
- Add color value callback to solid layer

## 2.6.0
- Accept `List<int>` instead of `Uint8List` in `LottieComposition.fromBytes`
- Stroke line cap defaults to butt instead of square

## 2.5.0
- Add layer-level opacity option to LottieOptions
- Fix TextLayer opacity calculation

## 2.4.0
- Require minimum Dart 3.0.0 and Flutter 3.10.0
- Fix a parsing bug when the name property in RoundedCorner was null

## 2.3.2
- Fix a bug when running on the web due to [bitwise operations difference](https://dart.dev/guides/language/numbers#bitwise-operations).

## 2.3.1
- Fix an assertion for null `ShapeTrimPathType.type`.

## 2.3.0
- Fixed a failed assertion (`dirty: is not true`) when calling `setState` inside `onLoaded` callback.
- Update point text y offset
- Makes static compositions not animate by default

## 2.2.0
Apply the latest fixes from Lottie-Android:

- Overhaul text layout
- Fix rounded corners modifying already rounded corners
- Support box position in Document Data
- Allow interpolating between gradients with different opacity stops
- Add support for gradient opacity stops

## 2.1.0
- Improve the cache to ensure that there is not an empty frame each time we load an animation.  
  The method `AssetLottie('anim.json').load()` returns a `SynchronousFuture` if it has been loaded previously.
- Expose the `LottieCache` singleton.
  It allows to change the cache behaviour and clear the entries.

```dart
void main() {
  Lottie.cache.maximumSize = 10;
  Lottie.cache.clear();
  Lottie.cache.evict(NetworkLottie('https://lottie.com/anim.json'));
}
```

## 2.0.0
- **Breaking change**: the lottie widget will be smaller if it relies on the intrinsic size of the composition. 

Previously the lottie parser was automatically multiplying the size of the composition by `window.devicePixelRatio`.
This was incorrect as it results in a widget of a different size depending on the pixel ratio of the monitor. 
Furthermore, it created some bugs when the property `window.devicePixelRatio` was not available immediately at the start
of the app (on Android release builds). 

The code can be adapted to specify explicitly the size of the animation with `width`, `height` and `fit` properties.

```dart
Scaffold(
  body: Center(
    child: Lottie.asset(
      'assets/LottieLogo1.json',
      height: 800,
      fit: BoxFit.contain,
    ),
  ),
);
```

## 1.4.3
- Fixed some lints with Flutter 3.3. 

## 1.4.2
- Use `FilterQuality.low` as default to draw image layers.

## 1.4.1
- Allow `AlignmentGeometry` for `alignment`.

## 1.4.0
- Added `filterQuality` property to control the performance vs quality trade-off to use when drawing images

## 1.3.0
- Added support for rounded corners on shapes and rects
- Add support for text in dynamic properties (`ValueDelegate`)

Example:

```dart
Lottie.asset(
  'assets/DynamicText.json',
  delegates: LottieDelegates(values: [
    ValueDelegate.text(
      ['Text layer'], // The path to the text element to change
      value: 'The new text',
    ),
  ]),
)
```

- Improve stroke with offset
- Add support for reversed polystar paths
- Enforce order of operations to avoid rounding errors

## 1.2.2
- Internal maintenance: fix lints for Flutter 2.10

## 1.2.1
- Fix: Revert Cubic to `PathInterpolator.cubic`

## 1.2.0
- Add support for gaussian blurs.

Example to blur some elements dynamically:
  
```dart
Lottie.asset(
  'assets/AndroidWave.json',
  delegates: LottieDelegates(values: [
    ValueDelegate.blurRadius(
      ['**'], // The path to the element to blur
      value: 20,
    ),
  ]),
)
```

- Add support for drop shadows.

Example to add a shadow dynamically:
```dart
Lottie.asset(
  'assets/animation.json',
  delegates: LottieDelegates(values: [
    ValueDelegate.dropShadow(
      ['**'], // The path to the elements with shadow
      value: const DropShadow(
        color: Colors.blue,
        direction: 140,
        distance: 60,
        radius: 10,
      ),
    ),
  ]),
)
```

## 1.1.0
- Add `errorBuilder` callback to provide an alternative widget in case an error occurs during loading.
```dart
Lottie.network(
  'https://example.does.not.exist/lottie.json',
  errorBuilder: (context, exception, stackTrace) {
    return const Text('😢');
  },
);
```

- Add `onWarning` to be notified when a warning occurs during the animation parsing or painting.
  Previously the warnings where written in an internal `logger`.
  ```dart
  Lottie.asset('animation.json'
    onWarning: (warning) {
      _logger.info(warning);
    },
  );
  ```
- Various bug fixes

## 1.0.1
- Implement `RenderBox.computeDryLayout`

## 1.0.0
- Migrate to null safety
- Fix some rendering bugs
- Add an image delegate to dynamically change images
- Allow to use an imageProviderFactory with a zip file

## 0.7.1
- Fix a crash for some lottie file with empty paths.

## 0.7.0+1
- Fix Flutter Web compilation error

## 0.7.0
- Performance improvement for complex animations.

## 0.6.0
- Runs the animation at the frame rate specified in the json file (ie. An animation encoded with a 20 FPS will only
  be paint 20 times per seconds even though the AnimationController will invalidate the widget 60 times per seconds).  
  A new property `frameRate` allows to opt-out this behavior and have the widget to repaint at the device frame rate 
   (`FrameRate.max`).
- Automatically add a `RepaintBoundary` around the widget. Since `Lottie` animations are generally complex to paint, a
   `RepaintBoundary` will separate the animation with the rest of the app and improve performance. A new property `addRepaintBoundary`
   allows to opt-out this behavior.
- Fix a bug where we would call `markNeedPaint` when the animation was not changing. This removes unnecessary paints in
  animations with static periods.

## 0.5.1
- Remove direct dependencies on dart:io to support Flutter Web

## 0.5.0
- Support loading animation from network in a web app
- Fix a couple of bugs with the web dev compiler

## 0.4.1
- Support color value stored as RGB, not RGBA 

## 0.4.0+1
- Support latest version of the `characters` package

## 0.4.0
- Disable "Merge paths" by default and provide an option to enable them.  
This is the same behavior as in Lottie-android.  
Merge paths currently don't work if the the operand shape is entirely contained within the
first shape. If you need to cut out one shape from another shape, use an even-odd fill type
instead of using merge paths.

Merge paths can be enabled with:
```dart
Lottie.asset('file.json', options: LottieOptions(enableMergePaths: true));
```


## 0.3.6
- Export the `Marker` class

## 0.3.5
- Fix a bug with a wrongly clipped rectangle. 

## 0.3.4
- Fix a bug with dashed path

## 0.3.3
- Fix a bug with rounded rectangle shape

## 0.3.2
- Fix a bug with "repeater" content

## 0.3.1
- Support dashed path

## 0.3.0+1
- Specify a version range for the dependency on `characters`.

## 0.3.0
- Add `LottieDelegates` a group of options to customize the lottie animation at runtime.
  ie: Dynamically modify color, position, size, text... of every elements of the animation.
- Correctly display Linear and Radial Gradients
- Integrate latest changes from Lottie-android

## 0.2.2
- Add a [repeat] parameter to specify if the automatic animation should loop.
- Add the [animate], [reverse], [repeat] properties on `LottieBuilder`
- Fix bug with `onLoaded` callback when the `LottieProvider` is changed

## 0.2.1
- Fix a big bug in the path transformation code. A lot more animations look correct now.

## 0.2.0+1
- Improve readme
- (internal) Add golden tests

## 0.2.0
- Support loading the animation and its images from a zip file
- Breaking: `LottieComposition.fromBytes` and `fromByteData` are now asynchronous.

## 0.1.4
- Support images in animation
- Basic support for text in animation (work in progress)

## 0.1.3
- Support Polystar shape
- Reorganize examples.

## 0.1.2
- Implement `Lottie.network`, `Lottie.file` and `Lottie.memory`

## 0.1.1
- Fix analysis lints

## 0.1.0
- Initial conversion of [lottie-android](https://github.com/airbnb/lottie-android) to Dart/Flutter
