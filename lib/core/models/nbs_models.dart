import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Represents a Minecraft Note Block instrument (vanilla 0-19 or custom 20+).
class NbsInstrument {
  final int id;
  String name;
  String zhName;
  String soundFile;
  String mcSoundId;
  String blockName;
  int keyOffset; // Default 45 (F#4)
  bool pressKey;
  final bool isCustom;
  Color color;
  String shortLabel;

  NbsInstrument({
    required this.id,
    required this.name,
    this.zhName = '',
    required this.soundFile,
    this.mcSoundId = 'block.note_block.harp',
    this.blockName = 'Air / Dirt',
    this.keyOffset = 45,
    this.pressKey = true,
    this.isCustom = false,
    this.color = const Color(0xFF4FC3F7),
    this.shortLabel = 'HRP',
  });

  NbsInstrument copy() => NbsInstrument(
        id: id,
        name: name,
        zhName: zhName,
        soundFile: soundFile,
        mcSoundId: mcSoundId,
        blockName: blockName,
        keyOffset: keyOffset,
        pressKey: pressKey,
        isCustom: isCustom,
        color: color,
        shortLabel: shortLabel,
      );

  static const int vanillaCountV5 = 16;
  static const int vanillaCountV6 = 20;

  /// All 20 official OpenNBS v6 vanilla instruments (IDs 0..19).
  static List<NbsInstrument> defaultVanillaInstruments() => [
        NbsInstrument(
          id: 0,
          name: 'Harp',
          zhName: '竖琴/钢琴',
          soundFile: 'harp.wav',
          mcSoundId: 'block.note_block.harp',
          blockName: 'Any / Dirt',
          color: const Color(0xFF2196F3),
          shortLabel: 'HRP',
        ),
        NbsInstrument(
          id: 1,
          name: 'Double Bass',
          zhName: '低音提琴',
          soundFile: 'dbass.wav',
          mcSoundId: 'block.note_block.bass',
          blockName: 'Wood / Planks',
          color: const Color(0xFF4CAF50),
          shortLabel: 'BAS',
        ),
        NbsInstrument(
          id: 2,
          name: 'Bass Drum',
          zhName: '底鼓',
          soundFile: 'bdrum.wav',
          mcSoundId: 'block.note_block.basedrum',
          blockName: 'Stone',
          pressKey: false,
          color: const Color(0xFFE53935),
          shortLabel: 'BDM',
        ),
        NbsInstrument(
          id: 3,
          name: 'Snare Drum',
          zhName: '军鼓',
          soundFile: 'sdrum.wav',
          mcSoundId: 'block.note_block.snare',
          blockName: 'Sand',
          pressKey: false,
          color: const Color(0xFFFFEB3B),
          shortLabel: 'SNR',
        ),
        NbsInstrument(
          id: 4,
          name: 'Click',
          zhName: '敲击/踩镲',
          soundFile: 'click.wav',
          mcSoundId: 'block.note_block.hat',
          blockName: 'Glass',
          pressKey: false,
          color: const Color(0xFFEC407A),
          shortLabel: 'CLK',
        ),
        NbsInstrument(
          id: 5,
          name: 'Guitar',
          zhName: '吉他',
          soundFile: 'guitar.wav',
          mcSoundId: 'block.note_block.guitar',
          blockName: 'Wool',
          color: const Color(0xFF8D6E63),
          shortLabel: 'GTR',
        ),
        NbsInstrument(
          id: 6,
          name: 'Flute',
          zhName: '长笛',
          soundFile: 'flute.wav',
          mcSoundId: 'block.note_block.flute',
          blockName: 'Clay',
          color: const Color(0xFFFFCA28),
          shortLabel: 'FLT',
        ),
        NbsInstrument(
          id: 7,
          name: 'Bell',
          zhName: '钟琴',
          soundFile: 'bell.wav',
          mcSoundId: 'block.note_block.bell',
          blockName: 'Gold Block',
          color: const Color(0xFFAB47BC),
          shortLabel: 'BEL',
        ),
        NbsInstrument(
          id: 8,
          name: 'Chime',
          zhName: '冰铃',
          soundFile: 'icechime.wav',
          mcSoundId: 'block.note_block.chime',
          blockName: 'Packed Ice',
          color: const Color(0xFF26C6DA),
          shortLabel: 'CHM',
        ),
        NbsInstrument(
          id: 9,
          name: 'Xylophone',
          zhName: '木琴',
          soundFile: 'xylobone.wav',
          mcSoundId: 'block.note_block.xylophone',
          blockName: 'Bone Block',
          color: const Color(0xFFECEFF1),
          shortLabel: 'XYL',
        ),
        NbsInstrument(
          id: 10,
          name: 'Iron Xylophone',
          zhName: '铁琴',
          soundFile: 'iron_xylophone.wav',
          mcSoundId: 'block.note_block.iron_xylophone',
          blockName: 'Iron Block',
          color: const Color(0xFF90A4AE),
          shortLabel: 'IRX',
        ),
        NbsInstrument(
          id: 11,
          name: 'Cow Bell',
          zhName: '牛铃',
          soundFile: 'cow_bell.wav',
          mcSoundId: 'block.note_block.cow_bell',
          blockName: 'Soul Sand',
          color: const Color(0xFF795548),
          shortLabel: 'CWB',
        ),
        NbsInstrument(
          id: 12,
          name: 'Didgeridoo',
          zhName: '迪吉里杜管',
          soundFile: 'didgeridoo.wav',
          mcSoundId: 'block.note_block.didgeridoo',
          blockName: 'Pumpkin',
          color: const Color(0xFFFF7043),
          shortLabel: 'DDG',
        ),
        NbsInstrument(
          id: 13,
          name: 'Bit',
          zhName: '芯片/方波',
          soundFile: 'bit.wav',
          mcSoundId: 'block.note_block.bit',
          blockName: 'Emerald Block',
          color: const Color(0xFF00E676),
          shortLabel: 'BIT',
        ),
        NbsInstrument(
          id: 14,
          name: 'Banjo',
          zhName: '班卓琴',
          soundFile: 'banjo.wav',
          mcSoundId: 'block.note_block.banjo',
          blockName: 'Hay Bale',
          color: const Color(0xFFD4E157),
          shortLabel: 'BNJ',
        ),
        NbsInstrument(
          id: 15,
          name: 'Pling',
          zhName: '电钢琴',
          soundFile: 'pling.wav',
          mcSoundId: 'block.note_block.pling',
          blockName: 'Glowstone',
          color: const Color(0xFFFFD54F),
          shortLabel: 'PLN',
        ),
        NbsInstrument(
          id: 16,
          name: 'Trumpet',
          zhName: '铜小号',
          soundFile: 'trumpet.wav',
          mcSoundId: 'block.note_block.trumpet',
          blockName: 'Block of Copper',
          color: const Color(0xFFE67E22),
          shortLabel: 'TRP',
        ),
        NbsInstrument(
          id: 17,
          name: 'Exposed Trumpet',
          zhName: '斑驳小号',
          soundFile: 'trumpet_exposed.wav',
          mcSoundId: 'block.note_block.trumpet_exposed',
          blockName: 'Exposed Copper',
          color: const Color(0xFFBC8F6F),
          shortLabel: 'TRE',
        ),
        NbsInstrument(
          id: 18,
          name: 'Weathered Trumpet',
          zhName: '锈蚀小号',
          soundFile: 'trumpet_weathered.wav',
          mcSoundId: 'block.note_block.trumpet_weathered',
          blockName: 'Weathered Copper',
          color: const Color(0xFF66BB9A),
          shortLabel: 'TRW',
        ),
        NbsInstrument(
          id: 19,
          name: 'Oxidized Trumpet',
          zhName: '氧化小号',
          soundFile: 'trumpet_oxidized.wav',
          mcSoundId: 'block.note_block.trumpet_oxidized',
          blockName: 'Oxidized Copper',
          color: const Color(0xFF26A69A),
          shortLabel: 'TRO',
        ),
      ];
}

