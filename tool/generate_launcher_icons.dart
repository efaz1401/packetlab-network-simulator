import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// Generates clean-room cyan/navy network topology PNG launcher icons across
/// all Android mipmap densities (`mdpi`..`xxxhdpi`) and Android Adaptive Icon XMLs
/// using pure Dart (`dart:io` + `ZLibCodec`) with zero external dependencies.
void main() {
  const resRoot = 'apps/android_packet_tracer/android/app/src/main/res';

  const densities = <(String dir, int px)>[
    ('mipmap-mdpi', 48),
    ('mipmap-hdpi', 72),
    ('mipmap-xhdpi', 96),
    ('mipmap-xxhdpi', 144),
    ('mipmap-xxxhdpi', 192),
  ];

  for (final (folder, size) in densities) {
    final outDir = Directory('$resRoot/$folder');
    if (!outDir.existsSync()) outDir.createSync(recursive: true);
    final pngBytes = _renderTopologyIconPng(size);
    final outFile = File('${outDir.path}/ic_launcher.png');
    outFile.writeAsBytesSync(pngBytes);
    stdout.writeln('Generated ${outFile.path} (${size}x$size, ${pngBytes.length} bytes)');
  }

  _writeTextFile(
    '$resRoot/values/ic_launcher_background.xml',
    _backgroundXml,
  );
  _writeTextFile(
    '$resRoot/mipmap-anydpi-v26/ic_launcher.xml',
    _adaptiveIconXml,
  );
  _writeTextFile(
    '$resRoot/drawable/ic_launcher_foreground.xml',
    _foregroundVectorXml,
  );
  stdout.writeln('Generated Android adaptive icon XML resources.');
}

void _writeTextFile(String path, String contents) {
  final file = File(path);
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(contents);
  stdout.writeln('Generated $path');
}

const String _backgroundXml = '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#0B1D33</color>
</resources>
''';

const String _adaptiveIconXml = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
</adaptive-icon>
''';

const String _foregroundVectorXml = '''<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">

    <!-- Subtle topology halo inside the 66dp adaptive safe zone -->
    <path
        android:pathData="M54,28 A26,26 0 1,1 53.99,28 Z"
        android:strokeWidth="1.6"
        android:strokeColor="#1E4E79" />

    <!-- Links between central hub and satellite nodes -->
    <path
        android:pathData="M34,36 L54,52 M74,36 L54,52 M54,52 L54,75"
        android:strokeWidth="2.8"
        android:strokeColor="#7DD3FC"
        android:strokeLineCap="round" />

    <!-- Link-up LED dots -->
    <path
        android:fillColor="#22C55E"
        android:pathData="M43,43.2 m-2.1,0 a2.1,2.1 0 1,0 4.2,0 a2.1,2.1 0 1,0 -4.2,0" />
    <path
        android:fillColor="#22C55E"
        android:pathData="M65,43.2 m-2.1,0 a2.1,2.1 0 1,0 4.2,0 a2.1,2.1 0 1,0 -4.2,0" />
    <path
        android:fillColor="#22C55E"
        android:pathData="M54,65 m-2.1,0 a2.1,2.1 0 1,0 4.2,0 a2.1,2.1 0 1,0 -4.2,0" />

    <!-- Satellite host/switch nodes -->
    <path
        android:fillColor="#0284C7"
        android:strokeColor="#BAE6FD"
        android:strokeWidth="1.5"
        android:pathData="M34,36 m-5.6,0 a5.6,5.6 0 1,0 11.2,0 a5.6,5.6 0 1,0 -11.2,0" />
    <path
        android:fillColor="#0284C7"
        android:strokeColor="#BAE6FD"
        android:strokeWidth="1.5"
        android:pathData="M74,36 m-5.6,0 a5.6,5.6 0 1,0 11.2,0 a5.6,5.6 0 1,0 -11.2,0" />
    <path
        android:fillColor="#0284C7"
        android:strokeColor="#BAE6FD"
        android:strokeWidth="1.5"
        android:pathData="M54,75 m-6.0,0 a6.0,6.0 0 1,0 12.0,0 a6.0,6.0 0 1,0 -12.0,0" />

    <!-- Central router/hub node -->
    <path
        android:fillColor="#00B4D8"
        android:strokeColor="#E0F2FE"
        android:strokeWidth="1.8"
        android:pathData="M54,52 m-10.5,0 a10.5,10.5 0 1,0 21.0,0 a10.5,10.5 0 1,0 -21.0,0" />

    <!-- Four-way geometric routing cross -->
    <path
        android:pathData="M48.5,52 L59.5,52 M54,46.5 L54,57.5"
        android:strokeWidth="2.4"
        android:strokeColor="#FFFFFF"
        android:strokeLineCap="round" />
    <path
        android:fillColor="#FFFFFF"
        android:pathData="M54,52 m-2.0,0 a2.0,2.0 0 1,0 4.0,0 a2.0,2.0 0 1,0 -4.0,0" />
</vector>
''';

