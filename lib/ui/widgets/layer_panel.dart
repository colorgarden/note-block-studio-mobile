import 'package:flutter/material.dart';
import '../../core/editor/editor_controller.dart';
import '../theme/nbs_theme.dart';

/// Left-side Layer Panel synchronized vertically with the Note Grid.
class LayerPanel extends StatelessWidget {
  final EditorController controller;
  final ScrollController verticalController;
  final double rulerHeight;
  final void Function(int layerIndex) onEditLayer;

  const LayerPanel({
    super.key,
    required this.controller,
    required this.verticalController,
    required this.rulerHeight,
    required this.onEditLayer,
  });

  @override
  Widget build(BuildContext context) {
    final layers = controller.song.layers;
    final rowH = controller.cellHeight;

    return Container(
      width: 126,
      decoration: const BoxDecoration(
        color: NbsTheme.surface,
        border: Border(right: BorderSide(color: NbsTheme.border, width: 1)),
      ),
      child: Column(
        children: [
          // Header aligned with ruler
          Container(
            height: rulerHeight,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: const BoxDecoration(
              color: NbsTheme.surfaceAlt,
              border: Border(bottom: BorderSide(color: NbsTheme.border)),
            ),
            child: Row(
              children: [
                Text(
                  '音层 (${layers.length})',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white70),
                ),
                const Spacer(),
                InkWell(
                  onTap: () => controller.addLayer(),
                  borderRadius: BorderRadius.circular(4),
                  child: const Padding(
                    padding: EdgeInsets.all(2),
                    child: Icon(Icons.add, size: 16, color: NbsTheme.accent),
                  ),
                ),
              ],
            ),
          ),
          // Synchronized Layer list
          Expanded(
            child: ListView.builder(
              controller: verticalController,
              itemExtent: rowH,
              itemCount: layers.length,
              itemBuilder: (context, i) {
                final l = layers[i];
                final audible = controller.song.isLayerAudible(i);
                return Container(
                  height: rowH,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: i.isEven ? NbsTheme.surface : NbsTheme.bgDark.withOpacity(0.7),
                    border: const Border(
                      bottom: BorderSide(color: NbsTheme.border, width: 0.6),
                    ),
                  ),
                  child: Row(
                    children: [
                      // Layer index + name (tap to open full layer editor)
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onEditLayer(i),
                          onLongPress: () => controller.selectLayer(i),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l.name.isEmpty ? 'Layer ${i + 1}' : l.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: audible ? Colors.white : Colors.white38,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              // Mini volume & stereo indicator bar
                              Row(
                                children: [
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(1),
                                      child: LinearProgressIndicator(
                                        value: l.volume / 100.0,
                                        minHeight: 2.5,
                                        backgroundColor: NbsTheme.border,
                                        valueColor: AlwaysStoppedAnimation(
                                          audible ? NbsTheme.accentGreen : Colors.grey,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    l.stereo == 100
                                        ? 'C'
                                        : (l.stereo < 100 ? 'L${100 - l.stereo}' : 'R${l.stereo - 100}'),
                                    style: const TextStyle(fontSize: 8, color: Colors.white54),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Mute button
                      _SmallToggle(
                        label: 'M',
                        active: l.isMuted,
                        activeColor: const Color(0xFFE53935),
                        onTap: () => controller.updateLayer(i, lock: l.isMuted ? 0 : 1),
                      ),
                      const SizedBox(width: 2),
                      // Solo button
                      _SmallToggle(
                        label: 'S',
                        active: l.isSolo,
                        activeColor: const Color(0xFFFFB300),
                        onTap: () => controller.updateLayer(i, lock: l.isSolo ? 0 : 2),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _SmallToggle extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  const _SmallToggle({
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 18,
        height: 18,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? activeColor : NbsTheme.surfaceAlt,
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: active ? activeColor : NbsTheme.border, width: 0.8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.bold,
            color: active ? Colors.black : Colors.white60,
          ),
        ),
      ),
    );
  }
}