/// A single Note Block placed at a specific tick and layer.
class NbsNote {
  int instrument;
  int key; // 0..87 (A0..C8). Minecraft vanilla 2-octave range is 33..57 (F#3..F#5)
  int velocity; // 0..100
  int panning; // 0..200 (0=2 blocks right/left depending on spec; OpenNBS: 0=left, 100=center, 200=right)
  int pitch; // Fine pitch in cents (-1200..+1200, stored as int16 in NBS v4+)

  NbsNote({
    required this.instrument,
    required this.key,
    this.velocity = 100,
    this.panning = 100,
    this.pitch = 0,
  });

  NbsNote copy() => NbsNote(
        instrument: instrument,
        key: key,
        velocity: velocity,
        panning: panning,
        pitch: pitch,
      );

  /// Whether this note lies inside Minecraft's native 2-octave note block range (F#3..F#5).
  bool get isInMinecraftRange => key >= 33 && key <= 57;

  /// Computes playback frequency multiplier relative to base key (default 45 = F#4).
  double pitchMultiplier([int baseKey = 45]) {
    final semitones = (key - baseKey) + (pitch / 100.0);
    return math.pow(2.0, semitones / 12.0).toDouble();
  }

  static const List<String> _noteNames = [
    'A', 'A#', 'B', 'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#'
  ];