Uint8List _renderTopologyIconPng(int size) {
  final rgba = Uint8List(size * size * 4);
  final aa = 1.3 / size;

  const center = (0.50, 0.48);
  const topLeft = (0.27, 0.28);
  const topRight = (0.73, 0.28);
  const bottom = (0.50, 0.77);

  for (var py = 0; py < size; py++) {
    final y = (py + 0.5) / size;
    for (var px = 0; px < size; px++) {
      final x = (px + 0.5) / size;

      // Rounded-square launcher badge SDF (half-extent 0.46, corner radius 0.17).
      final dBadge = _sdRoundedBox(x - 0.5, y - 0.5, 0.46, 0.46, 0.17);
      final badgeAlpha = _smoothAlpha(-dBadge, aa);
      if (badgeAlpha <= 0) continue;

      // Vertical navy gradient background (#0B1D33 -> #123154).
      final tGrad = y.clamp(0.0, 1.0);
      var r = _lerp(11, 18, tGrad);
      var g = _lerp(29, 49, tGrad);
      var b = _lerp(51, 84, tGrad);
      final a = badgeAlpha;

      // Subtle cyan-navy rim inside rounded square.
      final rimDist = (dBadge + 0.015).abs() - 0.008;
      final rimAlpha = _smoothAlpha(-rimDist, aa) * 0.55;
      (r, g, b) = _blendRgb(r, g, b, 56, 189, 248, rimAlpha);

      // Subtle outer topology ring.
      final dRing = (_dist(x, y, center.$1, center.$2) - 0.30).abs() - 0.009;
      final ringAlpha = _smoothAlpha(-dRing, aa) * 0.7;
      (r, g, b) = _blendRgb(r, g, b, 30, 78, 121, ringAlpha);

      // Cable segments from center to satellite nodes.
      final dSeg = math.min(
        _sdSegment(x, y, topLeft.$1, topLeft.$2, center.$1, center.$2),
        math.min(
          _sdSegment(x, y, topRight.$1, topRight.$2, center.$1, center.$2),
          _sdSegment(x, y, center.$1, center.$2, bottom.$1, bottom.$2),
        ),
      );
      final cableAlpha = _smoothAlpha(-(dSeg - 0.017), aa);
      (r, g, b) = _blendRgb(r, g, b, 125, 211, 252, cableAlpha);

      // Emerald link-light dots at link midpoints.
      final dLed = math.min(
        _dist(x, y, 0.37, 0.365) - 0.025,
        math.min(
          _dist(x, y, 0.63, 0.365) - 0.025,
          _dist(x, y, 0.50, 0.64) - 0.025,
        ),
      );
      final ledAlpha = _smoothAlpha(-dLed, aa);
      (r, g, b) = _blendRgb(r, g, b, 34, 197, 94, ledAlpha);

      // Satellite nodes (fill + bright border).
      final dSatBorder = math.min(
        _dist(x, y, topLeft.$1, topLeft.$2) - 0.075,
        math.min(
          _dist(x, y, topRight.$1, topRight.$2) - 0.075,
          _dist(x, y, bottom.$1, bottom.$2) - 0.079,
        ),
      );
      final dSatFill = math.min(
        _dist(x, y, topLeft.$1, topLeft.$2) - 0.061,
        math.min(
          _dist(x, y, topRight.$1, topRight.$2) - 0.061,
          _dist(x, y, bottom.$1, bottom.$2) - 0.065,
        ),
      );
      (r, g, b) = _blendRgb(r, g, b, 186, 230, 253, _smoothAlpha(-dSatBorder, aa));
      (r, g, b) = _blendRgb(r, g, b, 2, 132, 199, _smoothAlpha(-dSatFill, aa));

      // Central router node (white-cyan border + bright cyan fill).
      final dCenter = _dist(x, y, center.$1, center.$2);
      (r, g, b) = _blendRgb(r, g, b, 224, 242, 254, _smoothAlpha(-(dCenter - 0.145), aa));
      (r, g, b) = _blendRgb(r, g, b, 0, 180, 216, _smoothAlpha(-(dCenter - 0.125), aa));

      // Four-way geometric routing cross inside central node.
      final dCrossH = _sdSegment(
        x,
        y,
        center.$1 - 0.068,
        center.$2,
        center.$1 + 0.068,
        center.$2,
      );
      final dCrossV = _sdSegment(
        x,
        y,
        center.$1,
        center.$2 - 0.068,
        center.$1,
        center.$2 + 0.068,
      );
      final dCross = math.min(math.min(dCrossH, dCrossV) - 0.015, dCenter - 0.024);
      (r, g, b) = _blendRgb(r, g, b, 255, 255, 255, _smoothAlpha(-dCross, aa));

      final idx = (py * size + px) * 4;
      rgba[idx] = r.round().clamp(0, 255);
      rgba[idx + 1] = g.round().clamp(0, 255);
      rgba[idx + 2] = b.round().clamp(0, 255);
      rgba[idx + 3] = (a * 255).round().clamp(0, 255);
    }
  }

  return _encodeRgbaPng(size, size, rgba);
}

