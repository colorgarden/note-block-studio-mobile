import 'package:flutter/material.dart';
import '../../audio/pcm_audio_engine.dart';
import '../../core/editor/editor_controller.dart';
import '../../core/editor/nbs_macros.dart';
import '../../core/io/datapack_exporter.dart';
import '../../core/io/midi_codec.dart';
import '../../core/models/nbs_models.dart';
import '../../platform/native_bridge.dart';
import '../theme/nbs_theme.dart';

/// Collection of all Open Note Block Studio Dialogs & Bottom Sheets.
class StudioDialogs {
  // 1. Song Properties Dialog
  static Future<void> showSongProperties(BuildContext context, EditorController ctrl) async {
    final s = ctrl.song;
    final nameC = TextEditingController(text: s.songName);
    final authorC = TextEditingController(text: s.songAuthor);
    final origC = TextEditingController(text: s.originalAuthor);
    final descC = TextEditingController(text: s.description);
    double tps = s.ticksPerSecond;
    int timeSig = s.timeSignature;
    bool loop = s.loop;
    int maxLoop = s.maxLoopCount;
    int loopStart = s.loopStartTick;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('歌曲属性 / Song Properties', style: TextStyle(fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameC, decoration: const InputDecoration(labelText: '歌曲名称 (Song Name)')),
                TextField(controller: authorC, decoration: const InputDecoration(labelText: '编曲作者 (Author)')),
                TextField(controller: origC, decoration: const InputDecoration(labelText: '原作者 (Original Author)')),
                TextField(
                  controller: descC,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: '简介 (Description)'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text('速度: ${tps.toStringAsFixed(2)} t/s (${(tps * 15).toStringAsFixed(1)} BPM)'),
                  ],
                ),
                Slider(
                  value: tps.clamp(1.0, 80.0),
                  min: 1.0,
                  max: 80.0,
                  divisions: 316,
                  onChanged: (v) => setState(() => tps = v),
                ),
                Wrap(
                  spacing: 6,
                  children: [2.5, 5.0, 10.0, 15.0, 20.0].map((preset) {
                    return ActionChip(
                      label: Text('$preset t/s', style: const TextStyle(fontSize: 11)),
                      onPressed: () => setState(() => tps = preset),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('拍号 (Time Sig): '),
                    const Spacer(),
                    DropdownButton<int>(
                      value: timeSig,
                      items: [2, 3, 4, 5, 6, 7, 8]
                          .map((e) => DropdownMenuItem(value: e, child: Text('$e / 4')))
                          .toList(),
                      onChanged: (v) => setState(() => timeSig = v ?? 4),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('循环播放 (Loop)', style: TextStyle(fontSize: 13)),
                  value: loop,
                  onChanged: (v) => setState(() => loop = v),
                ),
                if (loop) ...[
                  Row(
                    children: [
                      const Text('循环起始 Tick: ', style: TextStyle(fontSize: 12)),
                      Expanded(
                        child: Slider(
                          value: loopStart.toDouble().clamp(0, (s.songLength + 1).toDouble()),
                          min: 0,
                          max: (s.songLength + 1).toDouble(),
                          onChanged: (v) => setState(() => loopStart = v.round()),
                        ),
                      ),
                      Text('$loopStart'),
                    ],
                  ),
                  Row(
                    children: [
                      const Text('最大循环次数 (0=无限): ', style: TextStyle(fontSize: 12)),
                      Expanded(
                        child: Slider(
                          value: maxLoop.toDouble(),
                          min: 0,
                          max: 20,
                          divisions: 20,
                          onChanged: (v) => setState(() => maxLoop = v.round()),
                        ),
                      ),
                      Text(maxLoop == 0 ? '∞' : '$maxLoop'),
                    ],
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () {
                ctrl.updateSongProperties(
                  songName: nameC.text,
                  songAuthor: authorC.text,
                  originalAuthor: origC.text,
                  description: descC.text,
                  tempo: (tps * 100).round(),
                  timeSignature: timeSig,
                  loop: loop,
                  maxLoopCount: maxLoop,
                  loopStartTick: loopStart,
                );
                Navigator.pop(ctx);
              },
              child: const Text('保存'),
            ),
          ],
        ),
      ),
    );
  }

  // 2. Song Statistics & Minecraft Compatibility Dialog
  static Future<void> showSongStats(BuildContext context, EditorController ctrl) async {
    final s = ctrl.song;
    final report = SongCompatibilityReport.analyze(s);
    final dur = s.duration;
    final mm = dur.inMinutes.toString().padLeft(2, '0');
    final ss = (dur.inSeconds % 60).toString().padLeft(2, '0');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('歌曲统计与 MC 兼容性', style: TextStyle(fontSize: 16)),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _statRow('NBS 格式版本', 'v${s.version} (${s.vanillaInstrumentCount} 原版乐器)'),
              _statRow('总时长', '$mm:$ss (${s.songLength} ticks)'),
              _statRow('速度', '${s.ticksPerSecond.toStringAsFixed(2)} t/s (${s.bpm.toStringAsFixed(1)} BPM)'),
              _statRow('总音符数', '${report.totalNotes}'),
              _statRow('音层数', '${s.layers.length}'),
              _statRow('最大同时发声数', '${report.maxSimultaneousNotes}'),
              const Divider(height: 18),
              Row(
                children: [
                  Icon(
                    report.isVanillaRedstoneCompatible ? Icons.check_circle : Icons.warning_amber,
                    color: report.isVanillaRedstoneCompatible ? NbsTheme.accentGreen : Colors.amber,
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    report.isVanillaRedstoneCompatible ? '原版红石音符盒完全兼容' : '包含超出原版红石限制的特性',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              _statRow('超出原版 2 八度音符', '${report.outOfRangeNotes}'),
              _statRow('精细音高微调音符', '${report.finePitchNotes}'),
              _statRow('v6 铜小号乐器音符', '${report.v6TrumpetNotes}'),
              _statRow('自定义乐器音符', '${report.customInstrumentNotes}'),
              _statRow('非标准红石速度', report.nonStandardTempo ? '是' : '否'),
              if (report.outOfRangeNotes > 0) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.auto_fix_high, size: 16),
                    label: const Text('一键折叠超音域音符到 MC 2 八度'),
                    onPressed: () {
                      ctrl.runMacro((song, sel) => NbsMacros.foldToMinecraftRange(song, {}));
                      Navigator.pop(ctx);
                    },
                  ),
                ),
              ],
              const Divider(height: 18),
              const Text('乐器分布:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              ...report.instrumentHistogram.entries.map((e) {
                final inst = s.getInstrument(e.key);
                final frac = report.totalNotes > 0 ? e.value / report.totalNotes : 0.0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      Container(width: 8, height: 8, color: inst.color),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 90,
                        child: Text(
                          inst.zhName.isNotEmpty ? inst.zhName : inst.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: frac,
                          backgroundColor: NbsTheme.border,
                          valueColor: AlwaysStoppedAnimation(inst.color),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text('${e.value}', style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
        ],
      ),
    );
  }