  static String keyToName(int key) {
    final clamped = key.clamp(0, 87);
    final noteName = _noteNames[clamped % 12];
    final octave = (clamped + 9) ~/ 12;
    return '$noteName$octave';
  }

  static bool isBlackKey(int key) {
    final m = key % 12;
    return m == 1 || m == 4 || m == 6 || m == 9 || m == 11;
  }

  /// Convert NBS key (0=A0..87=C8) to MIDI note number (21=A0..108=C8).
  static int keyToMidi(int key) => (key + 21).clamp(0, 127);

  /// Convert MIDI note number (21..108) to NBS key (0..87).
  static int midiToKey(int midi) => (midi - 21).clamp(0, 87);
}

/// A horizontal layer (track) in the Note Block Studio timeline.
class NbsLayer {
  String name;
  int lock; // 0 = normal, 1 = locked (muted), 2 = solo (OpenNBS v4+ spec)
  int volume; // 0..100
  int stereo; // 0..200 (0=left, 100=center, 200=right)

  NbsLayer({
    this.name = '',
    this.lock = 0,
    this.volume = 100,
    this.stereo = 100,
  });

  bool get isMuted => lock == 1;
  bool get isSolo => lock == 2;

  set isMuted(bool v) {
    if (v) {
      lock = 1;
    } else if (lock == 1) {
      lock = 0;
    }
  }

  set isSolo(bool v) {
    if (v) {
      lock = 2;
    } else if (lock == 2) {
      lock = 0;
    }
  }

  NbsLayer copy() => NbsLayer(
        name: name,
        lock: lock,
        volume: volume,
        stereo: stereo,
      );
}

/// Coordinate key for note selection.
class NoteCoord {
  final int tick;
  final int layer;

  const NoteCoord(this.tick, this.layer);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NoteCoord && tick == other.tick && layer == other.layer;

  @override
  int get hashCode => tick * 65537 + layer;
}

/// Complete Open Note Block Studio song model (supports NBS v0..v6).
class NbsSong {
  int version; // 0..6
  int vanillaInstrumentCount; // 16 for v5, 20 for v6
  String songName;
  String songAuthor;
  String originalAuthor;
  String description;
  int tempo; // ticks/sec * 100 (e.g. 1000 = 10.00 t/s)
  bool autoSave;
  int autoSaveDuration; // minutes
  int timeSignature; // 2..8 (x/4)
  int minutesSpent;
  int leftClicks;
  int rightClicks;
  int noteBlocksAdded;
  int noteBlocksRemoved;
  String midiSchematicFileName;
  bool loop;
  int maxLoopCount; // 0 = infinite
  int loopStartTick;

  /// Sparse column storage: tick -> (layer -> NbsNote).
  /// Enables O(1) lookup, O(1) tick playback, and fast viewport rendering for Black MIDI.
  final Map<int, Map<int, NbsNote>> columns;
  final List<NbsLayer> layers;
  final List<NbsInstrument> customInstruments;
  final List<NbsInstrument> vanillaInstruments;
  final Map<int, String> markers; // tick -> bookmark label

