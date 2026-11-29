import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:spatial_audio_flutter/spatial_audio_flutter.dart';

void main() {
  runApp(const SpatialAudioDemoApp());
}

class SpatialAudioDemoApp extends StatelessWidget {
  const SpatialAudioDemoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Spatial Audio 3D Stage',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0EA5E9),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const SoundStageScreen(),
    );
  }
}

class _StageNode {
  _StageNode({
    required this.id,
    required this.label,
    required this.color,
    required this.position,
  });

  final String id;
  final String label;
  final Color color;
  SpatialVector3 position;
  SpatialAudioSource? source;
  bool isPlaying = false;
}

class SoundStageScreen extends StatefulWidget {
  const SoundStageScreen({super.key});

  @override
  State<SoundStageScreen> createState() => _SoundStageScreenState();
}

class _SoundStageScreenState extends State<SoundStageScreen> {
  static const double _stageRadiusMeters = 4.0;

  final SpatialAudioEngine _engine = SpatialAudioEngine();
  final List<_StageNode> _nodes = <_StageNode>[
    _StageNode(
      id: 'chime',
      label: 'Chime',
      color: const Color(0xFF38BDF8),
      position: const SpatialVector3(0.0, 0.0, -1.8),
    ),
    _StageNode(
      id: 'pad',
      label: 'Warm Pad',
      color: const Color(0xFFF59E0B),
      position: const SpatialVector3(1.6, 0.0, 0.8),
    ),
  ];

  SpatialAudioCapabilities _capabilities = SpatialAudioCapabilities.unsupported;
  SpatialReverbConfig _reverb = const SpatialReverbConfig(
    enabled: true,
    preset: SpatialReverbPreset.mediumRoom,
    levelPercent: 25.0,
  );
  double _yawDeg = 0.0;
  double _pitchDeg = 0.0;
  double _rollDeg = 0.0;
  bool _orbitEnabled = false;
  SpatialOrbitController? _orbitController;
  Timer? _orbitUiSyncTimer;
  StreamSubscription<SpatialAudioEvent>? _eventSub;
  String? _activeDragNodeId;
  String _statusText = 'Initializing engine...';

  @override
  void initState() {
    super.initState();
    unawaited(_setupAudio());
  }

  Future<void> _setupAudio() async {
    _eventSub = _engine.eventStream.listen((event) {
      if (!mounted) {
        return;
      }
      if (event is SpatialRouteChangedEvent) {
        setState(() {
          _capabilities = event.capabilities;
        });
      } else if (event is SpatialAudioErrorEvent) {
        setState(() {
          _statusText = 'Audio error [${event.code}]: ${event.message}';
        });
      }
    });

    final ok = await _engine.initialize(
      config: SpatialAudioConfig(
        defaultRenderingAlgorithm: SpatialRenderingAlgorithm.hrtfHQ,
        reverb: _reverb,
      ),
    );
    await _engine.start();
    final caps = await _engine.getCapabilities();

    final chimeBytes = _buildToneWav(
      frequencyHz: 440.0,
      harmonicHz: 660.0,
      durationSec: 1.5,
      pulseHz: 2.0,
    );
    final padBytes = _buildToneWav(
      frequencyHz: 220.0,
      harmonicHz: 330.0,
      durationSec: 2.0,
      pulseHz: 0.5,
    );

    _nodes[0].source = await _engine.loadBytes(
      chimeBytes,
      id: _nodes[0].id,
      fileExtension: 'wav',
      position: _nodes[0].position,
      volume: 0.85,
      loop: true,
      spatialize: true,
    );
    _nodes[1].source = await _engine.loadBytes(
      padBytes,
      id: _nodes[1].id,
      fileExtension: 'wav',
      position: _nodes[1].position,
      volume: 0.65,
      loop: true,
      spatialize: true,
    );

    if (!mounted) {
      return;
    }
    setState(() {
      _capabilities = caps;
      _statusText =
          ok
              ? 'Ready — drag nodes or toggle Play / Orbit'
              : 'Running in UI preview mode (native engine unavailable)';
    });
  }

  @override
  void dispose() {
    _orbitUiSyncTimer?.cancel();
    _orbitController?.dispose();
    unawaited(_eventSub?.cancel());
    unawaited(_engine.dispose());
    super.dispose();
  }

