import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../audio/pcm_audio_engine.dart';
import '../../core/codec/nbs_codec.dart';
import '../../core/editor/editor_controller.dart';
import '../../core/editor/nbs_macros.dart';
import '../../core/io/branch_exporter.dart';
import '../../core/io/datapack_exporter.dart';
import '../../core/io/midi_codec.dart';
import '../../core/io/schematic_exporter.dart';
import '../../core/models/nbs_models.dart';
import '../../platform/native_bridge.dart';
import '../dialogs/studio_dialogs.dart';
import '../theme/nbs_theme.dart';
import '../widgets/instrument_bar.dart';
import '../widgets/layer_panel.dart';
import '../widgets/note_grid_canvas.dart';
import '../widgets/piano_keyboard.dart';

class StudioScreen extends StatefulWidget {
  const StudioScreen({super.key});

  @override
  State<StudioScreen> createState() => _StudioScreenState();
}

class _StudioScreenState extends State<StudioScreen> {
  final EditorController _ctrl = EditorController();
  final PcmAudioEngine _audio = PcmAudioEngine();
  final ScrollController _gridHScroll = ScrollController();
  final ScrollController _layerVScroll = ScrollController();
  bool _liveRecordMode = false;
  int _recordLayer = 0;

  static const double _rulerHeight = 28.0;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_onControllerUpdate);
    _audio.onPlaybackProgress = _onPlaybackProgress;
    _audio.onPlaybackFinished = () {
      _ctrl.setPlaying(false);
    };
    _initAudio();
  }

  Future<void> _initAudio() async {
    await _audio.init();
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ctrl.removeListener(_onControllerUpdate);
    _audio.dispose();
    _gridHScroll.dispose();
    _layerVScroll.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _onControllerUpdate() {
    if (mounted) setState(() {});
  }

  void _onPlaybackProgress(double tick, Set<int> triggeredKeys) {
    _ctrl.setCurrentTick(tick);
    if (triggeredKeys.isNotEmpty) {
      _ctrl.updatePlayingKeys(triggeredKeys);
    }
    if (_ctrl.autoScroll && _gridHScroll.hasClients) {
      final px = tick * _ctrl.cellWidth;
      final vw = _gridHScroll.position.viewportDimension;
      if (px > _gridHScroll.offset + vw * 0.78 || px < _gridHScroll.offset) {
        final target = (px - vw * 0.25).clamp(0.0, _gridHScroll.position.maxScrollExtent);
        _gridHScroll.jumpTo(target);
      }
    }
  }

  void _togglePlay() {
    if (_ctrl.isPlaying) {
      _audio.pauseSong();
      _ctrl.setPlaying(false);
    } else {
      _audio.configure(
        masterVolume: _ctrl.masterVolume,
        metronome: _ctrl.metronomeEnabled,
        maxPolyphony: _ctrl.maxPolyphony,
      );
      _audio.startSong(_ctrl.song, startTick: _ctrl.currentTick);
      _ctrl.setPlaying(true);
    }
  }

  void _stop() {
    _audio.stopSong();
    _ctrl.setPlaying(false);
    _ctrl.setCurrentTick(0);
    if (_gridHScroll.hasClients) _gridHScroll.jumpTo(0);
  }

  void _seek(double tick) {
    _ctrl.setCurrentTick(tick);
    _audio.seekTo(tick);
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
    );
  }

  // --- File Operations ---
  Future<void> _openNbsFile() async {
    final picked = await NativeBridge.pickFile(extensions: ['.nbs']);
    if (picked == null) return;
    try {
      final loaded = NbsCodec.decode(picked.bytes);
      _stop();
      _ctrl.loadSong(loaded, fileName: picked.name);
      _snack('已加载 ${picked.name} (NBS v${loaded.version}, ${loaded.totalNotes} 音符)');
    } catch (e) {
      _snack('打开 .nbs 失败: $e');
    }
  }

  Future<void> _importMidiFile() async {
    final picked = await NativeBridge.pickFile(extensions: ['.mid', '.midi']);
    if (picked == null) return;
    try {
      final parsed = MidiCodec.parseMidi(picked.bytes);
      if (!mounted) return;
      final imported = await StudioDialogs.showMidiImportWizard(context, parsed, picked.name);
      if (imported != null) {
        _stop();
        _ctrl.loadSong(imported, fileName: '${imported.songName}.nbs');
        _snack('MIDI 导入完成: ${imported.totalNotes} 音符, ${imported.layers.length} 音层');
      }
    } catch (e) {
      _snack('MIDI 解析失败: $e');
    }
  }

  Future<void> _saveNbs({int? targetVersion}) async {
    final bytes = NbsCodec.encode(_ctrl.song, targetVersion: targetVersion);
    final baseName = _ctrl.song.songName.isEmpty ? 'song' : _ctrl.song.songName;
    final suffix = targetVersion != null ? '_v$targetVersion' : '';
    final name = '$baseName$suffix.nbs';
    final saved = await NativeBridge.saveFile(suggestedName: name, bytes: bytes);
    if (saved != null) {
      _ctrl.markSaved(name);
      _snack('已保存: $name (${(bytes.length / 1024).toStringAsFixed(1)} KB)');
    } else {
      _snack('已取消保存');
    }
  }

  Future<void> _exportWav() async {
    _snack('正在离线渲染高音质 WAV 音频...');
    await Future.delayed(const Duration(milliseconds: 50));
    final wavBytes = _audio.renderSongToWav(
      _ctrl.song,
      masterVolume: _ctrl.masterVolume,
      maxPolyphony: _ctrl.maxPolyphony,
    );
    final baseName = _ctrl.song.songName.isEmpty ? 'song' : _ctrl.song.songName;
    final saved = await NativeBridge.saveFile(
      suggestedName: '$baseName.wav',
      bytes: wavBytes,
      mimeType: 'audio/wav',
    );
    if (saved != null) {
      _snack('音频导出成功: $baseName.wav (${(wavBytes.length / (1024 * 1024)).toStringAsFixed(2)} MB)');
    }
  }

  Future<void> _exportMidi() async {
    final midBytes = MidiCodec.exportMidi(_ctrl.song);
    final baseName = _ctrl.song.songName.isEmpty ? 'song' : _ctrl.song.songName;
    final saved = await NativeBridge.saveFile(
      suggestedName: '$baseName.mid',
      bytes: midBytes,
      mimeType: 'audio/midi',
    );
    if (saved != null) {
      _snack('MIDI 导出成功: $baseName.mid');
    }
  }

  Future<void> _exportDatapack() async {
    final opts = await StudioDialogs.showDatapackExportDialog(context, _ctrl.song);
    if (opts == null) return;
    final zipBytes = DatapackExporter.exportZip(_ctrl.song, opts);
    final saved = await NativeBridge.saveFile(
      suggestedName: '${opts.namespace}_datapack.zip',
      bytes: zipBytes,
      mimeType: 'application/zip',
    );
    if (saved != null) {
      _snack('Minecraft 数据包导出成功 (${(zipBytes.length / 1024).toStringAsFixed(1)} KB)');
    }
  }

  Future<void> _exportSchematic({required bool modernSponge}) async {
    final Uint8List data = modernSponge
        ? SchematicExporter.exportSpongeSchem(_ctrl.song)
        : SchematicExporter.exportLegacySchematic(_ctrl.song);
    final ext = modernSponge ? 'schem' : 'schematic';
    final baseName = _ctrl.song.songName.isEmpty ? 'song' : _ctrl.song.songName;
    final saved = await NativeBridge.saveFile(
      suggestedName: '$baseName.$ext',
      bytes: data,
    );
    if (saved != null) {
      _snack('红石原理图导出成功: $baseName.$ext');
    }
  }

  Future<void> _exportBranch() async {
    final bytes = BranchExporter.exportBranchNbs(_ctrl.song, selection: _ctrl.selection);
    final saved = await NativeBridge.saveFile(suggestedName: 'branch.nbs', bytes: bytes);
    if (saved != null) _snack('分支 .nbs 导出成功');
  }

  Future<void> _exportSheetCsv() async {
    final bytes = BranchExporter.exportSheetCsv(_ctrl.song);
    final saved = await NativeBridge.saveFile(
      suggestedName: 'sheet_music.csv',
      bytes: bytes,
      mimeType: 'text/csv',
    );
    if (saved != null) _snack('乐谱 CSV 导出成功');
  }

  void _onPianoKeyPressed(int key) {
    _ctrl.setSelectedKey(key);
    _audio.previewNote(
      instrument: _ctrl.selectedInstrument,
      key: key,
      velocity: _ctrl.defaultVelocity,
      panning: _ctrl.defaultPanning,
      pitch: _ctrl.defaultPitch,
      song: _ctrl.song,
    );
    if (_liveRecordMode) {
      final tick = _ctrl.currentTick.floor();
      _ctrl.placeOrToggleNote(tick, _recordLayer, overrideKey: key);
      _ctrl.setCurrentTick(tick + 1.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final song = _ctrl.song;
    final title = (song.songName.isEmpty ? _ctrl.fileName : song.songName) + (_ctrl.isDirty ? ' *' : '');
    final curSec = _ctrl.currentTick / song.ticksPerSecond;
    final curTimeStr = '${(curSec ~/ 60).toString().padLeft(2, '0')}:${(curSec % 60).floor().toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 8,
        title: Row(
          children: [
            const Icon(Icons.music_note, color: NbsTheme.accent, size: 19),
            const SizedBox(width: 5),
            Expanded(
              child: Text(title, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
        actions: [
          // File Menu
          PopupMenuButton<String>(
            tooltip: '文件 (File)',
            icon: const Icon(Icons.folder_open, size: 20),
            onSelected: (v) async {
              switch (v) {
                case 'new':
                  _stop();
                  _ctrl.newSong();
                  break;
                case 'open':
                  await _openNbsFile();
                  break;
                case 'import_midi':
                  await _importMidiFile();
                  break;
                case 'save':
                  await _saveNbs();
                  break;
                case 'save_v5':
                  await _saveNbs(targetVersion: 5);
                  break;
                case 'save_v0':
                  await _saveNbs(targetVersion: 0);
                  break;
                case 'exp_wav':
                  await _exportWav();
                  break;
                case 'exp_midi':
                  await _exportMidi();
                  break;
                case 'exp_datapack':
                  await _exportDatapack();
                  break;
                case 'exp_schem':
                  await _exportSchematic(modernSponge: true);
                  break;
                case 'exp_schematic':
                  await _exportSchematic(modernSponge: false);
                  break;
                case 'exp_branch':
                  await _exportBranch();
                  break;
                case 'exp_csv':
                  await _exportSheetCsv();
                  break;
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'new', child: Text('新建歌曲 (New)')),
              PopupMenuItem(value: 'open', child: Text('打开 .nbs 文件 (Open)')),
              PopupMenuItem(value: 'import_midi', child: Text('导入 MIDI (.mid)...')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'save', child: Text('保存 .nbs (自动 v5/v6)')),
              PopupMenuItem(value: 'save_v5', child: Text('另存为 NBS v5')),
              PopupMenuItem(value: 'save_v0', child: Text('另存为经典 NBS v0')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'exp_wav', child: Text('导出音频 (.wav)')),
              PopupMenuItem(value: 'exp_midi', child: Text('导出 MIDI (.mid)')),
              PopupMenuItem(value: 'exp_datapack', child: Text('导出 Minecraft 数据包 (.zip)...')),
              PopupMenuItem(value: 'exp_schem', child: Text('导出红石原理图 1.13+ (.schem)')),
              PopupMenuItem(value: 'exp_schematic', child: Text('导出经典原理图 (.schematic)')),
              PopupMenuItem(value: 'exp_branch', child: Text('导出选区为分支 (.nbs)')),
              PopupMenuItem(value: 'exp_csv', child: Text('导出乐谱表格 (.csv)')),
            ],
          ),
          // Edit & Selection Menu
          PopupMenuButton<String>(
            tooltip: '编辑 (Edit)',
            icon: const Icon(Icons.edit_note, size: 21),
            onSelected: (v) {
              switch (v) {
                case 'select_all':
                  _ctrl.selectAll();
                  break;
                case 'deselect':
                  _ctrl.deselectAll();
                  break;
                case 'invert':
                  _ctrl.invertSelection();
                  break;
                case 'sel_inst':
                  _ctrl.selectByInstrument(_ctrl.selectedInstrument);
                  break;
                case 'sel_oor':
                  _ctrl.selectOutOfRange();
                  break;
                case 'cut':
                  _ctrl.cutSelection();
                  break;
                case 'copy':
                  _ctrl.copySelection();
                  break;
                case 'paste':
                  _ctrl.pasteAt(_ctrl.currentTick.floor(), 0);
                  break;
                case 'ins_4':
                  _ctrl.insertTicks(_ctrl.currentTick.floor(), 4);
                  break;
                case 'del_4':
                  _ctrl.deleteTicks(_ctrl.currentTick.floor(), 4);
                  break;
                case 'tr_up1':
                  _ctrl.runMacro((s, sel) => NbsMacros.transpose(s, sel, 1));
                  break;
                case 'tr_dn1':
                  _ctrl.runMacro((s, sel) => NbsMacros.transpose(s, sel, -1));
                  break;
                case 'tr_up12':
                  _ctrl.runMacro((s, sel) => NbsMacros.transpose(s, sel, 12));
                  break;
                case 'tr_dn12':
                  _ctrl.runMacro((s, sel) => NbsMacros.transpose(s, sel, -12));
                  break;
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'select_all', child: Text('全选 (Select All)')),
              PopupMenuItem(value: 'deselect', child: Text('取消选择 (Deselect)')),
              PopupMenuItem(value: 'invert', child: Text('反选 (Invert)')),
              PopupMenuItem(value: 'sel_inst', child: Text('选中当前乐器所有音符')),
              PopupMenuItem(value: 'sel_oor', child: Text('选中所有超 MC 音域音符')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'cut', child: Text('剪切 (Cut)')),
              PopupMenuItem(value: 'copy', child: Text('复制 (Copy)')),
              PopupMenuItem(value: 'paste', child: Text('在指针处粘贴 (Paste)')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'ins_4', child: Text('指针处插入 4 Ticks (1拍)')),
              PopupMenuItem(value: 'del_4', child: Text('指针处删除 4 Ticks (1拍)')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'tr_up1', child: Text('移调 +1 半音')),
              PopupMenuItem(value: 'tr_dn1', child: Text('移调 -1 半音')),
              PopupMenuItem(value: 'tr_up12', child: Text('移调 +1 八度 (+12)')),
              PopupMenuItem(value: 'tr_dn12', child: Text('移调 -1 八度 (-12)')),
            ],
          ),
          // Macros Button
          IconButton(
            tooltip: '宏工具 (Macros)',
            icon: const Icon(Icons.auto_awesome, size: 20),
            onPressed: () => StudioDialogs.showMacrosSheet(context, _ctrl),
          ),
          // Song Properties / Stats / Settings
          PopupMenuButton<String>(
            tooltip: '歌曲与设置',
            icon: const Icon(Icons.tune, size: 20),
            onSelected: (v) {
              if (v == 'props') StudioDialogs.showSongProperties(context, _ctrl);
              if (v == 'stats') StudioDialogs.showSongStats(context, _ctrl);
              if (v == 'insts') StudioDialogs.showCustomInstrumentsDialog(context, _ctrl, _audio);
              if (v == 'settings') StudioDialogs.showSettingsDialog(context, _ctrl, _audio);
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'props', child: Text('歌曲属性 (Tempo/拍号/循环)')),
              PopupMenuItem(value: 'stats', child: Text('歌曲统计与 MC 兼容性检查')),
              PopupMenuItem(value: 'insts', child: Text('自定义乐器与音色包管理')),
              PopupMenuItem(value: 'settings', child: Text('偏好设置 (复音/音量/界面)')),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Transport & Tool Bar
            _buildTransportAndToolbar(curTimeStr),

            // Contextual Selection Quick-Action Bar
            if (_ctrl.selection.isNotEmpty) _buildSelectionActionBar(),

            // Main Split Workspace: Left Layer Panel + Right Note Grid
            Expanded(
              child: Row(
                children: [
                  LayerPanel(
                    controller: _ctrl,
                    verticalController: _layerVScroll,
                    rulerHeight: _rulerHeight,
                    onEditLayer: (i) {
                      _recordLayer = i;
                      StudioDialogs.showLayerEditor(context, _ctrl, i);
                    },
                  ),
                  Expanded(
                    child: NoteGridCanvas(
                      controller: _ctrl,
                      verticalController: _layerVScroll,
                      horizontalController: _gridHScroll,
                      rulerHeight: _rulerHeight,
                      onNotePlacedPreview: (tick, layer) {
                        final n = _ctrl.song.getNote(tick, layer);
                        if (n != null) {
                          _audio.previewNote(
                            instrument: n.instrument,
                            key: n.key,
                            velocity: n.velocity,
                            panning: n.panning,
                            pitch: n.pitch,
                            song: _ctrl.song,
                          );
                        }
                      },
                      onOpenNoteInspector: (tick, layer) {
                        StudioDialogs.showNoteInspector(context, _ctrl, _audio);
                      },
                      onSeek: _seek,
                    ),
                  ),
                ],
              ),
            ),

            // Instrument Palette Bar
            InstrumentBar(
              controller: _ctrl,
              onPreviewInstrument: (inst) {
                _audio.previewNote(
                  instrument: inst.id,
                  key: _ctrl.selectedKey,
                  song: _ctrl.song,
                );
              },
              onManageCustomInstruments: () =>
                  StudioDialogs.showCustomInstrumentsDialog(context, _ctrl, _audio),
            ),

            // Collapsible 88-Key Piano Keyboard
            if (_ctrl.showPiano)
              PianoKeyboard(
                controller: _ctrl,
                onKeyPressed: _onPianoKeyPressed,
                liveRecordMode: _liveRecordMode,
                onToggleRecordMode: () => setState(() => _liveRecordMode = !_liveRecordMode),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransportAndToolbar(String curTimeStr) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: const BoxDecoration(
        color: NbsTheme.surfaceAlt,
        border: Border(bottom: BorderSide(color: NbsTheme.border)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          // Play / Pause / Stop / Rewind
          _toolIcon(
            icon: _ctrl.isPlaying ? Icons.pause : Icons.play_arrow,
            color: _ctrl.isPlaying ? NbsTheme.playhead : NbsTheme.accentGreen,
            tooltip: '播放/暂停',
            onTap: _togglePlay,
          ),
          _toolIcon(icon: Icons.stop, color: Colors.white70, tooltip: '停止', onTap: _stop),
          _toolIcon(
            icon: Icons.repeat,
            color: _ctrl.song.loop ? NbsTheme.accentGreen : Colors.white38,
            tooltip: '循环',
            onTap: () => _ctrl.updateSongProperties(loop: !_ctrl.song.loop),
          ),
          _toolIcon(
            icon: Icons.av_timer,
            color: _ctrl.metronomeEnabled ? NbsTheme.playhead : Colors.white38,
            tooltip: '节拍器',
            onTap: () {
              _ctrl.toggleMetronome();
              _audio.configure(metronome: _ctrl.metronomeEnabled);
            },
          ),
          const VerticalDivider(width: 8, indent: 8, endIndent: 8),
          // Tempo & Time readout chip
          Center(
            child: GestureDetector(
              onTap: () => StudioDialogs.showSongProperties(context, _ctrl),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: NbsTheme.bgDark,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: NbsTheme.border),
                ),
                child: Text(
                  '$curTimeStr · T${_ctrl.currentTick.floor()} · ${_ctrl.song.ticksPerSecond.toStringAsFixed(1)}t/s',
                  style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: Colors.white),
                ),
              ),
            ),
          ),
          const VerticalDivider(width: 8, indent: 8, endIndent: 8),
          // Undo / Redo
          _toolIcon(
            icon: Icons.undo,
            color: _ctrl.canUndo ? Colors.white : Colors.white24,
            tooltip: '撤销',
            onTap: _ctrl.undo,
          ),
          _toolIcon(
            icon: Icons.redo,
            color: _ctrl.canRedo ? Colors.white : Colors.white24,
            tooltip: '重做',
            onTap: _ctrl.redo,
          ),
          const VerticalDivider(width: 8, indent: 8, endIndent: 8),
          // Editor Tools: Pencil / Eraser / Select / Hand
          _modeChip(EditorTool.pencil, Icons.edit, '画笔'),
          _modeChip(EditorTool.eraser, Icons.cleaning_services, '橡皮'),
          _modeChip(EditorTool.select, Icons.select_all, '框选'),
          _modeChip(EditorTool.hand, Icons.pan_tool, '拖动'),
          const VerticalDivider(width: 8, indent: 8, endIndent: 8),
          // Zoom controls
          _toolIcon(
            icon: Icons.zoom_out,
            color: Colors.white70,
            tooltip: '缩小',
            onTap: () => _ctrl.setZoom(cellWidth: _ctrl.cellWidth - 4, cellHeight: _ctrl.cellHeight - 2),
          ),
          _toolIcon(
            icon: Icons.zoom_in,
            color: Colors.white70,
            tooltip: '放大',
            onTap: () => _ctrl.setZoom(cellWidth: _ctrl.cellWidth + 4, cellHeight: _ctrl.cellHeight + 2),
          ),
          _toolIcon(
            icon: Icons.piano,
            color: _ctrl.showPiano ? NbsTheme.accent : Colors.white38,
            tooltip: '显示/隐藏钢琴键盘',
            onTap: _ctrl.toggleShowPiano,
          ),
        ],
      ),
    );
  }

  Widget _buildSelectionActionBar() {
    return Container(
      height: 34,
      color: NbsTheme.accent.withOpacity(0.16),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Center(
            child: Text(
              '已选 ${_ctrl.selection.length}',
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: NbsTheme.selectionStroke),
            ),
          ),
          const SizedBox(width: 6),
          if (_ctrl.activeNote != null)
            _selBtn('属性', () => StudioDialogs.showNoteInspector(context, _ctrl, _audio)),
          _selBtn('复制', _ctrl.copySelection),
          _selBtn('剪切', _ctrl.cutSelection),
          if (_ctrl.hasClipboard)
            _selBtn('粘贴', () => _ctrl.pasteAt(_ctrl.currentTick.floor(), 0)),
          _selBtn('←', () => _ctrl.moveSelection(-1, 0)),
          _selBtn('→', () => _ctrl.moveSelection(1, 0)),
          _selBtn('↑层', () => _ctrl.moveSelection(0, -1)),
          _selBtn('↓层', () => _ctrl.moveSelection(0, 1)),
          _selBtn('+1半音', () => _ctrl.runMacro((s, sel) => NbsMacros.transpose(s, sel, 1))),
          _selBtn('-1半音', () => _ctrl.runMacro((s, sel) => NbsMacros.transpose(s, sel, -1))),
          _selBtn('宏', () => StudioDialogs.showMacrosSheet(context, _ctrl)),
          _selBtn('删除', _ctrl.deleteSelection, danger: true),
          _selBtn('取消', _ctrl.deselectAll),
        ],
      ),
    );
  }

  Widget _selBtn(String label, VoidCallback onTap, {bool danger = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: danger ? NbsTheme.outOfRangeRed.withOpacity(0.25) : NbsTheme.surface,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: danger ? NbsTheme.outOfRangeRed : NbsTheme.border),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 10.5, color: danger ? NbsTheme.outOfRangeRed : Colors.white),
          ),
        ),
      ),
    );
  }

  Widget _toolIcon({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return IconButton(
      icon: Icon(icon, size: 19, color: color),
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
      onPressed: onTap,
    );
  }

  Widget _modeChip(EditorTool tool, IconData icon, String label) {
    final active = _ctrl.tool == tool;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
      child: GestureDetector(
        onTap: () => _ctrl.setTool(tool),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7),
          decoration: BoxDecoration(
            color: active ? NbsTheme.accent : NbsTheme.surface,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: active ? NbsTheme.accent : NbsTheme.border),
          ),
          child: Row(
            children: [
              Icon(icon, size: 13, color: active ? Colors.black : Colors.white70),
              const SizedBox(width: 3),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: active ? Colors.black : Colors.white70,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
