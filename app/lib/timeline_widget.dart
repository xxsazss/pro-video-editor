import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'project_controller.dart';

const double kTimelineLeftPad = 34;

class ProjectTimeline extends StatefulWidget {
  const ProjectTimeline({
    super.key,
    required this.project,
    required this.playheadSec,
    this.selectedClipId,
    this.onSeek,
    this.onSelectClip,
    this.onTrim,
  });

  final DartProject project;
  final double playheadSec;
  final String? selectedClipId;
  final ValueChanged<double>? onSeek;
  final ValueChanged<String>? onSelectClip;
  final void Function(
      String clipId, double newIn, double newOut, double newStart)? onTrim;

  @override
  State<ProjectTimeline> createState() => _ProjectTimelineState();
}

class _ProjectTimelineState extends State<ProjectTimeline> {
  String? _dragClipId;
  bool _draggingHead = false;
  double _dragTotalDx = 0.0;
  double _grabIn = 0.0;
  double _grabOut = 0.0;
  double _grabStart = 0.0;
  double _previewIn = 0.0;
  double _previewOut = 0.0;
  double _previewStart = 0.0;

  double get _duration {
    double value = widget.project.durationSec;
    if (widget.playheadSec > value) value = widget.playheadSec;
    if (value <= 0) value = 1.0;
    return value;
  }

  ({double start, double inSec, double outSec}) _displayRange(DartClip clip) {
    if (_dragClipId == clip.id) {
      return (start: _previewStart, inSec: _previewIn, outSec: _previewOut);
    }
    return (start: clip.startSec, inSec: clip.inSec, outSec: clip.outSec);
  }

  double _displayDuration(
      DartClip clip, ({double start, double inSec, double outSec}) range) {
    final double src = math.max(0.0, range.outSec - range.inSec);
    final double speed = clip.speed.abs() < 1e-9 ? 1.0 : clip.speed.abs();
    return src / speed;
  }

  void _beginDrag(DartClip clip, bool head) {
    _dragClipId = clip.id;
    _draggingHead = head;
    _dragTotalDx = 0.0;
    _grabIn = clip.inSec;
    _grabOut = clip.outSec;
    _grabStart = clip.startSec;
    _previewIn = clip.inSec;
    _previewOut = clip.outSec;
    _previewStart = clip.startSec;
  }

  void _updateDrag(DartClip clip, double deltaDx, double pxPerSec) {
    _dragTotalDx += deltaDx;
    final double speed = clip.speed.abs() < 1e-9 ? 1.0 : clip.speed.abs();
    final double deltaSec = _dragTotalDx / pxPerSec;
    if (_draggingHead) {
      double newIn = _grabIn + deltaSec * speed;
      if (newIn < 0) newIn = 0;
      final double maxIn = _grabOut - 0.1;
      if (newIn > maxIn) newIn = maxIn;
      _previewIn = newIn;
      _previewStart = _grabStart + (newIn - _grabIn) / speed;
      if (_previewStart < 0) _previewStart = 0;
    } else {
      double newOut = _grabOut + deltaSec * speed;
      final double minOut = _grabIn + 0.1;
      if (newOut < minOut) newOut = minOut;
      _previewOut = newOut;
    }
    setState(() {});
  }

  void _endDrag(String clipId) {
    final double newIn = _previewIn;
    final double newOut = _previewOut;
    final double newStart = _previewStart;
    setState(() {
      _dragClipId = null;
    });
    widget.onTrim?.call(clipId, newIn, newOut, newStart);
  }

  Color _colorForKind(String kind) {
    switch (kind) {
      case 'Audio':
        return const Color(0xFFB7791F);
      case 'Text':
        return const Color(0xFF2E7D6B);
      case 'Sticker':
        return const Color(0xFF8E5EA2);
      default:
        return const Color(0xFF6C63FF);
    }
  }

  String _labelFor(DartClip clip) {
    final String base = clip.sourcePath.split('/').last;
    return base.isEmpty ? clip.id : base;
  }