  Future<void> _togglePlay(_StageNode node) async {
    final source = node.source;
    if (source == null) {
      return;
    }
    if (node.isPlaying) {
      await source.pause();
    } else {
      await source.play(loop: true);
    }
    if (mounted) {
      setState(() {
        node.isPlaying = !node.isPlaying;
      });
    }
  }

  void _toggleOrbit(bool enabled) {
    final primarySource = _nodes.first.source;
    if (primarySource == null) {
      return;
    }
    setState(() {
      _orbitEnabled = enabled;
    });
    if (enabled) {
      _orbitController?.dispose();
      final controller = SpatialOrbitController(
        source: primarySource,
        radiusMeters: 2.0,
        revolutionsPerMinute: 8.0,
        updateRateHz: 30,
      );
      controller.start();
      _orbitController = controller;
      _orbitUiSyncTimer?.cancel();
      _orbitUiSyncTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
        if (!mounted || !_orbitEnabled) {
          return;
        }
        setState(() {
          _nodes.first.position = primarySource.position;
        });
      });
    } else {
      _orbitUiSyncTimer?.cancel();
      _orbitUiSyncTimer = null;
      _orbitController?.stop();
    }
  }

  Future<void> _updateOrientation({
    double? yawDeg,
    double? pitchDeg,
    double? rollDeg,
  }) async {
    setState(() {
      _yawDeg = yawDeg ?? _yawDeg;
      _pitchDeg = pitchDeg ?? _pitchDeg;
      _rollDeg = rollDeg ?? _rollDeg;
    });
    await _engine.setListenerOrientation(
      yawDeg: _yawDeg,
      pitchDeg: _pitchDeg,
      rollDeg: _rollDeg,
    );
  }

  Future<void> _updateReverb(SpatialReverbConfig next) async {
    setState(() {
      _reverb = next;
    });
    await _engine.setReverb(next);
  }

  void _handlePanStart(DragStartDetails details, Size stageSize) {
    final tap = details.localPosition;
    String? nearestId;
    double bestDist = 42.0;
    for (final node in _nodes) {
      final offset = _metersToOffset(node.position, stageSize);
      final dist = (tap - offset).distance;
      if (dist < bestDist) {
        bestDist = dist;
        nearestId = node.id;
      }
    }
    if (nearestId == _nodes.first.id && _orbitEnabled) {
      _toggleOrbit(false);
    }
    _activeDragNodeId = nearestId;
  }

  void _handlePanUpdate(DragUpdateDetails details, Size stageSize) {
    final id = _activeDragNodeId;
    if (id == null) {
      return;
    }
    final node = _nodes.firstWhere((n) => n.id == id);
    final nextPos = _offsetToMeters(details.localPosition, stageSize);
    setState(() {
      node.position = nextPos;
    });
    unawaited(node.source?.setPosition(nextPos));
  }

  Offset _metersToOffset(SpatialVector3 pos, Size size) {
    final half = math.min(size.width, size.height) / 2.0 - 20.0;
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final dx = (pos.x / _stageRadiusMeters) * half;
    final dy = (pos.z / _stageRadiusMeters) * half;
    return Offset(center.dx + dx, center.dy + dy);
  }

  SpatialVector3 _offsetToMeters(Offset offset, Size size) {
    final half = math.min(size.width, size.height) / 2.0 - 20.0;
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final x = ((offset.dx - center.dx) / half) * _stageRadiusMeters;
    final z = ((offset.dy - center.dy) / half) * _stageRadiusMeters;
    final dist = math.sqrt(x * x + z * z);
    if (dist > _stageRadiusMeters) {
      final scale = _stageRadiusMeters / dist;
      return SpatialVector3(x * scale, 0.0, z * scale);
    }
    return SpatialVector3(x, 0.0, z);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('spatial_audio_flutter — 3D Stage')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _CapabilityChip(
                  icon: Icons.surround_sound,
                  label:
                      _capabilities.isSupported
                          ? 'AVAudioEngine Ready'
                          : 'Engine Standby',
                  active: _capabilities.isSupported,
                ),
                _CapabilityChip(
                  icon: Icons.headphones,
                  label: _capabilities.routeName,
                  active: _capabilities.isHeadphonesConnected,
                ),
                _CapabilityChip(
                  icon: Icons.spatial_audio_off,
                  label:
                      _capabilities.isSpatialAudioEnabled
                          ? 'Spatial Audio On'
                          : 'Software HRTF',
                  active: _capabilities.isSpatialAudioEnabled,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _statusText,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.white.withAlpha(180),
              ),
            ),
            const SizedBox(height: 12),
            AspectRatio(
              aspectRatio: 1.0,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final stageSize = Size(
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  return Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F172A),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFF38BDF8).withAlpha(64),
                      ),
                    ),
                    child: GestureDetector(
                      onPanStart: (d) => _handlePanStart(d, stageSize),
                      onPanUpdate: (d) => _handlePanUpdate(d, stageSize),
                      onPanEnd: (_) => _activeDragNodeId = null,
                      child: CustomPaint(
                        painter: _SoundStagePainter(
                          nodes: _nodes,
                          yawDeg: _yawDeg,
                          stageRadiusMeters: _stageRadiusMeters,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        const Text(
                          'Sources & Orbit',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Row(
                          children: <Widget>[
                            const Text('Orbit Chime'),
                            const SizedBox(width: 8),
                            Switch(
                              value: _orbitEnabled,
                              onChanged: _toggleOrbit,
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children:
                          _nodes.map((node) {
                            return FilledButton.tonalIcon(
                              onPressed: () => _togglePlay(node),
                              icon: Icon(
                                node.isPlaying ? Icons.pause : Icons.play_arrow,
                                color: node.color,
                              ),
                              label: Text(
                                '${node.label} (${node.position.x.toStringAsFixed(1)}, '
                                '${node.position.z.toStringAsFixed(1)}m)',
                              ),
                            );
                          }).toList(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        const Text(
                          'Listener Head Orientation',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextButton(
                          onPressed:
                              () => _updateOrientation(
                                yawDeg: 0.0,
                                pitchDeg: 0.0,
                                rollDeg: 0.0,
                              ),
                          child: const Text('Reset'),
                        ),
                      ],
                    ),
                    _AngleSlider(
                      label: 'Yaw (-Left / +Right)',
                      value: _yawDeg,
                      min: -180,
                      max: 180,
                      onChanged: (v) => _updateOrientation(yawDeg: v),
                    ),
                    _AngleSlider(
                      label: 'Pitch (-Down / +Up)',
                      value: _pitchDeg,
                      min: -90,
                      max: 90,
                      onChanged: (v) => _updateOrientation(pitchDeg: v),
                    ),
                    _AngleSlider(
                      label: 'Roll (-Left / +Right)',
                      value: _rollDeg,
                      min: -90,
                      max: 90,
                      onChanged: (v) => _updateOrientation(rollDeg: v),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        const Text(
                          'Environment Reverb',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Switch(
                          value: _reverb.enabled,
                          onChanged:
                              (enabled) => _updateReverb(
                                _reverb.copyWith(enabled: enabled),
                              ),
                        ),
                      ],
                    ),
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Reverb Preset',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<SpatialReverbPreset>(
                          value: _reverb.preset,
                          isDense: true,
                          isExpanded: true,
                          items:
                              SpatialReverbPreset.values
                                  .map(
                                    (preset) =>
                                        DropdownMenuItem<SpatialReverbPreset>(
                                          value: preset,
                                          child: Text(preset.name),
                                        ),
                                  )
                                  .toList(),
                          onChanged: (preset) {
                            if (preset != null) {
                              _updateReverb(_reverb.copyWith(preset: preset));
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _AngleSlider(
                      label: 'Reverb Level (%)',
                      value: _reverb.levelPercent,
                      min: 0,
                      max: 100,
                      unit: '%',
                      onChanged:
                          (v) =>
                              _updateReverb(_reverb.copyWith(levelPercent: v)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CapabilityChip extends StatelessWidget {
  const _CapabilityChip({
    required this.icon,
    required this.label,
    required this.active,
  });

  final IconData icon;
  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? const Color(0xFF38BDF8) : Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withAlpha(32),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withAlpha(110)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 12, color: color)),
        ],
      ),
    );
  }
}

class _AngleSlider extends StatelessWidget {
  const _AngleSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.unit = '°',
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(label, style: const TextStyle(fontSize: 12)),
            Text(
              '${value.toStringAsFixed(0)}$unit',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _SoundStagePainter extends CustomPainter {
  _SoundStagePainter({
    required this.nodes,
    required this.yawDeg,
    required this.stageRadiusMeters,
  });

  final List<_StageNode> nodes;
  final double yawDeg;
  final double stageRadiusMeters;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final radius = math.min(size.width, size.height) / 2.0 - 20.0;

    final gridPaint =
        Paint()
          ..color = Colors.white.withAlpha(24)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0;

    for (var i = 1; i <= 4; i++) {
      canvas.drawCircle(center, radius * (i / 4.0), gridPaint);
    }
    canvas.drawLine(
      Offset(center.dx - radius, center.dy),
      Offset(center.dx + radius, center.dy),
      gridPaint,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - radius),
      Offset(center.dx, center.dy + radius),
      gridPaint,
    );

    // Draw listener field-of-view cone rotated by yawDeg (-Left / +Right).
    final yawRad = yawDeg * math.pi / 180.0;
    final facingAngle = -math.pi / 2.0 + yawRad;
    const fov = math.pi / 3.0;
    final conePath =
        Path()
          ..moveTo(center.dx, center.dy)
          ..arcTo(
            Rect.fromCircle(center: center, radius: radius * 0.55),
            facingAngle - fov / 2.0,
            fov,
            false,
          )
          ..close();
    canvas.drawPath(
      conePath,
      Paint()..color = const Color(0xFF38BDF8).withAlpha(36),
    );

    // Draw listener head at origin.
    canvas.drawCircle(center, 14, Paint()..color = const Color(0xFFE2E8F0));
    final noseEnd = Offset(
      center.dx + math.cos(facingAngle) * 20,
      center.dy + math.sin(facingAngle) * 20,
    );
    canvas.drawLine(
      center,
      noseEnd,
      Paint()
        ..color = const Color(0xFF0EA5E9)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );

    // Draw sound source nodes.
    for (final node in nodes) {
      final pos = Offset(
        center.dx + (node.position.x / stageRadiusMeters) * radius,
        center.dy + (node.position.z / stageRadiusMeters) * radius,
      );
      if (node.isPlaying) {
        canvas.drawCircle(pos, 24, Paint()..color = node.color.withAlpha(48));
      }
      canvas.drawCircle(pos, 14, Paint()..color = node.color);
      final textPainter = TextPainter(
        text: TextSpan(
          text: node.label,
          style: const TextStyle(color: Colors.white, fontSize: 11),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      textPainter.paint(
        canvas,
        Offset(pos.dx - textPainter.width / 2.0, pos.dy + 18),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SoundStagePainter oldDelegate) => true;
}

/// Generates a minimal 16-bit PCM WAV byte buffer for the interactive demo.
Uint8List _buildToneWav({
  required double frequencyHz,
  required double harmonicHz,
  required double durationSec,
  required double pulseHz,
  int sampleRate = 22050,
}) {
  final sampleCount = (durationSec * sampleRate).round();
  final dataBytes = sampleCount * 2;
  final buffer = ByteData(44 + dataBytes);

  void writeAscii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      buffer.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  writeAscii(0, 'RIFF');
  buffer.setUint32(4, 36 + dataBytes, Endian.little);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  buffer.setUint32(16, 16, Endian.little);
  buffer.setUint16(20, 1, Endian.little); // PCM
  buffer.setUint16(22, 1, Endian.little); // Mono
  buffer.setUint32(24, sampleRate, Endian.little);
  buffer.setUint32(28, sampleRate * 2, Endian.little);
  buffer.setUint16(32, 2, Endian.little);
  buffer.setUint16(34, 16, Endian.little);
  writeAscii(36, 'data');
  buffer.setUint32(40, dataBytes, Endian.little);

  for (var i = 0; i < sampleCount; i++) {
    final t = i / sampleRate;
    final envelope = 0.5 + 0.5 * math.sin(2.0 * math.pi * pulseHz * t);
    final wave =
        0.65 * math.sin(2.0 * math.pi * frequencyHz * t) +
        0.35 * math.sin(2.0 * math.pi * harmonicHz * t);
    final sample = (wave * envelope * 0.4 * 32767).round().clamp(-32768, 32767);
    buffer.setInt16(44 + i * 2, sample, Endian.little);
  }

  return buffer.buffer.asUint8List();
}
