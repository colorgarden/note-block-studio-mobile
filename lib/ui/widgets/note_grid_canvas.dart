import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/editor/editor_controller.dart';
import '../../core/models/nbs_models.dart';
import '../theme/nbs_theme.dart';

/// 60fps Viewport-Culled Note Block Studio Grid + Measure Ruler.
/// Efficiently renders even massive Black MIDI projects (240+ layers, 13,000+ ticks) smoothly on mobile.
class NoteGridCanvas extends StatefulWidget {
  final EditorController controller;
  final ScrollController verticalController;
  final ScrollController horizontalController;
  final double rulerHeight;
  final void Function(int tick, int layer) onNotePlacedPreview;
  final void Function(int tick, int layer) onOpenNoteInspector;
  final void Function(double tick) onSeek;

  const NoteGridCanvas({
    super.key,
    required this.controller,
    required this.verticalController,
    required this.horizontalController,
    required this.rulerHeight,
    required this.onNotePlacedPreview,
    required this.onOpenNoteInspector,
    required this.onSeek,
  });

  @override
  State<NoteGridCanvas> createState() => _NoteGridCanvasState();
}

class _NoteGridCanvasState extends State<NoteGridCanvas> {
  // Box selection drag state
  Offset? _selectStartLocal;
  Offset? _selectCurrentLocal;

  // Hand panning state
  Offset? _panLastGlobal;

  double get _scrollX =>
      widget.horizontalController.hasClients ? widget.horizontalController.offset : 0.0;
  double get _scrollY =>
      widget.verticalController.hasClients ? widget.verticalController.offset : 0.0;

  @override
  void initState() {
    super.initState();
    widget.horizontalController.addListener(_onScrollChanged);
    widget.verticalController.addListener(_onScrollChanged);
  }

  @override
  void dispose() {
    widget.horizontalController.removeListener(_onScrollChanged);
    widget.verticalController.removeListener(_onScrollChanged);
    super.dispose();
  }

  void _onScrollChanged() {
    if (mounted) setState(() {});
  }

  ({int tick, int layer}) _localToCell(Offset local) {
    final tick = ((local.dx + _scrollX) / widget.controller.cellWidth).floor();
    final layer = ((local.dy + _scrollY) / widget.controller.cellHeight).floor();
    return (tick: math.max(0, tick), layer: math.max(0, layer));
  }

  void _handleGridTap(Offset local) {
    final cell = _localToCell(local);
    final ctrl = widget.controller;
    final existing = ctrl.song.getNote(cell.tick, cell.layer);

    switch (ctrl.tool) {
      case EditorTool.pencil:
        if (existing != null) {
          ctrl.selectSingleNote(cell.tick, cell.layer);
          widget.onNotePlacedPreview(cell.tick, cell.layer);
        } else {
          ctrl.placeOrToggleNote(cell.tick, cell.layer);
          widget.onNotePlacedPreview(cell.tick, cell.layer);
        }
        break;
      case EditorTool.eraser:
        ctrl.eraseNote(cell.tick, cell.layer);
        break;
      case EditorTool.select:
        ctrl.selectSingleNote(cell.tick, cell.layer, additive: true);
        break;
      case EditorTool.hand:
        if (existing != null) {
          ctrl.selectSingleNote(cell.tick, cell.layer);
        }
        break;
    }
  }

  void _handleGridLongPress(Offset local) {
    final cell = _localToCell(local);
    final ctrl = widget.controller;
    final existing = ctrl.song.getNote(cell.tick, cell.layer);
    if (existing != null) {
      ctrl.selectSingleNote(cell.tick, cell.layer);
      widget.onOpenNoteInspector(cell.tick, cell.layer);
    } else if (ctrl.hasClipboard) {
      ctrl.pasteAt(cell.tick, cell.layer);
    }
  }

  void _handlePanStart(DragStartDetails details) {
    final tool = widget.controller.tool;
    if (tool == EditorTool.select) {
      setState(() {
        _selectStartLocal = details.localPosition;
        _selectCurrentLocal = details.localPosition;
      });
    } else if (tool == EditorTool.eraser) {
      final cell = _localToCell(details.localPosition);
      widget.controller.eraseNote(cell.tick, cell.layer);
    } else if (tool == EditorTool.hand || tool == EditorTool.pencil) {
      _panLastGlobal = details.globalPosition;
    }
  }