  NbsSong({
    this.version = 5,
    this.vanillaInstrumentCount = 20,
    this.songName = '',
    this.songAuthor = '',
    this.originalAuthor = '',
    this.description = '',
    this.tempo = 1000,
    this.autoSave = false,
    this.autoSaveDuration = 10,
    this.timeSignature = 4,
    this.minutesSpent = 0,
    this.leftClicks = 0,
    this.rightClicks = 0,
    this.noteBlocksAdded = 0,
    this.noteBlocksRemoved = 0,
    this.midiSchematicFileName = '',
    this.loop = false,
    this.maxLoopCount = 0,
    this.loopStartTick = 0,
    Map<int, Map<int, NbsNote>>? columns,
    List<NbsLayer>? layers,
    List<NbsInstrument>? customInstruments,
    Map<int, String>? markers,
  })  : columns = columns ?? <int, Map<int, NbsNote>>{},
        layers = layers ??
            List<NbsLayer>.generate(
              16,
              (i) => NbsLayer(name: 'Layer ${i + 1}'),
            ),
        customInstruments = customInstruments ?? <NbsInstrument>[],
        vanillaInstruments = NbsInstrument.defaultVanillaInstruments(),
        markers = markers ?? <int, String>{};

  double get ticksPerSecond => (tempo / 100.0).clamp(0.25, 120.0);
  double get bpm => ticksPerSecond * 15.0; // 4 ticks per beat standard in NBS

  int get songLength {
    if (columns.isEmpty) return 0;
    int maxT = 0;
    for (final t in columns.keys) {
      if (t > maxT && (columns[t]?.isNotEmpty ?? false)) {
        maxT = t;
      }
    }
    return maxT;
  }

  int get layerCount => layers.length;

  int get totalNotes {
    int c = 0;
    for (final col in columns.values) {
      c += col.length;
    }
    return c;
  }

  Duration get duration {
    final len = songLength;
    if (len == 0) return Duration.zero;
    return Duration(milliseconds: ((len / ticksPerSecond) * 1000).round());
  }

  bool get hasAnySolo => layers.any((l) => l.isSolo);

  bool isLayerAudible(int layerIdx) {
    if (layerIdx < 0 || layerIdx >= layers.length) return true;
    final l = layers[layerIdx];
    if (hasAnySolo) return l.isSolo;
    return !l.isMuted;
  }

  NbsInstrument getInstrument(int id) {
    final vc = vanillaInstrumentCount;
    if (id >= 0 && id < vc && id < vanillaInstruments.length) {
      return vanillaInstruments[id];
    }
    final customIdx = id - vc;
    if (customIdx >= 0 && customIdx < customInstruments.length) {
      return customInstruments[customIdx];
    }
    if (id >= 0 && id < vanillaInstruments.length) {
      return vanillaInstruments[id];
    }
    return vanillaInstruments[0];
  }

  List<NbsInstrument> get allInstruments {
    final vc = vanillaInstrumentCount.clamp(16, vanillaInstruments.length);
    return [
      ...vanillaInstruments.take(vc),
      ...customInstruments,
    ];
  }

  NbsNote? getNote(int tick, int layer) => columns[tick]?[layer];

  void setNote(int tick, int layer, NbsNote note) {
    if (tick < 0 || layer < 0) return;
    while (layers.length <= layer) {
      layers.add(NbsLayer(name: 'Layer ${layers.length + 1}'));
    }
    final col = columns.putIfAbsent(tick, () => <int, NbsNote>{});
    if (!col.containsKey(layer)) {
      noteBlocksAdded++;
    }
    col[layer] = note;
  }

  bool removeNote(int tick, int layer) {
    final col = columns[tick];
    if (col == null) return false;
    final removed = col.remove(layer);
    if (col.isEmpty) {
      columns.remove(tick);
    }
    if (removed != null) {
      noteBlocksRemoved++;
      return true;
    }
    return false;
  }