double _hypot(double a, double b) => math.sqrt(a * a + b * b);

double _dist(double x1, double y1, double x2, double y2) =>
    _hypot(x1 - x2, y1 - y2);

double _sdRoundedBox(double px, double py, double bx, double by, double r) {
  final qx = px.abs() - (bx - r);
  final qy = py.abs() - (by - r);
  final out = _hypot(math.max(qx, 0.0), math.max(qy, 0.0));
  final inside = math.min(math.max(qx, qy), 0.0);
  return out + inside - r;
}

double _sdSegment(
  double px,
  double py,
  double ax,
  double ay,
  double bx,
  double by,
) {
  final pax = px - ax;
  final pay = py - ay;
  final bax = bx - ax;
  final bay = by - ay;
  final denom = bax * bax + bay * bay;
  final h = denom == 0 ? 0.0 : ((pax * bax + pay * bay) / denom).clamp(0.0, 1.0);
  return _hypot(pax - bax * h, pay - bay * h);
}

double _smoothAlpha(double signedInside, double aa) =>
    ((signedInside / aa) + 0.5).clamp(0.0, 1.0);

double _lerp(double a, double b, double t) => a + (b - a) * t;

(double, double, double) _blendRgb(
  double r,
  double g,
  double b,
  double fr,
  double fg,
  double fb,
  double alpha,
) {
  if (alpha <= 0) return (r, g, b);
  final inv = 1.0 - alpha;
  return (r * inv + fr * alpha, g * inv + fg * alpha, b * inv + fb * alpha);
}

Uint8List _encodeRgbaPng(int width, int height, Uint8List rgba) {
  final out = BytesBuilder(copy: false);
  // PNG 8-byte magic header.
  out.add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

  final ihdr = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // 8 bits per channel
    ..setUint8(9, 6) // Color type 6: RGBA
    ..setUint8(10, 0) // Compression: deflate
    ..setUint8(11, 0) // Filter: adaptive
    ..setUint8(12, 0); // Interlace: none
  _writeChunk(out, 'IHDR', ihdr.buffer.asUint8List());

  final rowStride = width * 4;
  final rawScanlines = Uint8List(height * (1 + rowStride));
  for (var y = 0; y < height; y++) {
    final dstOffset = y * (1 + rowStride);
    rawScanlines[dstOffset] = 0; // Filter type 0 (None)
    rawScanlines.setRange(
      dstOffset + 1,
      dstOffset + 1 + rowStride,
      rgba,
      y * rowStride,
    );
  }
  final compressed = ZLibCodec().encode(rawScanlines);
  _writeChunk(out, 'IDAT', compressed);
  _writeChunk(out, 'IEND', const []);

  return out.takeBytes();
}

void _writeChunk(BytesBuilder out, String type, List<int> data) {
  final header = ByteData(4)..setUint32(0, data.length);
  out.add(header.buffer.asUint8List());

  final typeBytes = type.codeUnits;
  final crcInput = Uint8List(4 + data.length)
    ..setRange(0, 4, typeBytes)
    ..setRange(4, 4 + data.length, data);
  out.add(typeBytes);
  out.add(data);

  final crc = ByteData(4)..setUint32(0, _crc32(crcInput));
  out.add(crc.buffer.asUint8List());
}

final Uint32List _crcTable = _buildCrcTable();

Uint32List _buildCrcTable() {
  final table = Uint32List(256);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
    }
    table[n] = c;
  }
  return table;
}

int _crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final byte in bytes) {
    c = _crcTable[(c ^ byte) & 0xFF] ^ (c >>> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}
