import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme.dart';

/// لوحة توقيع بالإصبع. تُرجع صورة PNG بخلفية شفافة (base64) أو null عند الإلغاء.
Future<String?> showSignaturePad(BuildContext context, {required String signerName}) => Navigator.of(context).push<String>(
      MaterialPageRoute(fullscreenDialog: true, builder: (_) => _SignaturePadScreen(signerName: signerName)),
    );

class _SignaturePadScreen extends StatefulWidget {
  const _SignaturePadScreen({required this.signerName});
  final String signerName;

  @override
  State<_SignaturePadScreen> createState() => _SignaturePadScreenState();
}

class _SignaturePadScreenState extends State<_SignaturePadScreen> {
  final _strokes = <List<Offset>>[];
  Size _size = Size.zero;
  bool _busy = false;

  int get _points => _strokes.fold(0, (s, x) => s + x.length);

  Future<void> _done() async {
    if (_points < 12 || _size.isEmpty) return;
    setState(() => _busy = true);
    try {
      const scale = 2.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(scale);
      _SignaturePainter(_strokes, const Color(0xFF0B1F3A)).paint(canvas, _size);
      final image = await recorder.endRecording().toImage((_size.width * scale).ceil(), (_size.height * scale).ceil());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (!mounted || data == null) return;
      Navigator.pop(context, base64Encode(data.buffer.asUint8List()));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        title: const Text('التوقيع'),
        actions: [
          TextButton(onPressed: _strokes.isEmpty ? null : () => setState(_strokes.clear), child: const Text('مسح')),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: FilledButton(
            onPressed: _busy || _points < 12 ? null : _done,
            child: const Text('اعتماد التوقيع'),
          ),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('وقّع داخل المربع: ${widget.signerName}', style: TextStyle(color: p.muted)),
            const SizedBox(height: 10),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: p.border, width: 1.5),
                ),
                clipBehavior: Clip.antiAlias,
                child: LayoutBuilder(builder: (context, box) {
                  _size = Size(box.maxWidth, box.maxHeight);
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (d) => setState(() => _strokes.add([d.localPosition])),
                    onPanUpdate: (d) => setState(() => _strokes.last.add(d.localPosition)),
                    child: CustomPaint(
                      painter: _SignaturePainter(_strokes, const Color(0xFF0B1F3A)),
                      child: _strokes.isEmpty
                          ? Center(child: Text('ارسم توقيعك هنا', style: TextStyle(color: Colors.grey.shade400, fontSize: 18)))
                          : const SizedBox.expand(),
                    ),
                  );
                }),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter(this.strokes, this.color);
  final List<List<Offset>> strokes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final s in strokes) {
      if (s.length == 1) {
        canvas.drawCircle(s.first, 1.5, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(s.first.dx, s.first.dy);
      for (var i = 1; i < s.length; i++) {
        final a = s[i - 1], b = s[i];
        path.quadraticBezierTo(a.dx, a.dy, (a.dx + b.dx) / 2, (a.dy + b.dy) / 2);
      }
      path.lineTo(s.last.dx, s.last.dy);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter old) => true;
}
