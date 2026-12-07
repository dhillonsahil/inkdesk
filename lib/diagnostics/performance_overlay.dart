import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inkdesk/app/di.dart';
import 'package:inkdesk/diagnostics/input_diagnostics.dart';
import 'package:inkdesk/pdf/services/pdfrx_render_service.dart';
import 'package:material_ui/material_ui.dart';

/// Live non-intrusive diagnostic HUD displaying pointer sample rate, pressure,
/// tilt, active stroke points, PDFium cache footprint, and rolling frame rate.
class WorkspaceDiagnosticsHud extends ConsumerStatefulWidget {
  /// Creates a [WorkspaceDiagnosticsHud].
  const WorkspaceDiagnosticsHud({super.key});

  @override
  ConsumerState<WorkspaceDiagnosticsHud> createState() =>
      _WorkspaceDiagnosticsHudState();
}

class _WorkspaceDiagnosticsHudState
    extends ConsumerState<WorkspaceDiagnosticsHud> {
  double _avgFrameMs = 0;
  int _fps = 0;

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }

  void _onTimings(List<FrameTiming> timings) {
    if (!mounted || timings.isEmpty) {
      return;
    }
    var totalUs = 0;
    for (final timing in timings) {
      totalUs += timing.totalSpan.inMicroseconds;
    }
    final avgMs = (totalUs / timings.length) / 1000.0;
    final fps = avgMs > 0.1 ? (1000.0 / avgMs).round().clamp(1, 240) : 60;
    if ((avgMs - _avgFrameMs).abs() >= 0.5 || fps != _fps) {
      setState(() {
        _avgFrameMs = avgMs;
        _fps = fps;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(inputDiagnosticsProvider);
    final pdfService = ref.watch(pdfRenderServiceProvider);
    String? cacheLine;
    if (pdfService is PdfrxRenderService) {
      final cache = pdfService.cache;
      final mb = (cache.currentBytes / (1024 * 1024)).toStringAsFixed(1);
      cacheLine = 'PDF Cache: ${cache.entryCount} pages ($mb MiB)';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xCC0F172A),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0x4494A3B8)),
      ),
      child: DefaultTextStyle(
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Adapter: ${snapshot.adapterName}'),
            Text(
              'Input: ${snapshot.pointerKind.name} • ${snapshot.eventsPerSecond} Hz',
            ),
            Text(
              'Pressure: ${snapshot.pressure.toStringAsFixed(3)} '
              '(${snapshot.hasNativePressure ? "native" : "fallback"})',
            ),
            Text(
              'Tilt: (${snapshot.tiltX.toStringAsFixed(2)}, '
              '${snapshot.tiltY.toStringAsFixed(2)}) • '
              'Pts: ${snapshot.activeStrokePoints}',
            ),
            if (_fps > 0)
              Text(
                'Frame: ${_avgFrameMs.toStringAsFixed(1)} ms (~$_fps FPS)',
              ),
            if (cacheLine != null) Text(cacheLine),
          ],
        ),
      ),
    );
  }
}