  /// Auto-determine whether this song requires NBS v6 (instruments 16..19).
  bool get usesV6Instruments {
    for (final col in columns.values) {
      for (final n in col.values) {
        if (n.instrument >= 16 && n.instrument < 20) return true;
      }
    }
    return false;
  }

  NbsSong deepCopy() {
    final newCols = <int, Map<int, NbsNote>>{};
    for (final entry in columns.entries) {
      final colCopy = <int, NbsNote>{};
      for (final ne in entry.value.entries) {
        colCopy[ne.key] = ne.value.copy();
      }
      newCols[entry.key] = colCopy;
    }
    return NbsSong(
      version: version,
      vanillaInstrumentCount: vanillaInstrumentCount,
      songName: songName,
      songAuthor: songAuthor,
      originalAuthor: originalAuthor,
      description: description,
      tempo: tempo,
      autoSave: autoSave,
      autoSaveDuration: autoSaveDuration,
      timeSignature: timeSignature,
      minutesSpent: minutesSpent,
      leftClicks: leftClicks,
      rightClicks: rightClicks,
      noteBlocksAdded: noteBlocksAdded,
      noteBlocksRemoved: noteBlocksRemoved,
      midiSchematicFileName: midiSchematicFileName,
      loop: loop,
      maxLoopCount: maxLoopCount,
      loopStartTick: loopStartTick,
      columns: newCols,
      layers: layers.map((l) => l.copy()).toList(),
      customInstruments: customInstruments.map((c) => c.copy()).toList(),
      markers: Map<int, String>.from(markers),
    );
  }
}

/// Statistics and vanilla Minecraft compatibility report (mirrors OpenNBS Song Stats & Compatibility).
class SongCompatibilityReport {
  final int totalNotes;
  final int outOfRangeNotes;
  final int finePitchNotes;
  final int customInstrumentNotes;
  final int v6TrumpetNotes;
  final bool nonStandardTempo;
  final int maxSimultaneousNotes;
  final Map<int, int> instrumentHistogram;

  const SongCompatibilityReport({
    required this.totalNotes,
    required this.outOfRangeNotes,
    required this.finePitchNotes,
    required this.customInstrumentNotes,
    required this.v6TrumpetNotes,
    required this.nonStandardTempo,
    required this.maxSimultaneousNotes,
    required this.instrumentHistogram,
  });

  bool get isVanillaRedstoneCompatible =>
      outOfRangeNotes == 0 &&
      finePitchNotes == 0 &&
      customInstrumentNotes == 0 &&
      !nonStandardTempo;

  static SongCompatibilityReport analyze(NbsSong song) {
    int total = 0;
    int outOfRange = 0;
    int finePitch = 0;
    int customInst = 0;
    int v6Trumpet = 0;
    int maxSim = 0;
    final hist = <int, int>{};

    for (final col in song.columns.values) {
      if (col.length > maxSim) maxSim = col.length;
      for (final n in col.values) {
        total++;
        hist[n.instrument] = (hist[n.instrument] ?? 0) + 1;
        if (!n.isInMinecraftRange) outOfRange++;
        if (n.pitch != 0) finePitch++;
        if (n.instrument >= song.vanillaInstrumentCount) {
          customInst++;
        } else if (n.instrument >= 16 && n.instrument < 20) {
          v6Trumpet++;
        }
      }
    }

    // Minecraft redstone repeaters natively run at 2.5, 5, 10, or 20 t/s
    final tps = song.ticksPerSecond;
    final stdTempo = (tps - 2.5).abs() < 0.01 ||
        (tps - 5.0).abs() < 0.01 ||
        (tps - 10.0).abs() < 0.01 ||
        (tps - 20.0).abs() < 0.01;

    return SongCompatibilityReport(
      totalNotes: total,
      outOfRangeNotes: outOfRange,
      finePitchNotes: finePitch,
      customInstrumentNotes: customInst,
      v6TrumpetNotes: v6Trumpet,
      nonStandardTempo: !stdTempo,
      maxSimultaneousNotes: maxSim,
      instrumentHistogram: hist,
    );
  }
}