  static Widget _statRow(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(k, style: const TextStyle(fontSize: 12, color: Colors.white70)),
          const Spacer(),
          Text(v, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  // 3. Note Inspector Sheet (Key, Instrument, Velocity, Panning, Fine Pitch)
  static Future<void> showNoteInspector(
    BuildContext context,
    EditorController ctrl,
    PcmAudioEngine audio,
  ) async {
    final coord = ctrl.activeNoteCoord;
    final note = ctrl.activeNote;
    if (coord == null || note == null) return;

    int instId = note.instrument;
    int key = note.key;
    int vel = note.velocity;
    int pan = note.panning;
    int pitch = note.pitch;

    await showModalBottomSheet(
      context: context,
      backgroundColor: NbsTheme.surface,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    '音符属性  Tick ${coord.tick} / Layer ${coord.layer + 1}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.volume_up, color: NbsTheme.accent),
                    onPressed: () => audio.previewNote(
                      instrument: instId,
                      key: key,
                      velocity: vel,
                      panning: pan,
                      pitch: pitch,
                      song: ctrl.song,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: NbsTheme.outOfRangeRed),
                    onPressed: () {
                      ctrl.eraseNote(coord.tick, coord.layer);
                      Navigator.pop(ctx);
                    },
                  ),
                ],
              ),
              const Divider(),
              Row(
                children: [
                  const Text('乐器: ', style: TextStyle(fontSize: 13)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButton<int>(
                      isExpanded: true,
                      value: instId,
                      items: ctrl.song.allInstruments.map((i) {
                        return DropdownMenuItem(
                          value: i.id,
                          child: Text('${i.id}: ${i.zhName.isNotEmpty ? i.zhName : i.name} (${i.name})'),
                        );
                      }).toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => instId = v);
                      },
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Text('音高: ${NbsNote.keyToName(key)} (Key $key)', style: const TextStyle(fontSize: 13)),
                  const Spacer(),
                  TextButton(onPressed: () => setState(() => key = (key - 12).clamp(0, 87)), child: const Text('-12')),
                  TextButton(onPressed: () => setState(() => key = (key - 1).clamp(0, 87)), child: const Text('-1')),
                  TextButton(onPressed: () => setState(() => key = (key + 1).clamp(0, 87)), child: const Text('+1')),
                  TextButton(onPressed: () => setState(() => key = (key + 12).clamp(0, 87)), child: const Text('+12')),
                ],
              ),
              Slider(
                value: key.toDouble(),
                min: 0,
                max: 87,
                divisions: 87,
                onChanged: (v) => setState(() => key = v.round()),
              ),
              Row(children: [Text('力度 (Velocity): $vel%')]),
              Slider(
                value: vel.toDouble(),
                min: 0,
                max: 100,
                divisions: 100,
                onChanged: (v) => setState(() => vel = v.round()),
              ),
              Row(
                children: [
                  Text('声像 (Panning): ${pan == 100 ? "居中" : (pan < 100 ? "左 ${100 - pan}%" : "右 ${pan - 100}%")}'),
                  const Spacer(),
                  TextButton(onPressed: () => setState(() => pan = 100), child: const Text('居中')),
                ],
              ),
              Slider(
                value: pan.toDouble(),
                min: 0,
                max: 200,
                divisions: 200,
                onChanged: (v) => setState(() => pan = v.round()),
              ),
              Row(
                children: [
                  Text('音分微调 (Fine Pitch): ${pitch >= 0 ? "+$pitch" : "$pitch"} cents'),
                  const Spacer(),
                  TextButton(onPressed: () => setState(() => pitch = 0), child: const Text('归零')),
                ],
              ),
              Slider(
                value: pitch.toDouble(),
                min: -1200,
                max: 1200,
                divisions: 240,
                onChanged: (v) => setState(() => pitch = v.round()),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    ctrl.updateActiveNote(
                      instrument: instId,
                      key: key,
                      velocity: vel,
                      panning: pan,
                      pitch: pitch,
                    );
                    Navigator.pop(ctx);
                  },
                  child: const Text('应用修改'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 4. Layer Editor Dialog
  static Future<void> showLayerEditor(BuildContext context, EditorController ctrl, int layerIdx) async {
    if (layerIdx < 0 || layerIdx >= ctrl.song.layers.length) return;
    final layer = ctrl.song.layers[layerIdx];
    final nameC = TextEditingController(text: layer.name);
    int vol = layer.volume;
    int stereo = layer.stereo;
    int lock = layer.lock;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('音层 ${layerIdx + 1} 设置', style: const TextStyle(fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameC, decoration: const InputDecoration(labelText: '音层名称')),
                const SizedBox(height: 10),
                Row(children: [Text('音量 (Volume): $vol%')]),
                Slider(value: vol.toDouble(), min: 0, max: 100, onChanged: (v) => setState(() => vol = v.round())),
                Row(
                  children: [
                    Text('立体声 (Stereo): ${stereo == 100 ? "居中" : (stereo < 100 ? "左 ${100 - stereo}%" : "右 ${stereo - 100}%")}'),
                    const Spacer(),
                    TextButton(onPressed: () => setState(() => stereo = 100), child: const Text('居中')),
                  ],
                ),
                Slider(value: stereo.toDouble(), min: 0, max: 200, onChanged: (v) => setState(() => stereo = v.round())),
                const SizedBox(height: 6),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('正常')),
                    ButtonSegment(value: 1, label: Text('静音/锁定')),
                    ButtonSegment(value: 2, label: Text('独奏 Solo')),
                  ],
                  selected: {lock},
                  onSelectionChanged: (s) => setState(() => lock = s.first),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    OutlinedButton(
                      onPressed: () {
                        ctrl.selectLayer(layerIdx);
                        Navigator.pop(ctx);
                      },
                      child: const Text('选中整层'),
                    ),
                    OutlinedButton(
                      onPressed: () {
                        ctrl.insertLayerAt(layerIdx);
                        Navigator.pop(ctx);
                      },
                      child: const Text('上方插入'),
                    ),
                    OutlinedButton(
                      onPressed: () {
                        ctrl.duplicateLayer(layerIdx);
                        Navigator.pop(ctx);
                      },
                      child: const Text('复制此层'),
                    ),
                    if (layerIdx > 0)
                      OutlinedButton(
                        onPressed: () {
                          ctrl.swapLayers(layerIdx, layerIdx - 1);
                          Navigator.pop(ctx);
                        },
                        child: const Text('上移'),
                      ),
                    if (layerIdx < ctrl.song.layers.length - 1)
                      OutlinedButton(
                        onPressed: () {
                          ctrl.swapLayers(layerIdx, layerIdx + 1);
                          Navigator.pop(ctx);
                        },
                        child: const Text('下移'),
                      ),
                    if (ctrl.song.layers.length > 1)
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(foregroundColor: NbsTheme.outOfRangeRed),
                        onPressed: () {
                          ctrl.deleteLayerAt(layerIdx);
                          Navigator.pop(ctx);
                        },
                        child: const Text('删除层'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () {
                ctrl.updateLayer(layerIdx, name: nameC.text, volume: vol, stereo: stereo, lock: lock);
                Navigator.pop(ctx);
              },
              child: const Text('确定'),
            ),
          ],
        ),
      ),
    );
  }

  // 5. Macros Sheet (All 16 OpenNBS Macros!)
  static Future<void> showMacrosSheet(BuildContext context, EditorController ctrl) async {
    final hasSel = ctrl.selection.isNotEmpty;
    await showModalBottomSheet(
      context: context,
      backgroundColor: NbsTheme.surface,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (ctx, scroll) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
              child: Row(
                children: [
                  const Icon(Icons.auto_awesome, color: NbsTheme.accent, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    hasSel ? '宏工具 Macros (作用于已选 ${ctrl.selection.length} 个音符)' : '宏工具 Macros (作用于全曲)',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: ListView(
                controller: scroll,
                children: [
                  _macroTile(ctx, '颤音重复 (Tremolo)', '按间隔重复音符并渐弱', () {
                    ctrl.runMacro((s, sel) => NbsMacros.tremolo(s, sel, spacing: 1, repeats: 4, fadeOut: true));
                  }),
                  _macroTile(ctx, '立体声摆位 (Stereo)', '左右交替分配立体声声像', () {
                    ctrl.runMacro((s, sel) => NbsMacros.stereo(s, sel, width: 55, alternate: true));
                  }),
                  _macroTile(ctx, '立体声扫描 (Stereo Sweep)', '从左到右平滑渐变声像', () {
                    ctrl.runMacro((s, sel) => NbsMacros.stereo(s, sel, width: 70, alternate: false));
                  }),
                  _macroTile(ctx, '分解和弦 (Arpeggio 上行)', '将同拍和弦展开为上行琶音', () {
                    ctrl.runMacro((s, sel) => NbsMacros.arpeggio(s, sel, spacing: 1, direction: 0));
                  }),
                  _macroTile(ctx, '分解和弦 (Arpeggio 下行)', '将同拍和弦展开为下行琶音', () {
                    ctrl.runMacro((s, sel) => NbsMacros.arpeggio(s, sel, spacing: 1, direction: 1));
                  }),
                  _macroTile(ctx, '滑音 (Portamento)', '在相邻音符间插入音分滑音过渡', () {
                    ctrl.runMacro((s, sel) => NbsMacros.portamento(s, sel));
                  }),
                  _macroTile(ctx, '揉弦 (Vibrato)', '使用音分微调施加正弦揉弦效果', () {
                    ctrl.runMacro((s, sel) => NbsMacros.vibrato(s, sel, depthCents: 35, periodTicks: 4));
                  }),
                  _macroTile(ctx, '扫弦错位 (Stagger)', '将和弦各音层错开 1 Tick 模拟扫弦', () {
                    ctrl.runMacro((s, sel) => NbsMacros.stagger(s, sel, stepTicks: 1));
                  }),
                  _macroTile(ctx, '合唱加厚 (Chorus)', '新增左右声道微失谐叠层增厚音色', () {
                    ctrl.runMacro((s, sel) => NbsMacros.chorus(s, sel, detuneCents: 15, stereoSpread: 45));
                  }),
                  _macroTile(ctx, '音量波动 (Volume LFO)', '正弦包络周期性调制音符力度', () {
                    ctrl.runMacro((s, sel) => NbsMacros.volumeLfo(s, sel, minVel: 45, maxVel: 100, periodTicks: 8));
                  }),
                  _macroTile(ctx, '渐入 (Fade In)', '力度从 20% 平滑渐强至 100%', () {
                    ctrl.runMacro((s, sel) => NbsMacros.fadeVelocity(s, sel, startVel: 20, endVel: 100));
                  }),
                  _macroTile(ctx, '渐出 (Fade Out)', '力度从 100% 平滑渐弱至 15%', () {
                    ctrl.runMacro((s, sel) => NbsMacros.fadeVelocity(s, sel, startVel: 100, endVel: 15));
                  }),
                  _macroTile(ctx, '批量设置力度/声像/音分', '自定义精确数值批量修改', () {
                    Navigator.pop(ctx);
                    _showBatchPropertyDialog(context, ctrl);
                  }, closeFirst: false),
                  _macroTile(ctx, '重置属性 (Reset Properties)', '恢复力度=100、声像=居中、音分=0', () {
                    ctrl.runMacro((s, sel) => NbsMacros.resetProperties(s, sel));
                  }),
                  _macroTile(ctx, '时间拉伸 2x (Expand)', '音符间距加倍（半速）', () {
                    ctrl.runTransformMacro((s, sel) => NbsMacros.scaleTiming(s, sel, 2.0));
                  }),
                  _macroTile(ctx, '时间压缩 0.5x (Compress)', '音符间距减半（倍速）', () {
                    ctrl.runTransformMacro((s, sel) => NbsMacros.scaleTiming(s, sel, 0.5));
                  }),
                  _macroTile(ctx, '倒放选区 (Reverse)', '按时间轴水平翻转音符顺序', () {
                    ctrl.runTransformMacro((s, sel) => NbsMacros.reverseSelection(s, sel));
                  }),
                  _macroTile(ctx, '折叠至原版 MC 2 八度', '将超音域音符按八度折叠至 F#3–F#5', () {
                    ctrl.runMacro((s, sel) => NbsMacros.foldToMinecraftRange(s, sel));
                  }),
                  _macroTile(ctx, '压缩空音层 (Compress Layers)', '移除空白音层并整理编号', () {
                    ctrl.compressLayers(packNotes: false);
                  }),
                  _macroTile(ctx, '紧凑打包所有音层 (Compact Pack)', '将所有音符向上紧贴排布以最少层数存放', () {
                    ctrl.compressLayers(packNotes: true);
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _macroTile(
    BuildContext ctx,
    String title,
    String subtitle,
    VoidCallback onTap, {
    bool closeFirst = true,
  }) {
    return ListTile(
      dense: true,
      title: Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.white60)),
      trailing: const Icon(Icons.chevron_right, size: 18, color: Colors.white38),
      onTap: () {
        if (closeFirst) Navigator.pop(ctx);
        onTap();
      },
    );
  }

  static Future<void> _showBatchPropertyDialog(BuildContext context, EditorController ctrl) async {
    int vel = 100;
    int pan = 100;
    int pitch = 0;
    int inst = ctrl.selectedInstrument;
    bool applyVel = false;
    bool applyPan = false;
    bool applyPitch = false;
    bool applyInst = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('批量设置音符属性', style: TextStyle(fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CheckboxListTile(
                  value: applyVel,
                  onChanged: (v) => setState(() => applyVel = v ?? false),
                  title: Text('力度: $vel%'),
                  dense: true,
                ),
                if (applyVel)
                  Slider(value: vel.toDouble(), min: 0, max: 100, onChanged: (v) => setState(() => vel = v.round())),
                CheckboxListTile(
                  value: applyPan,
                  onChanged: (v) => setState(() => applyPan = v ?? false),
                  title: Text('声像: $pan (100=居中)'),
                  dense: true,
                ),
                if (applyPan)
                  Slider(value: pan.toDouble(), min: 0, max: 200, onChanged: (v) => setState(() => pan = v.round())),
                CheckboxListTile(
                  value: applyPitch,
                  onChanged: (v) => setState(() => applyPitch = v ?? false),
                  title: Text('音分: $pitch cents'),
                  dense: true,
                ),
                if (applyPitch)
                  Slider(
                    value: pitch.toDouble(),
                    min: -1200,
                    max: 1200,
                    onChanged: (v) => setState(() => pitch = v.round()),
                  ),
                CheckboxListTile(
                  value: applyInst,
                  onChanged: (v) => setState(() => applyInst = v ?? false),
                  title: const Text('替换乐器'),
                  dense: true,
                ),
                if (applyInst)
                  DropdownButton<int>(
                    isExpanded: true,
                    value: inst,
                    items: ctrl.song.allInstruments
                        .map((i) => DropdownMenuItem(value: i.id, child: Text('${i.id}: ${i.zhName} (${i.name})')))
                        .toList(),
                    onChanged: (v) => setState(() => inst = v ?? 0),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () {
                ctrl.runMacro((s, sel) {
                  if (applyVel) NbsMacros.setVelocity(s, sel, vel);
                  if (applyPan) NbsMacros.setPanning(s, sel, pan);
                  if (applyPitch) NbsMacros.setPitch(s, sel, pitch);
                  if (applyInst) NbsMacros.changeInstrument(s, sel, inst);
                });
                Navigator.pop(ctx);
              },
              child: const Text('应用'),
            ),
          ],
        ),
      ),
    );
  }

  // 6. Custom Instruments & Sound Pack Manager Dialog
  static Future<void> showCustomInstrumentsDialog(
    BuildContext context,
    EditorController ctrl,
    PcmAudioEngine audio,
  ) async {
    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final song = ctrl.song;
          return AlertDialog(
            title: const Text('乐器与自定义音色管理', style: TextStyle(fontSize: 16)),
            content: SizedBox(
              width: double.maxFinite,
              height: 420,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('导入自定义乐器 (.wav)'),
                          onPressed: () async {
                            final picked = await NativeBridge.pickFile(extensions: ['.wav']);
                            if (picked == null) return;
                            final ok = audio.loadCustomWavBytes(picked.name, picked.bytes);
                            if (!ok) return;
                            final newId = song.vanillaInstrumentCount + song.customInstruments.length;
                            final baseName = picked.name.replaceAll(RegExp(r'\.wav$', caseSensitive: false), '');
                            ctrl.addCustomInstrument(NbsInstrument(
                              id: newId,
                              name: baseName,
                              zhName: baseName,
                              soundFile: picked.name,
                              isCustom: true,
                              color: const Color(0xFFBA68C8),
                              shortLabel: 'C${song.customInstruments.length + 1}',
                            ));
                            setState(() {});
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(
                      children: [
                        if (song.customInstruments.isNotEmpty) ...[
                          const Text('自定义乐器 (Custom Instruments)',
                              style: TextStyle(fontSize: 12, color: NbsTheme.accent)),
                          ...song.customInstruments.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final ci = entry.value;
                            return ListTile(
                              dense: true,
                              leading: CircleAvatar(radius: 10, backgroundColor: ci.color),
                              title: Text('${ci.name} (${ci.soundFile})', style: const TextStyle(fontSize: 12.5)),
                              subtitle: Text('基准音: ${NbsNote.keyToName(ci.keyOffset)}', style: const TextStyle(fontSize: 11)),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.play_arrow, size: 18),
                                    onPressed: () => audio.previewNote(instrument: ci.id, key: 45, song: song),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete_outline, size: 18, color: NbsTheme.outOfRangeRed),
                                    onPressed: () {
                                      ctrl.removeCustomInstrument(idx);
                                      setState(() {});
                                    },
                                  ),
                                ],
                              ),
                            );
                          }),
                          const Divider(),
                        ],
                        const Text('20 种原版音符盒乐器 (点击替换音色 .wav)',
                            style: TextStyle(fontSize: 12, color: Colors.white70)),
                        ...song.vanillaInstruments.map((inst) {
                          return ListTile(
                            dense: true,
                            leading: CircleAvatar(radius: 10, backgroundColor: inst.color),
                            title: Text('${inst.id}. ${inst.zhName} (${inst.name})',
                                style: const TextStyle(fontSize: 12.5)),
                            subtitle: Text('方块: ${inst.blockName} · ${inst.soundFile}',
                                style: const TextStyle(fontSize: 10.5, color: Colors.white54)),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.play_arrow, size: 18),
                                  onPressed: () => audio.previewNote(instrument: inst.id, key: 45, song: song),
                                ),
                                IconButton(
                                  tooltip: '替换此音色 (.wav)',
                                  icon: const Icon(Icons.upload_file, size: 18, color: NbsTheme.accent),
                                  onPressed: () async {
                                    final picked = await NativeBridge.pickFile(extensions: ['.wav']);
                                    if (picked != null) {
                                      audio.replaceVanillaSound(inst.id, picked.bytes);
                                      if (ctx.mounted) {
                                        ScaffoldMessenger.of(ctx).showSnackBar(
                                          SnackBar(content: Text('已替换 ${inst.zhName} 音色为 ${picked.name}')),
                                        );
                                      }
                                    }
                                  },
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('完成')),
            ],
          );
        },
      ),
    );
  }

  // 7. MIDI Import Wizard Dialog (Full Track/Instrument/Tempo/Octave Mapping!)
  static Future<NbsSong?> showMidiImportWizard(
    BuildContext context,
    ParsedMidi midi,
    String fileName,
  ) async {
    final options = MidiCodec.defaultImportOptions(midi);
    final vanilla = NbsInstrument.defaultVanillaInstruments();

    return showDialog<NbsSong>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('MIDI 导入向导: $fileName', style: const TextStyle(fontSize: 15)),
          content: SizedBox(
            width: double.maxFinite,
            height: 450,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '原始 BPM: ${midi.bpm.toStringAsFixed(1)} · 拍号 ${midi.timeSigNum}/${midi.timeSigDen} · ${midi.tracks.length} 轨道',
                  style: const TextStyle(fontSize: 12, color: Colors.white70),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text('目标速度: ${options.targetTps.toStringAsFixed(2)} t/s', style: const TextStyle(fontSize: 12)),
                    Expanded(
                      child: Slider(
                        value: options.targetTps.clamp(2.5, 40.0),
                        min: 2.5,
                        max: 40.0,
                        divisions: 150,
                        onChanged: (v) => setState(() => options.targetTps = v),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('折叠音高至 MC 原版 2 八度 (F#3–F#5)', style: TextStyle(fontSize: 12.5)),
                  value: options.foldToMinecraftRange,
                  onChanged: (v) => setState(() => options.foldToMinecraftRange = v),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('导入力度 (Velocity) 与打击乐通道', style: TextStyle(fontSize: 12.5)),
                  value: options.importVelocity,
                  onChanged: (v) => setState(() => options.importVelocity = v),
                ),
                const Divider(),
                const Text('轨道映射 (Track Mapping):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                Expanded(
                  child: ListView.builder(
                    itemCount: midi.tracks.length,
                    itemBuilder: (ctx, i) {
                      final tr = midi.tracks[i];
                      final cfg = options.trackConfigs[tr.index]!;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Checkbox(
                              value: cfg.enabled,
                              onChanged: (v) => setState(() => cfg.enabled = v ?? true),
                            ),
                            Expanded(
                              flex: 2,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(tr.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12)),
                                  Text('${tr.notes.length} 音符${tr.isPercussion ? " (鼓组)" : ""}',
                                      style: const TextStyle(fontSize: 10, color: Colors.white54)),
                                ],
                              ),
                            ),
                            Expanded(
                              flex: 2,
                              child: DropdownButton<int>(
                                isExpanded: true,
                                value: cfg.nbsInstrument,
                                items: vanilla
                                    .map((inst) => DropdownMenuItem(
                                          value: inst.id,
                                          child: Text(inst.zhName, style: const TextStyle(fontSize: 11)),
                                        ))
                                    .toList(),
                                onChanged: (v) => setState(() => cfg.nbsInstrument = v ?? 0),
                              ),
                            ),
                            SizedBox(
                              width: 52,
                              child: DropdownButton<int>(
                                isExpanded: true,
                                value: cfg.octaveShift,
                                items: [-2, -1, 0, 1, 2]
                                    .map((o) => DropdownMenuItem(
                                          value: o,
                                          child: Text('${o >= 0 ? "+$o" : "$o"}八', style: const TextStyle(fontSize: 10)),
                                        ))
                                    .toList(),
                                onChanged: (v) => setState(() => cfg.octaveShift = v ?? 0),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () {
                final song = MidiCodec.convertToNbs(midi, options, fileName: fileName);
                Navigator.pop(ctx, song);
              },
              child: const Text('导入歌曲'),
            ),
          ],
        ),
      ),
    );
  }

  // 8. Minecraft Datapack Export Wizard
  static Future<DatapackExportOptions?> showDatapackExportDialog(
    BuildContext context,
    NbsSong song,
  ) async {
    final nsC = TextEditingController(
      text: song.songName.isEmpty
          ? 'nbs_song'
          : song.songName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '_'),
    );
    bool modern121 = true;
    bool stereo = true;
    bool loop = song.loop;
    bool extendedOctave = false;
    String source = 'record';

    return showDialog<DatapackExportOptions>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('导出 Minecraft 数据包 (.zip)', style: TextStyle(fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nsC, decoration: const InputDecoration(labelText: '命名空间 (Namespace)')),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Minecraft 1.21+ 格式 (pack_format 48)'),
                  subtitle: const Text('关闭则导出 1.20.4 兼容格式', style: TextStyle(fontSize: 11)),
                  value: modern121,
                  onChanged: (v) => setState(() => modern121 = v),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('立体声空间定位 (Stereo ^dx ^ ^)'),
                  value: stereo,
                  onChanged: (v) => setState(() => stereo = v),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('启用扩展八度资源包音轨映射'),
                  value: extendedOctave,
                  onChanged: (v) => setState(() => extendedOctave = v),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('游戏内自动循环播放'),
                  value: loop,
                  onChanged: (v) => setState(() => loop = v),
                ),
                Row(
                  children: [
                    const Text('声音通道: '),
                    const Spacer(),
                    DropdownButton<String>(
                      value: source,
                      items: const [
                        DropdownMenuItem(value: 'record', child: Text('唱片机 (record)')),
                        DropdownMenuItem(value: 'master', child: Text('主音量 (master)')),
                        DropdownMenuItem(value: 'music', child: Text('音乐 (music)')),
                      ],
                      onChanged: (v) => setState(() => source = v ?? 'record'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: () => Navigator.pop(
                ctx,
                DatapackExportOptions(
                  namespace: nsC.text,
                  soundSource: source,
                  modernMc121: modern121,
                  enableLoop: loop,
                  useStereoPositioning: stereo,
                  includeExtendedOctaveMap: extendedOctave,
                ),
              ),
              child: const Text('导出 ZIP'),
            ),
          ],
        ),
      ),
    );
  }

  // 9. Settings Dialog
  static Future<void> showSettingsDialog(
    BuildContext context,
    EditorController ctrl,
    PcmAudioEngine audio,
  ) async {
    final platformInfo = await NativeBridge.getPlatformInfo();
    if (!context.mounted) return;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('偏好设置 / Preferences', style: TextStyle(fontSize: 16)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('运行平台: $platformInfo', style: const TextStyle(fontSize: 11.5, color: NbsTheme.accent)),
                const Divider(),
                Text('主音量: ${(ctrl.masterVolume * 100).round()}%'),
                Slider(
                  value: ctrl.masterVolume,
                  min: 0.0,
                  max: 1.5,
                  onChanged: (v) {
                    ctrl.setMasterVolume(v);
                    audio.configure(masterVolume: v);
                    setState(() {});
                  },
                ),
                Text('最大复音数 (黑乐谱性能调节): ${ctrl.maxPolyphony}'),
                Slider(
                  value: ctrl.maxPolyphony.toDouble(),
                  min: 32,
                  max: 1024,
                  divisions: 31,
                  onChanged: (v) {
                    ctrl.setMaxPolyphony(v.round());
                    audio.configure(maxPolyphony: v.round());
                    setState(() {});
                  },
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('播放时自动跟随滚动'),
                  value: ctrl.autoScroll,
                  onChanged: (_) {
                    ctrl.toggleAutoScroll();
                    setState(() {});
                  },
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('音符块显示音名标签 (如 F#4)'),
                  value: ctrl.showNoteLabels,
                  onChanged: (_) {
                    ctrl.toggleShowNoteLabels();
                    setState(() {});
                  },
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('红框高亮超出 MC 原版 2 八度音符'),
                  value: ctrl.highlightOutOfRange,
                  onChanged: (_) {
                    ctrl.toggleHighlightOutOfRange();
                    setState(() {});
                  },
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('关闭')),
          ],
        ),
      ),
    );
  }
}
