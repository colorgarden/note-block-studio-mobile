import 'package:flutter/material.dart';
import '../../core/editor/editor_controller.dart';
import '../../core/models/nbs_models.dart';
import '../theme/nbs_theme.dart';

/// Interactive Full 88-Key Piano Keyboard (A0..C8) matching Open Note Block Studio.
/// Highlights Minecraft's 2-octave range (F#3..F#5, keys 33..57) and currently playing keys.
class PianoKeyboard extends StatefulWidget {
  final EditorController controller;
  final void Function(int key) onKeyPressed;
  final bool liveRecordMode;
  final VoidCallback onToggleRecordMode;

  const PianoKeyboard({
    super.key,
    required this.controller,
    required this.onKeyPressed,
    required this.liveRecordMode,
    required this.onToggleRecordMode,
  });

  @override
  State<PianoKeyboard> createState() => _PianoKeyboardState();
}

class _PianoKeyboardState extends State<PianoKeyboard> {
  final ScrollController _scroll = ScrollController();
  static const double whiteKeyWidth = 30.0;
  static const double keyboardHeight = 96.0;

  late final List<int> _whiteKeys;
  late final Map<int, int> _whiteKeyIndex;

  @override
  void initState() {
    super.initState();
    _whiteKeys = <int>[];
    _whiteKeyIndex = <int, int>{};
    for (int k = 0; k < 88; k++) {
      if (!NbsNote.isBlackKey(k)) {
        _whiteKeyIndex[k] = _whiteKeys.length;
        _whiteKeys.add(k);
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _jumpToMinecraftRange());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _jumpToMinecraftRange() {
    if (!_scroll.hasClients) return;
    // Key 33 = F#3; white key 32 is F3
    final idx = _whiteKeyIndex[32] ?? 18;
    final target = (idx * whiteKeyWidth - 20.0).clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(target, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  void _shiftOctave(int delta) {
    if (!_scroll.hasClients) return;
    final next = (_scroll.offset + delta * 7 * whiteKeyWidth)
        .clamp(0.0, _scroll.position.maxScrollExtent);
    _scroll.animateTo(next, duration: const Duration(milliseconds: 180), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final selectedKey = widget.controller.selectedKey;
    final playing = widget.controller.playingKeys;
    final totalWidth = _whiteKeys.length * whiteKeyWidth;

    return Container(
      color: NbsTheme.bgDark,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Compact Piano Controls Bar
          Container(
            height: 28,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            color: NbsTheme.surfaceAlt,
            child: Row(
              children: [
                Text(
                  '音高: ${NbsNote.keyToName(selectedKey)} (Key $selectedKey)',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                const SizedBox(width: 6),
                if (selectedKey < 33 || selectedKey > 57)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: NbsTheme.outOfRangeRed.withOpacity(0.25),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      '超出原版2八度',
                      style: TextStyle(fontSize: 9.5, color: NbsTheme.outOfRangeRed),
                    ),
                  ),
                const Spacer(),
                _MiniBtn(label: '-8度', onTap: () => _shiftOctave(-1)),
                const SizedBox(width: 4),
                _MiniBtn(label: 'MC音域', onTap: _jumpToMinecraftRange),
                const SizedBox(width: 4),
                _MiniBtn(label: '+8度', onTap: () => _shiftOctave(1)),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: widget.onToggleRecordMode,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: widget.liveRecordMode ? const Color(0xFFE53935) : NbsTheme.surface,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: widget.liveRecordMode ? const Color(0xFFFF8A80) : NbsTheme.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.fiber_manual_record,
                          size: 10,
                          color: widget.liveRecordMode ? Colors.white : Colors.redAccent,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          widget.liveRecordMode ? '录入中' : '琴键录入',
                          style: const TextStyle(fontSize: 10, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          // 88-Key Scrollable Piano
          SizedBox(
            height: keyboardHeight,
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: totalWidth,
                height: keyboardHeight,
                child: Stack(
                  children: [
                    // White keys
                    Row(
                      children: _whiteKeys.map((k) {
                        final isSelected = k == selectedKey;
                        final isPlaying = playing.contains(k);
                        final inMc = k >= 33 && k <= 57;
                        return GestureDetector(
                          onTapDown: (_) => widget.onKeyPressed(k),
                          child: Container(
                            width: whiteKeyWidth,
                            height: keyboardHeight,
                            decoration: BoxDecoration(
                              color: isPlaying
                                  ? const Color(0xFFFFCA28)
                                  : (isSelected ? const Color(0xFF90CAF9) : const Color(0xFFF5F6FA)),
                              border: Border.all(color: const Color(0xFF455A64), width: 0.6),
                              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(3)),
                            ),
                            child: Column(
                              children: [
                                // MC 2-Octave top indicator bar
                                Container(
                                  height: 4,
                                  color: inMc ? NbsTheme.accentGreen : Colors.transparent,
                                ),
                                const Spacer(),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    (k % 12 == 3 || k == 33 || k == 45 || k == 57 || isSelected)
                                        ? NbsNote.keyToName(k)
                                        : '',
                                    style: TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.bold,
                                      color: isSelected ? Colors.black : Colors.black87,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    // Black keys overlay
                    ...List<Widget>.generate(88, (k) {
                      if (!NbsNote.isBlackKey(k)) return const SizedBox.shrink();
                      final prevWhiteIdx = _whiteKeyIndex[k - 1] ?? 0;
                      final left = (prevWhiteIdx + 1) * whiteKeyWidth - (whiteKeyWidth * 0.34);
                      final isSelected = k == selectedKey;
                      final isPlaying = playing.contains(k);
                      final inMc = k >= 33 && k <= 57;
                      return Positioned(
                        left: left,
                        top: 0,
                        child: GestureDetector(
                          onTapDown: (_) => widget.onKeyPressed(k),
                          child: Container(
                            width: whiteKeyWidth * 0.68,
                            height: keyboardHeight * 0.58,
                            alignment: Alignment.bottomCenter,
                            padding: const EdgeInsets.only(bottom: 3),
                            decoration: BoxDecoration(
                              color: isPlaying
                                  ? const Color(0xFFFFB300)
                                  : (isSelected ? const Color(0xFF1976D2) : const Color(0xFF1E222B)),
                              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(3)),
                              border: Border.all(
                                color: inMc ? NbsTheme.accentGreen : Colors.black,
                                width: inMc ? 1.0 : 0.7,
                              ),
                              boxShadow: const [
                                BoxShadow(color: Colors.black54, blurRadius: 2, offset: Offset(0, 1)),
                              ],
                            ),
                            child: Text(
                              (k == 33 || k == 45 || k == 57 || isSelected)
                                  ? NbsNote.keyToName(k)
                                  : '',
                              style: const TextStyle(fontSize: 7.5, color: Colors.white),
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniBtn extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _MiniBtn({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: NbsTheme.surface,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: NbsTheme.border),
        ),
        child: Text(label, style: const TextStyle(fontSize: 10, color: Colors.white70)),
      ),
    );
  }
}