  void _handlePanUpdate(DragUpdateDetails details) {
    final tool = widget.controller.tool;
    if (tool == EditorTool.select && _selectStartLocal != null) {
      setState(() => _selectCurrentLocal = details.localPosition);
    } else if (tool == EditorTool.eraser) {
      final cell = _localToCell(details.localPosition);
      widget.controller.eraseNote(cell.tick, cell.layer);
    } else if ((tool == EditorTool.hand || tool == EditorTool.pencil) && _panLastGlobal != null) {
      final delta = details.globalPosition - _panLastGlobal!;
      _panLastGlobal = details.globalPosition;
      if (widget.horizontalController.hasClients) {
        final nx = (widget.horizontalController.offset - delta.dx)
            .clamp(0.0, widget.horizontalController.position.maxScrollExtent);
        widget.horizontalController.jumpTo(nx);
      }
      if (widget.verticalController.hasClients) {
        final ny = (widget.verticalController.offset - delta.dy)
            .clamp(0.0, widget.verticalController.position.maxScrollExtent);
        widget.verticalController.jumpTo(ny);
      }
    }
  }

  void _handlePanEnd(DragEndDetails details) {
    if (widget.controller.tool == EditorTool.select &&
        _selectStartLocal != null &&
        _selectCurrentLocal != null) {
      final a = _localToCell(_selectStartLocal!);
      final b = _localToCell(_selectCurrentLocal!);
      widget.controller.selectRect(a.tick, a.layer, b.tick, b.layer);
    }
    setState(() {
      _selectStartLocal = null;
      _selectCurrentLocal = null;
      _panLastGlobal = null;
    });
  }

  void _handleRulerScrub(Offset local) {
    final tick = ((local.dx + _scrollX) / widget.controller.cellWidth).clamp(0.0, 99999.0);
    widget.onSeek(tick);
  }

