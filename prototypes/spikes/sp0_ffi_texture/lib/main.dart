import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'native.dart';

void main() => runApp(const Sp0App());

const _graphite = Color(0xFF101619);
const _panel = Color(0xFF192226);
const _teal = Color(0xFF55C7B5);
const _textSecondary = Color(0xFF929FA3);

class Sp0App extends StatelessWidget {
  const Sp0App({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'SP-0 · FFI + Texture',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: _graphite,
      colorScheme: const ColorScheme.dark(primary: _teal, surface: _panel),
    ),
    home: const Sp0Screen(),
  );
}

class Sp0Screen extends StatefulWidget {
  const Sp0Screen({super.key});

  @override
  State<Sp0Screen> createState() => _Sp0ScreenState();
}

class _Sp0ScreenState extends State<Sp0Screen> {
  final _renderer = NativeRenderer();
  StreamSubscription<RenderStats>? _sub;
  RenderStats? _stats;
  int? _textureId;
  bool _running = false;
  double _layers = 40;
  String? _ffiResult;
  String? _error;

  // Flutter-side frame timing, to show the UI thread is not blocked.
  final _uiFrames = <Duration>[];

  @override
  void initState() {
    super.initState();
    _sub = _renderer.stats.listen((s) => setState(() => _stats = s));
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _init();
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      _uiFrames.add(t.totalSpan);
    }
    if (_uiFrames.length > 120) {
      _uiFrames.removeRange(0, _uiFrames.length - 120);
    }
  }

  Future<void> _init() async {
    try {
      final id = await _renderer.createTexture(1080, 1920);
      _renderer.setLayers(_layers.round());
      _renderer.start();
      setState(() {
        _textureId = id;
        _running = true;
      });
    } catch (e) {
      setState(() => _error = '$e');
    }
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    _sub?.cancel();
    _renderer.dispose();
    _renderer.releaseTexture();
    super.dispose();
  }

  void _toggle() {
    setState(() => _running = !_running);
    _running ? _renderer.start() : _renderer.stop();
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    final uiMs = _uiFrames.isEmpty
        ? 0.0
        : _uiFrames.map((d) => d.inMicroseconds).reduce((a, b) => a + b) /
              _uiFrames.length /
              1000;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Text(
                    'SP-0',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: _teal,
                    ),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Flutter ↔ C++ · кадры в Texture',
                    style: TextStyle(color: _textSecondary),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 9 / 16,
                  child: Container(
                    color: Colors.black,
                    child: _error != null
                        ? Center(
                            child: Text(
                              _error!,
                              style: const TextStyle(color: Colors.redAccent),
                            ),
                          )
                        : _textureId == null
                        ? const Center(child: CircularProgressIndicator())
                        : Texture(textureId: _textureId!),
                  ),
                ),
              ),
            ),
            Container(
              color: _panel,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 16,
                    runSpacing: 4,
                    children: [
                      _metric(
                        'C++ fps',
                        s == null ? '—' : s.fps.toStringAsFixed(1),
                      ),
                      _metric(
                        'кадр CPU ср.',
                        s == null ? '—' : '${s.cpuAvgMs.toStringAsFixed(2)} мс',
                      ),
                      _metric(
                        'кадр CPU p95',
                        s == null ? '—' : '${s.cpuP95Ms.toStringAsFixed(2)} мс',
                      ),
                      _metric(
                        'пропуски vsync',
                        s == null ? '—' : '${s.missedVsync}',
                      ),
                      _metric(
                        'vsync',
                        s == null ? '—' : '${s.vsyncMs.toStringAsFixed(2)} мс',
                      ),
                      _metric(
                        'поверхность',
                        s == null ? '—' : '${s.width}×${s.height}',
                      ),
                      _metric(
                        'UI-кадр Flutter',
                        '${uiMs.toStringAsFixed(2)} мс',
                      ),
                      if (_ffiResult != null) _metric('FFI-вызов', _ffiResult!),
                    ],
                  ),
                  Row(
                    children: [
                      Text('Слоёв: ${_layers.round()}'),
                      Expanded(
                        child: Slider(
                          value: _layers,
                          min: 0,
                          max: 400,
                          divisions: 80,
                          onChanged: (v) {
                            setState(() => _layers = v);
                            _renderer.setLayers(v.round());
                          },
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      FilledButton(
                        onPressed: _textureId == null ? null : _toggle,
                        child: Text(_running ? 'Стоп' : 'Старт'),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton(
                        onPressed: () {
                          final ns = _renderer.benchmarkFfi();
                          setState(
                            () => _ffiResult = '${ns.toStringAsFixed(1)} нс',
                          );
                        },
                        child: const Text('Замер FFI (1 млн вызовов)'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metric(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 11, color: _textSecondary)),
      Text(
        value,
        style: const TextStyle(
          fontSize: 15,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    ],
  );
}
