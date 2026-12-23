import 'package:flutter/material.dart';
import '../../core/editor/editor_controller.dart';
import '../../core/models/nbs_models.dart';
import '../theme/nbs_theme.dart';

/// Horizontal scrollable instrument palette (20 vanilla NBS v6 + custom instruments).
class InstrumentBar extends StatelessWidget {
  final EditorController controller;
  final void Function(NbsInstrument inst) onPreviewInstrument;
  final VoidCallback onManageCustomInstruments;

  const InstrumentBar({
    super.key,
    required this.controller,
    required this.onPreviewInstrument,
    required this.onManageCustomInstruments,
  });

  @override
  Widget build(BuildContext context) {
    final instruments = controller.song.allInstruments;
    final selectedId = controller.selectedInstrument;

    return Container(
      height: 44,
      decoration: const BoxDecoration(
        color: NbsTheme.surface,
        border: Border(
          top: BorderSide(color: NbsTheme.border, width: 1),
          bottom: BorderSide(color: NbsTheme.border, width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              itemCount: instruments.length,
              itemBuilder: (context, idx) {
                final inst = instruments[idx];
                final selected = inst.id == selectedId;
                return Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: GestureDetector(
                    onTap: () {
                      controller.setSelectedInstrument(inst.id);
                      onPreviewInstrument(inst);
                    },
                    onLongPress: () => onPreviewInstrument(inst),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: selected ? inst.color.withOpacity(0.28) : NbsTheme.surfaceAlt,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: selected ? inst.color : NbsTheme.border,
                          width: selected ? 1.6 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: inst.color,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                inst.shortLabel,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: selected ? Colors.white : Colors.white70,
                                  height: 1.0,
                                ),
                              ),
                              Text(
                                inst.zhName.isNotEmpty ? inst.zhName : inst.name,
                                style: TextStyle(
                                  fontSize: 9,
                                  color: selected ? Colors.white : Colors.white54,
                                  height: 1.1,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            width: 1,
            color: NbsTheme.border,
          ),
          IconButton(
            tooltip: '自定义乐器 / 音色管理',
            icon: const Icon(Icons.library_music, size: 19, color: NbsTheme.accent),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            constraints: const BoxConstraints(minWidth: 38),
            onPressed: onManageCustomInstruments,
          ),
        ],
      ),
    );
  }
}