  @override
  Widget build(BuildContext context) {
    final song = widget.controller.song;
    final totalTicks = math.max(song.songLength + 64, 160);
    final totalWidth = totalTicks * widget.controller.cellWidth;
    final totalHeight = math.max(1, song.layers.length) * widget.controller.cellHeight;

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportW = constraints.maxWidth;
        final viewportH = math.max(1.0, constraints.maxHeight - widget.rulerHeight);

        // Build selection box in viewport coordinates
        Rect? dragRect;
        if (_selectStartLocal != null && _selectCurrentLocal != null) {
          dragRect = Rect.fromPoints(_selectStartLocal!, _selectCurrentLocal!);
        }

        return Column(
          children: [
            // Top Measure & Tick Ruler (draggable playhead + double-tap marker)
            GestureDetector(
              onTapDown: (d) => _handleRulerScrub(d.localPosition),
              onHorizontalDragUpdate: (d) => _handleRulerScrub(d.localPosition),
              onLongPressStart: (d) {
                final tick = ((d.localPosition.dx + _scrollX) / widget.controller.cellWidth).floor();
                widget.controller.toggleMarker(math.max(0, tick));
              },
              child: SizedBox(
                width: viewportW,
                height: widget.rulerHeight,
                child: CustomPaint(
                  painter: _RulerPainter(
                    controller: widget.controller,
                    scrollX: _scrollX,
                  ),
                ),
              ),
            ),
            // Main Note Grid Viewport
            Expanded(
              child: Stack(
                children: [
                  // Hidden scroll physics drivers (so synchronized ScrollControllers & scrollbars work natively)
                  Positioned.fill(
                    child: SingleChildScrollView(
                      controller: widget.horizontalController,
                      scrollDirection: Axis.horizontal,
                      physics: const NeverScrollableScrollPhysics(),
                      child: SizedBox(width: math.max(totalWidth, viewportW + 1), height: 1),
                    ),
                  ),
                  // Custom-painted viewport-culled grid
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => _handleGridTap(d.localPosition),
                      onLongPressStart: (d) => _handleGridLongPress(d.localPosition),
                      onPanStart: _handlePanStart,
                      onPanUpdate: _handlePanUpdate,
                      onPanEnd: _handlePanEnd,
                      child: CustomPaint(
                        size: Size(viewportW, viewportH),
                        painter: _GridPainter(
                          controller: widget.controller,
                          scrollX: _scrollX,
                          scrollY: _scrollY,
                          selectionDragRect: dragRect,
                        ),
                      ),
                    ),
                  ),
                  // Horizontal mini scrollbar at bottom of grid
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 6,
                    child: _MiniScrollbar(
                      offset: _scrollX,
                      viewport: viewportW,
                      total: math.max(totalWidth, viewportW),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MiniScrollbar extends StatelessWidget {
  final double offset;
  final double viewport;
  final double total;

  const _MiniScrollbar({required this.offset, required this.viewport, required this.total});

  @override
  Widget build(BuildContext context) {
    if (total <= viewport) return const SizedBox.shrink();
    final fracStart = (offset / total).clamp(0.0, 1.0);
    final fracLen = (viewport / total).clamp(0.04, 1.0);
    return LayoutBuilder(
      builder: (context, c) {
        return Container(
          color: Colors.black38,
          child: Stack(
            children: [
              Positioned(
                left: fracStart * c.maxWidth,
                width: math.max(24.0, fracLen * c.maxWidth),
                top: 1,
                bottom: 1,
                child: Container(
                  decoration: BoxDecoration(
                    color: NbsTheme.accent.withOpacity(0.7),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RulerPainter extends CustomPainter {
  final EditorController controller;
  final double scrollX;

  _RulerPainter({required this.controller, required this.scrollX});

  @override
  void paint(Canvas canvas, Size size) {
    final song = controller.song;
    final cw = controller.cellWidth;
    final ticksPerMeasure = song.timeSignature * 4;

    canvas.drawRect(Offset.zero & size, Paint()..color = NbsTheme.surfaceAlt);
    canvas.drawLine(
      Offset(0, size.height - 0.5),
      Offset(size.width, size.height - 0.5),
      Paint()..color = NbsTheme.border,
    );

    final startTick = math.max(0, (scrollX / cw).floor() - 1);
    final endTick = ((scrollX + size.width) / cw).ceil() + 1;

    final tickPaint = Paint()..color = NbsTheme.border;
    final measurePaint = Paint()
      ..color = Colors.white54
      ..strokeWidth = 1.2;

    for (int t = startTick; t <= endTick; t++) {
      final x = t * cw - scrollX;
      final isMeasure = t % ticksPerMeasure == 0;
      final isBeat = t % 4 == 0;

      if (isMeasure) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), measurePaint);
        final measureNum = (t ~/ ticksPerMeasure) + 1;
        final tp = TextPainter(
          text: TextSpan(
            text: '$measureNum',
            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(x + 3, 2));
      } else if (isBeat && cw >= 18) {
        canvas.drawLine(Offset(x, size.height * 0.55), Offset(x, size.height), tickPaint);
      }

      // Loop start indicator
      if (song.loop && t == song.loopStartTick) {
        canvas.drawRect(
          Rect.fromLTWH(x, size.height - 8, 8, 8),
          Paint()..color = NbsTheme.accentGreen,
        );
      }

      // Custom section marker
      if (song.markers.containsKey(t)) {
        canvas.drawCircle(Offset(x + 4, size.height - 6), 4, Paint()..color = const Color(0xFFFF7043));
      }
    }

    // Playhead triangle
    final px = controller.currentTick * cw - scrollX;
    if (px >= -10 && px <= size.width + 10) {
      final path = Path()
        ..moveTo(px - 6, size.height - 10)
        ..lineTo(px + 6, size.height - 10)
        ..lineTo(px, size.height)
        ..close();
      canvas.drawPath(path, Paint()..color = NbsTheme.playhead);
    }
  }

  @override
  bool shouldRepaint(covariant _RulerPainter old) => true;
}

class _GridPainter extends CustomPainter {
  final EditorController controller;
  final double scrollX;
  final double scrollY;
  final Rect? selectionDragRect;

  _GridPainter({
    required this.controller,
    required this.scrollX,
    required this.scrollY,
    this.selectionDragRect,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final song = controller.song;
    final cw = controller.cellWidth;
    final ch = controller.cellHeight;
    final ticksPerMeasure = song.timeSignature * 4;

    // Background fill
    canvas.drawRect(Offset.zero & size, Paint()..color = NbsTheme.bgDark);

    final startTick = math.max(0, (scrollX / cw).floor());
    final endTick = ((scrollX + size.width) / cw).ceil() + 1;
    final startLayer = math.max(0, (scrollY / ch).floor());
    final endLayer = math.min(song.layers.length - 1, ((scrollY + size.height) / ch).ceil() + 1);

    // Alternating measure shading
    final measureShade = Paint()..color = const Color(0xFF1D212B);
    final firstMeasure = startTick ~/ ticksPerMeasure;
    final lastMeasure = endTick ~/ ticksPerMeasure;
    for (int m = firstMeasure; m <= lastMeasure; m++) {
      if (m.isOdd) {
        final mx = m * ticksPerMeasure * cw - scrollX;
        canvas.drawRect(
          Rect.fromLTWH(mx, 0, ticksPerMeasure * cw, size.height),
          measureShade,
        );
      }
    }

    // Horizontal layer lines & muted shading
    final rowLine = Paint()
      ..color = NbsTheme.border.withOpacity(0.45)
      ..strokeWidth = 0.7;
    final mutedRow = Paint()..color = Colors.black.withOpacity(0.28);

    for (int l = startLayer; l <= endLayer; l++) {
      final y = l * ch - scrollY;
      if (!song.isLayerAudible(l)) {
        canvas.drawRect(Rect.fromLTWH(0, y, size.width, ch), mutedRow);
      }
      canvas.drawLine(Offset(0, y + ch), Offset(size.width, y + ch), rowLine);
    }

    // Vertical tick & measure lines
    final tickLine = Paint()
      ..color = NbsTheme.border.withOpacity(0.35)
      ..strokeWidth = 0.6;
    final beatLine = Paint()
      ..color = NbsTheme.border.withOpacity(0.75)
      ..strokeWidth = 0.9;
    final measureLine = Paint()
      ..color = Colors.white24
      ..strokeWidth = 1.2;

    for (int t = startTick; t <= endTick; t++) {
      final x = t * cw - scrollX;
      if (t % ticksPerMeasure == 0) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), measureLine);
      } else if (t % 4 == 0) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), beatLine);
      } else if (cw >= 18) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), tickLine);
      }
    }

    // Render only VISIBLE notes (fast O(visible_cells) for Black MIDI!)
    final selectedSet = controller.selection;
    final activeCoord = controller.activeNoteCoord;
    final showLabels = controller.showNoteLabels && cw >= 22 && ch >= 20;
    final warnOor = controller.highlightOutOfRange;

    final notePaint = Paint();
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    for (int t = startTick; t <= endTick; t++) {
      final col = song.columns[t];
      if (col == null || col.isEmpty) continue;
      final x = t * cw - scrollX;

      for (final entry in col.entries) {
        final l = entry.key;
        if (l < startLayer || l > endLayer) continue;
        final note = entry.value;
        final y = l * ch - scrollY;

        final inst = song.getInstrument(note.instrument);
        final rect = Rect.fromLTWH(x + 1.5, y + 1.5, cw - 3.0, ch - 3.0);
        final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(4));

        // Base note block color scaled slightly by velocity
        final velAlpha = (0.45 + 0.55 * (note.velocity / 100.0)).clamp(0.35, 1.0);
        notePaint.color = inst.color.withOpacity(velAlpha);
        canvas.drawRRect(rrect, notePaint);

        // Velocity mini-bar on left edge
        if (note.velocity < 100) {
          final vBarH = rect.height * (note.velocity / 100.0);
          canvas.drawRect(
            Rect.fromLTWH(rect.left, rect.bottom - vBarH, 2.5, vBarH),
            Paint()..color = Colors.white70,
          );
        }

        // Stereo panning dot on top edge if non-center
        if (note.panning != 100) {
          final panX = rect.left + (note.panning / 200.0) * rect.width;
          canvas.drawCircle(Offset(panX, rect.top + 2.5), 2.0, Paint()..color = Colors.white);
        }

        // Fine pitch badge dot in bottom-right if detuned
        if (note.pitch != 0) {
          canvas.drawCircle(
            Offset(rect.right - 3, rect.bottom - 3),
            2.2,
            Paint()..color = const Color(0xFFFFEA00),
          );
        }

        // Border: selection > active > out-of-range warning
        final coord = NoteCoord(t, l);
        final isSel = selectedSet.contains(coord);
        final isAct = activeCoord == coord;
        if (isAct) {
          borderPaint
            ..color = Colors.white
            ..strokeWidth = 2.0;
          canvas.drawRRect(rrect, borderPaint);
        } else if (isSel) {
          borderPaint
            ..color = NbsTheme.selectionStroke
            ..strokeWidth = 1.8;
          canvas.drawRRect(rrect, borderPaint);
        } else if (warnOor && !note.isInMinecraftRange) {
          borderPaint
            ..color = NbsTheme.outOfRangeRed
            ..strokeWidth = 1.4;
          canvas.drawRRect(rrect, borderPaint);
        }

        // Pitch label inside note block
        if (showLabels) {
          final textColor = inst.color.computeLuminance() > 0.52 ? Colors.black87 : Colors.white;
          final tp = TextPainter(
            text: TextSpan(
              text: NbsNote.keyToName(note.key),
              style: TextStyle(
                color: textColor,
                fontSize: (ch * 0.34).clamp(8.0, 11.5),
                fontWeight: FontWeight.bold,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(
            canvas,
            Offset(rect.left + (rect.width - tp.width) / 2, rect.top + (rect.height - tp.height) / 2),
          );
        }
      }
    }

    // Playhead vertical line
    final px = controller.currentTick * cw - scrollX;
    if (px >= -2 && px <= size.width + 2) {
      canvas.drawLine(
        Offset(px, 0),
        Offset(px, size.height),
        Paint()
          ..color = NbsTheme.playhead
          ..strokeWidth = 2.0,
      );
    }

    // Active drag box-selection marquee
    if (selectionDragRect != null) {
      canvas.drawRect(selectionDragRect!, Paint()..color = NbsTheme.selectionFill);
      canvas.drawRect(
        selectionDragRect!,
        Paint()
          ..color = NbsTheme.selectionStroke
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => true;
}