  @override
  Widget build(BuildContext context) {
    final DartProject project = widget.project;
    final int trackCount = math.max(1, project.tracks.length);
    final double height = 16.0 + trackCount * 27.0 + 8.0;
    return Container(
      height: height,
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF12141B),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white12),
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double trackW =
              math.max(1.0, constraints.maxWidth - kTimelineLeftPad - 6);
          final double duration = _duration;
          final double pxPerSec = trackW / duration;
          double secAt(double dx) {
            final double frac =
                ((dx - kTimelineLeftPad) / trackW).clamp(0.0, 1.0).toDouble();
            return frac * duration;
          }

          final List<Widget> children = <Widget>[];

          for (int ti = 0; ti < project.tracks.length; ti++) {
            final double rowTop = 14.0 + ti * 27.0;
            children.add(
              Positioned(
                left: 0,
                top: rowTop + 4,
                width: kTimelineLeftPad,
                child: Text(
                  project.tracks[ti].kind,
                  style: const TextStyle(fontSize: 9, color: Colors.white70),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            );
            children.add(
              Positioned(
                left: kTimelineLeftPad,
                top: rowTop,
                right: 6,
                height: 24,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            );
          }

          for (final DartMarker marker in project.markers) {
            final double x = kTimelineLeftPad +
                (marker.timeSec / duration).clamp(0.0, 1.0).toDouble() * trackW;
            children.add(
              Positioned(
                left: x - 4,
                top: 1,
                child: Transform.rotate(
                  angle: 0.7853981633974483,
                  child: Container(
                    width: 8,
                    height: 8,
                    color: Colors.amberAccent,
                  ),
                ),
              ),
            );
          }

          for (int ti = 0; ti < project.tracks.length; ti++) {
            final DartTrack track = project.tracks[ti];
            final double rowTop = 14.0 + ti * 27.0;
            for (final DartClip clip in track.clips) {
              final ({double start, double inSec, double outSec}) range =
                  _displayRange(clip);
              final double clipDuration = _displayDuration(clip, range);
              final double left = kTimelineLeftPad + range.start * pxPerSec;
              final double width = math.max(20.0, clipDuration * pxPerSec);
              final bool selected = widget.selectedClipId == clip.id;
              children.add(
                Positioned(
                  left: left,
                  top: rowTop + 1,
                  width: width,
                  height: 22,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (TapUpDetails details) {
                      widget.onSelectClip?.call(clip.id);
                      widget.onSeek?.call(
                          range.start + details.localPosition.dx / pxPerSec);
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: _colorForKind(track.kind),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: selected ? Colors.white : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          _buildHandle(clip, true, pxPerSec),
                          Expanded(
                            child: Text(
                              _labelFor(clip),
                              style: const TextStyle(
                                  fontSize: 9, color: Colors.white),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                          _buildHandle(clip, false, pxPerSec),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }
          }

          final double playheadX = kTimelineLeftPad +
              (widget.playheadSec / duration).clamp(0.0, 1.0).toDouble() *
                  trackW;
          children.add(
            Positioned(
              left: playheadX,
              top: 0,
              bottom: 0,
              child: Container(width: 2, color: Colors.redAccent),
            ),
          );

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (TapUpDetails details) {
              widget.onSeek?.call(secAt(details.localPosition.dx));
            },
            onHorizontalDragUpdate: (DragUpdateDetails details) {
              widget.onSeek?.call(secAt(details.localPosition.dx));
            },
            child: Stack(children: children),
          );
        },
      ),
    );
  }

  Widget _buildHandle(DartClip clip, bool head, double pxPerSec) {
    return Semantics(
      container: true,
      button: true,
      label: head ? 'Trim head' : 'Trim tail',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (DragStartDetails details) {
          _beginDrag(clip, head);
        },
        onHorizontalDragUpdate: (DragUpdateDetails details) {
          _updateDrag(clip, details.delta.dx, pxPerSec);
        },
        onHorizontalDragEnd: (DragEndDetails details) {
          _endDrag(clip.id);
        },
        child: SizedBox(
          width: 12,
          height: 22,
          child: Center(
            child: Container(
              width: 3,
              height: 12,
              decoration: BoxDecoration(
                color: Colors.white70,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
