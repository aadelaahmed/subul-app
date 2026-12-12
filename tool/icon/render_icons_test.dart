// The Subul app icon (NEXT-TASKS N22, Adel's pick: option 3): the word سُبُل in Kufi, lamp gold on night navy, with a
// short gold line under it. Drawn here by Flutter itself with the app's own Noto Kufi Arabic, and written into every
// PNG the platforms use. Not part of the test suite (it lives in tool/). From subul-app:
//
//   flutter test tool/icon                                  writes every icon file in the project
//   flutter test tool/icon --dart-define=PREVIEW=<folder>   only a preview sheet, into <folder>
//
// Files written (sizes as the platforms ask):
//   iOS        AppIcon set (opaque, no alpha: the App Store refuses it), LaunchImage (navy word on transparent)
//   Android    ic_launcher (legacy, rounded square), ic_launcher_foreground (adaptive and monochrome, inside the 66dp
//              safe circle; the background is @color/ic_launcher_background), launch_image (before Android 12),
//              ic_notification (white on transparent, 24dp)
//   Web        favicon, Icon-192/512 (rounded), Icon-maskable-192/512 (full bleed, 80% safe zone)
//   Store      store/icon-512.png (opaque square), store/feature-1024x500.png (needs IBM Plex Sans Arabic, bundled)
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const night = Color(0xFF131C2E);
const gold = Color(0xFFF5B841);
const paper = Color(0xFFFBF7EF);
const white = Color(0xFFFFFFFF);
const _preview = String.fromEnvironment('PREVIEW');

/// The mark on a [size]-pixel square: the word at [scale] of its full size (1 fills the square as on iOS), centred, with
/// the short line under it. [bg] fills the square first (rounded by [radius] × size), or leaves it transparent.
void paintMark(Canvas canvas, double size, {Color ink = gold, Color? bg, double scale = 1, double radius = 0, bool line = true}) {
  if (bg != null) {
    final r = Radius.circular(radius * size);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & Size(size, size), r), Paint()..color = bg);
  }
  final fontSize = size * 0.30 * scale;
  final word = _paragraph('سُبُل', 'NotoKufi', fontSize, ink, size, FontWeight.w800);
  // The ink runs from the damma (0.79 em above the baseline) to the dot of the ba (0.23 em below), and the line
  // under it to 0.58 em: the baseline sits so that the whole group is centred.
  final metrics = word.computeLineMetrics().first;
  final baseline = size * 0.5 + fontSize * (line ? 0.105 : 0.28);
  canvas.drawParagraph(word, Offset(0, baseline - metrics.ascent));
  if (line) {
    final w = size * 0.2 * scale;
    final h = fontSize * 0.08;
    final top = baseline + fontSize * 0.50;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH((size - w) / 2, top, w, h), Radius.circular(h / 2)),
      Paint()..color = ink.withValues(alpha: 0.55),
    );
  }
}

ui.Paragraph _paragraph(String text, String family, double fontSize, Color color, double width, FontWeight weight,
    {TextAlign align = TextAlign.center}) {
  final b = ui.ParagraphBuilder(ui.ParagraphStyle(textDirection: TextDirection.rtl, textAlign: align))
    ..pushStyle(ui.TextStyle(fontFamily: family, fontSize: fontSize, color: color, fontWeight: weight, height: 1))
    ..addText(text);
  return b.build()..layout(ui.ParagraphConstraints(width: width));
}

/// The Play Store feature graphic: the word large on the right (RTL), the two lines of what the app is on the left.
void paintFeature(Canvas canvas) {
  canvas.drawRect(const Rect.fromLTWH(0, 0, 1024, 500), Paint()..color = night);
  canvas.drawCircle(const Offset(820, 250), 170, Paint()..color = gold.withValues(alpha: 0.07));
  canvas.save();
  canvas.translate(820 - 170, 250 - 170);
  paintMark(canvas, 340);
  canvas.restore();
  final title = _paragraph('مقاطع قصيرة من الدروس، مرتبة في أبواب', 'Plex', 34, paper, 560, FontWeight.w700,
      align: TextAlign.right);
  final sub = _paragraph('ادخل الباب الذي تحتاجه الآن، وابدأ بمقطع قصير', 'Plex', 27, gold, 560, FontWeight.w500,
      align: TextAlign.right);
  canvas.drawParagraph(title, Offset(64, 250 - title.height - 8));
  canvas.drawParagraph(sub, Offset(64, 262));
}

Future<ui.Image> _draw(int w, int h, void Function(Canvas) paint) {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder));
  return recorder.endRecording().toImage(w, h);
}

/// PNG bytes; opaque ones are written as RGB with no alpha channel (iOS app icons must have none).
Future<Uint8List> _png(ui.Image image, {required bool opaque}) async {
  if (!opaque) return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!.buffer.asUint8List();
  final w = image.width, h = image.height;
  final raw = BytesBuilder();
  for (var y = 0; y < h; y++) {
    raw.addByte(0);
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      raw.add([rgba[i], rgba[i + 1], rgba[i + 2]]);
    }
  }
  final out = BytesBuilder()..add([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  void chunk(String type, List<int> data) {
    final body = [...type.codeUnits, ...data];
    out
      ..add(_u32(data.length))
      ..add(body)
      ..add(_u32(_crc(body)));
  }

  chunk('IHDR', [..._u32(w), ..._u32(h), 8, 2, 0, 0, 0]);
  chunk('IDAT', ZLibEncoder(level: 9).convert(raw.takeBytes()));
  chunk('IEND', []);
  return out.takeBytes();
}

List<int> _u32(int v) => [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255];

final _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

int _crc(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 255] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}

/// One output: its path in the project, its size, how it is drawn, and whether it is opaque.
typedef _Out = (String path, int w, int h, void Function(Canvas, double) paint, bool opaque);

void _full(Canvas c, double s) => paintMark(c, s, bg: night);
void _rounded(Canvas c, double s) => paintMark(c, s, bg: night, radius: 0.22);
void _foreground(Canvas c, double s) => paintMark(c, s, scale: 0.6); // inside the 66/108 safe circle
void _maskable(Canvas c, double s) => paintMark(c, s, bg: night, scale: 0.72); // web: 80% safe zone
void _launch(Canvas c, double s) => paintMark(c, s, ink: night, scale: 0.8);
void _notification(Canvas c, double s) => paintMark(c, s, ink: white, scale: 1.25, line: false);

List<_Out> _outputs() {
  const ios = 'ios/Runner/Assets.xcassets';
  const res = 'android/app/src/main/res';
  final out = <_Out>[
    for (final (name, px) in [
      ('20x20@1x', 20), ('20x20@2x', 40), ('20x20@3x', 60), ('29x29@1x', 29), ('29x29@2x', 58), ('29x29@3x', 87),
      ('40x40@1x', 40), ('40x40@2x', 80), ('40x40@3x', 120), ('60x60@2x', 120), ('60x60@3x', 180),
      ('76x76@1x', 76), ('76x76@2x', 152), ('83.5x83.5@2x', 167), ('1024x1024@1x', 1024),
    ])
      ('$ios/AppIcon.appiconset/Icon-App-$name.png', px, px, _full, true),
    for (final (suffix, px) in [('', 128), ('@2x', 256), ('@3x', 384)])
      ('$ios/LaunchImage.imageset/LaunchImage$suffix.png', px, px, _launch, false),
    for (final (density, k) in [('mdpi', 1.0), ('hdpi', 1.5), ('xhdpi', 2.0), ('xxhdpi', 3.0), ('xxxhdpi', 4.0)]) ...[
      ('$res/mipmap-$density/ic_launcher.png', (48 * k).round(), (48 * k).round(), _rounded, false),
      ('$res/mipmap-$density/ic_launcher_foreground.png', (108 * k).round(), (108 * k).round(), _foreground, false),
      ('$res/drawable-$density/launch_image.png', (128 * k).round(), (128 * k).round(), _launch, false),
      ('$res/drawable-$density/ic_notification.png', (24 * k).round(), (24 * k).round(), _notification, false),
    ],
    ('web/favicon.png', 32, 32, _rounded, false),
    ('web/icons/Icon-192.png', 192, 192, _rounded, false),
    ('web/icons/Icon-512.png', 512, 512, _rounded, false),
    ('web/icons/Icon-maskable-192.png', 192, 192, _maskable, true),
    ('web/icons/Icon-maskable-512.png', 512, 512, _maskable, true),
    ('store/icon-512.png', 512, 512, _full, true),
  ];
  return out;
}

Future<void> _loadFont(String family, List<String> files) async {
  final loader = FontLoader(family);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$f').readAsBytesSync())));
  }
  await loader.load();
}

/// A sheet to look at before writing: the iOS icon, Android's adaptive icon in its round and squircle masks, the
/// small sizes, the splash, the notification icon on a dark bar, and the feature graphic.
void paintPreview(Canvas c) {
  c.drawRect(const Rect.fromLTWH(0, 0, 1400, 1100), Paint()..color = const Color(0xFFE4DCCB));
  void at(double x, double y, double s, void Function(Canvas, double) paint, {Path? clip}) {
    c.save();
    c.translate(x, y);
    if (clip != null) c.clipPath(clip);
    paint(c, s);
    c.restore();
  }

  at(40, 40, 300, (c, s) => paintMark(c, s, bg: night, radius: 0.225));
  // Android adaptive: background colour + foreground, masked to a circle and to a squircle (the visible 72 of 108).
  void adaptive(Canvas c, double s) {
    c.drawRect(Offset.zero & Size(s, s), Paint()..color = night);
    _foreground(c, s);
  }

  final s = 300.0, inset = s * 18 / 108;
  at(380, 40, s, adaptive, clip: Path()..addOval(Rect.fromLTWH(inset, inset, s - 2 * inset, s - 2 * inset)));
  at(720, 40, s, adaptive,
      clip: Path()
        ..addRRect(RRect.fromRectAndRadius(
            Rect.fromLTWH(inset, inset, s - 2 * inset, s - 2 * inset), Radius.circular((s - 2 * inset) * 0.3))));
  var x = 40.0;
  for (final px in [180.0, 120.0, 87.0, 60.0, 48.0, 29.0]) {
    at(x, 380, px, _rounded);
    x += px + 30;
  }
  c.drawRect(const Rect.fromLTWH(660, 380, 300, 180), Paint()..color = paper);
  at(740, 400, 140, _launch);
  c.drawRect(const Rect.fromLTWH(1000, 380, 360, 60), Paint()..color = const Color(0xFF202124));
  for (var i = 0; i < 3; i++) {
    at(1016 + i * 56.0, 390, 40, _notification);
  }
  c.save();
  c.translate(40, 600);
  c.scale(0.9);
  paintFeature(c);
  c.restore();
}

void main() {
  testWidgets('render the app icon', (tester) async {
    await tester.runAsync(() async {
      await _loadFont('NotoKufi', ['NotoKufiArabic-ExtraBold.ttf']);
      await _loadFont('Plex', ['IBMPlexSansArabic-Medium.ttf', 'IBMPlexSansArabic-Bold.ttf']);
      if (_preview.isNotEmpty) {
        final image = await _draw(1400, 1100, paintPreview);
        File('$_preview/icon-preview.png').writeAsBytesSync(await _png(image, opaque: true));
        return;
      }
      for (final (path, w, h, paint, opaque) in _outputs()) {
        final image = await _draw(w, h, (c) => paint(c, w.toDouble()));
        File(path)
          ..createSync(recursive: true)
          ..writeAsBytesSync(await _png(image, opaque: opaque));
      }
      final feature = await _draw(1024, 500, paintFeature);
      File('store/feature-1024x500.png').writeAsBytesSync(await _png(feature, opaque: true));
    });
  });
}
