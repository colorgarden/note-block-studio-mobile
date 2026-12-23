import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import '../models/nbs_models.dart';

class MidiNoteEvent {
  final int startTick;
  final int durationTicks;
  final int channel;
  final int midiNote;
  final int velocity;
  final int program;

  MidiNoteEvent({
    required this.startTick,
    required this.durationTicks,
    required this.channel,
    required this.midiNote,
    required this.velocity,
    required this.program,
  });
}

class MidiTrackInfo {
  final int index;
  final String name;
  final int primaryChannel;
  final int primaryProgram;
  final bool isPercussion;
  final List<MidiNoteEvent> notes;

  MidiTrackInfo({
    required this.index,
    required this.name,
    required this.primaryChannel,
    required this.primaryProgram,
    required this.isPercussion,
    required this.notes,
  });
}

class ParsedMidi {
  final int ticksPerQuarter;
  final int initialTempoMicros; // microseconds per quarter note (default 500000 = 120 BPM)
  final int timeSigNum;
  final int timeSigDen;
  final List<MidiTrackInfo> tracks;

  ParsedMidi({
    required this.ticksPerQuarter,
    required this.initialTempoMicros,
    required this.timeSigNum,
    required this.timeSigDen,
    required this.tracks,
  });

  double get bpm => 60000000.0 / math.max(1, initialTempoMicros);
}

class MidiTrackImportConfig {
  bool enabled;
  int nbsInstrument; // 0..19
  int octaveShift; // -3..+3

  MidiTrackImportConfig({
    this.enabled = true,
    this.nbsInstrument = 0,
    this.octaveShift = 0,
  });
}

class MidiImportOptions {
  double targetTps; // e.g. 10.0, 20.0
  bool foldToMinecraftRange; // fold into F#3..F#5 (33..57)
  bool importVelocity;
  bool importPercussion;
  int maxLayersPerTrack;
  final Map<int, MidiTrackImportConfig> trackConfigs;

  MidiImportOptions({
    this.targetTps = 10.0,
    this.foldToMinecraftRange = false,
    this.importVelocity = true,
    this.importPercussion = true,
    this.maxLayersPerTrack = 8,
    Map<int, MidiTrackImportConfig>? trackConfigs,
  }) : trackConfigs = trackConfigs ?? <int, MidiTrackImportConfig>{};
}

/// Complete Standard MIDI File (SMF Type 0 / 1) Importer & Exporter matching OpenNBS.
class MidiCodec {
  /// Maps General MIDI program (0..127) to the closest OpenNBS v6 vanilla instrument (0..19).
  static int gmProgramToNbsInstrument(int program, {bool isPercussion = false}) {
    if (isPercussion) return 2; // Bass drum default (individual drum keys mapped below)
    if (program <= 3) return 0; // Acoustic Piano -> Harp
    if (program <= 7) return 15; // Electric Piano / Harpsichord -> Pling
    if (program == 8 || program == 11) return 10; // Celesta / Vibraphone -> Iron Xylophone
    if (program == 9 || program == 14) return 7; // Glockenspiel / Tubular Bells -> Bell
    if (program == 10) return 8; // Music Box -> Chime
    if (program == 12 || program == 13) return 9; // Marimba / Xylophone -> Xylophone
    if (program >= 16 && program <= 23) return 12; // Organ -> Didgeridoo
    if (program >= 24 && program <= 31) return 5; // Guitar -> Guitar
    if (program >= 32 && program <= 39) return 1; // Bass -> Double Bass
    if (program >= 40 && program <= 55) return 0; // Strings / Ensemble -> Harp
    if (program >= 56 && program <= 63) return 16; // Brass / Trumpet -> Trumpet (v6!)
    if (program >= 64 && program <= 79) return 6; // Reeds / Pipe / Flute -> Flute
    if (program >= 80 && program <= 87) return 13; // Synth Lead -> Bit
    if (program == 105) return 14; // Banjo -> Banjo
    if (program >= 112 && program <= 119) return 11; // Percussion -> Cow Bell
    return 0;
  }

  /// Maps GM Drum Note (Channel 10) to NBS Percussion Instrument (Bass Drum / Snare / Click / Cow Bell).
  static ({int instrument, int key}) gmPercussionToNbs(int midiNote) {
    switch (midiNote) {
      case 35:
      case 36:
        return (instrument: 2, key: 39); // Kick -> Bass Drum
      case 38:
      case 40:
      case 37:
      case 39:
        return (instrument: 3, key: 45); // Snare / Clap -> Snare Drum
      case 42:
      case 44:
      case 46:
      case 49:
      case 51:
        return (instrument: 4, key: 48); // Hi-Hat / Cymbal -> Click
      case 56:
        return (instrument: 11, key: 45); // Cowbell -> Cow Bell
      default:
        return (instrument: 3, key: 42);
    }
  }

  /// Maps NBS Instrument (0..19) back to General MIDI Program for MIDI Export.
  static int nbsInstrumentToGmProgram(int inst) {
    const map = [
      0,  // 0 Harp -> Acoustic Grand Piano
      32, // 1 Double Bass -> Acoustic Bass
      118,// 2 Bass Drum -> Synth Drum
      118,// 3 Snare
      115,// 4 Click -> Woodblock
      25, // 5 Guitar -> Acoustic Guitar
      73, // 6 Flute -> Flute
      14, // 7 Bell -> Tubular Bells
      10, // 8 Chime -> Music Box
      13, // 9 Xylophone -> Xylophone
      11, // 10 Iron Xylophone -> Vibraphone
      113,// 11 Cow Bell -> Agogo
      19, // 12 Didgeridoo -> Church Organ
      80, // 13 Bit -> Lead 1 (square)
      105,// 14 Banjo -> Banjo
      4,  // 15 Pling -> Electric Piano 1
      56, // 16 Trumpet -> Trumpet
      59, // 17 Exposed Trumpet -> Muted Trumpet
      60, // 18 Weathered Trumpet -> French Horn
      57, // 19 Oxidized Trumpet -> Trombone
    ];
    if (inst >= 0 && inst < map.length) return map[inst];
    return 0;
  }

  /// Parses an SMF (.mid) binary into tracks and tempo info for the MIDI Import Wizard.
  static ParsedMidi parseMidi(Uint8List bytes) {
    final bd = ByteData.sublistView(bytes);
    if (bytes.length < 14 || String.fromCharCodes(bytes.sublist(0, 4)) != 'MThd') {
      throw const FormatException('Invalid MIDI header (missing MThd)');
    }
    final headerLen = bd.getUint32(4, Endian.big);
    final trackCount = bd.getUint16(10, Endian.big);
    final division = bd.getUint16(12, Endian.big);
    final ticksPerQuarter = (division & 0x8000) == 0 ? math.max(1, division) : 480;

    int offset = 8 + headerLen;
    int initialTempo = 500000;
    bool foundTempo = false;
    int timeSigNum = 4;
    int timeSigDen = 4;
    final tracks = <MidiTrackInfo>[];

    for (int t = 0; t < trackCount && offset + 8 <= bytes.length; t++) {
      final chunkId = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      final chunkLen = bd.getUint32(offset + 4, Endian.big);
      offset += 8;
      final trackEnd = math.min(bytes.length, offset + chunkLen);
      if (chunkId != 'MTrk') {
        offset = trackEnd;
        continue;
      }

      int absTick = 0;
      int runningStatus = 0;
      String trackName = 'Track ${t + 1}';
      final channelPrograms = List<int>.filled(16, 0);
      final activeNotes = <int, ({int startTick, int vel, int prog})>{};
      final notes = <MidiNoteEvent>[];
      final channelCounts = List<int>.filled(16, 0);

      int p = offset;
      while (p < trackEnd) {
        final vlq = _readVlq(bytes, p, trackEnd);
        absTick += vlq.value;
        p = vlq.nextOffset;
        if (p >= trackEnd) break;

        int status = bytes[p];
        if (status < 0x80) {
          status = runningStatus;
        } else {
          p++;
          if (status < 0xF0) runningStatus = status;
        }

        if (status == 0xFF) {
          // Meta event
          if (p >= trackEnd) break;
          final metaType = bytes[p++];
          final lenRes = _readVlq(bytes, p, trackEnd);
          p = lenRes.nextOffset;
          final metaEnd = math.min(trackEnd, p + lenRes.value);
          if (metaType == 0x03 && metaEnd > p) {
            trackName = utf8.decode(bytes.sublist(p, metaEnd), allowMalformed: true).trim();
          } else if (metaType == 0x51 && metaEnd - p >= 3 && !foundTempo) {
            initialTempo = (bytes[p] << 16) | (bytes[p + 1] << 8) | bytes[p + 2];
            foundTempo = true;
          } else if (metaType == 0x58 && metaEnd - p >= 2) {
            timeSigNum = bytes[p];
            timeSigDen = 1 << bytes[p + 1];
          }
          p = metaEnd;
        } else if (status == 0xF0 || status == 0xF7) {
          final lenRes = _readVlq(bytes, p, trackEnd);
          p = math.min(trackEnd, lenRes.nextOffset + lenRes.value);
        } else {
          final cmd = status & 0xF0;
          final ch = status & 0x0F;
          if (cmd == 0xC0) {
            if (p < trackEnd) channelPrograms[ch] = bytes[p++];
          } else if (cmd == 0xD0) {
            if (p < trackEnd) p++;
          } else if (cmd == 0x80 || cmd == 0x90) {
            if (p + 2 > trackEnd) break;
            final noteNum = bytes[p++];
            final vel = bytes[p++];
            final mapKey = (ch << 8) | noteNum;
            if (cmd == 0x90 && vel > 0) {
              channelCounts[ch]++;
              activeNotes[mapKey] = (startTick: absTick, vel: vel, prog: channelPrograms[ch]);
            } else {
              final started = activeNotes.remove(mapKey);
              if (started != null) {
                notes.add(MidiNoteEvent(
                  startTick: started.startTick,
                  durationTicks: math.max(1, absTick - started.startTick),
                  channel: ch,
                  midiNote: noteNum,
                  velocity: started.vel,
                  program: started.prog,
                ));
              }
            }
          } else {
            // 2-byte channel messages (0xA0, 0xB0, 0xE0)
            p = math.min(trackEnd, p + 2);
          }
        }
      }

      // Close any dangling notes
      for (final e in activeNotes.entries) {
        final ch = (e.key >> 8) & 0x0F;
        final noteNum = e.key & 0xFF;
        notes.add(MidiNoteEvent(
          startTick: e.value.startTick,
          durationTicks: math.max(1, absTick - e.value.startTick),
          channel: ch,
          midiNote: noteNum,
          velocity: e.value.vel,
          program: e.value.prog,
        ));
      }

      if (notes.isNotEmpty) {
        int primaryCh = 0;
        int maxCnt = -1;
        for (int c = 0; c < 16; c++) {
          if (channelCounts[c] > maxCnt) {
            maxCnt = channelCounts[c];
            primaryCh = c;
          }
        }
        tracks.add(MidiTrackInfo(
          index: tracks.length,
          name: trackName.isEmpty ? 'Track ${tracks.length + 1}' : trackName,
          primaryChannel: primaryCh,
          primaryProgram: channelPrograms[primaryCh],
          isPercussion: primaryCh == 9,
          notes: notes..sort((a, b) => a.startTick.compareTo(b.startTick)),
        ));
      }

      offset = trackEnd;
    }

    return ParsedMidi(
      ticksPerQuarter: ticksPerQuarter,
      initialTempoMicros: initialTempo,
      timeSigNum: timeSigNum.clamp(2, 8),
      timeSigDen: timeSigDen,
      tracks: tracks,
    );
  }

  /// Creates default MIDI import options from a parsed MIDI file.
  static MidiImportOptions defaultImportOptions(ParsedMidi midi) {
    final beatTps = (midi.bpm / 60.0) * 4.0;
    final snappedTps = (beatTps.clamp(2.5, 40.0) * 4).round() / 4.0;
    final configs = <int, MidiTrackImportConfig>{};
    for (final tr in midi.tracks) {
      configs[tr.index] = MidiTrackImportConfig(
        enabled: true,
        nbsInstrument: gmProgramToNbsInstrument(tr.primaryProgram, isPercussion: tr.isPercussion),
        octaveShift: 0,
      );
    }
    return MidiImportOptions(
      targetTps: snappedTps,
      foldToMinecraftRange: false,
      importVelocity: true,
      importPercussion: true,
      trackConfigs: configs,
    );
  }

  /// Converts a [ParsedMidi] into a complete [NbsSong] using [options].
  static NbsSong convertToNbs(ParsedMidi midi, MidiImportOptions options, {String fileName = ''}) {
    final secondsPerMidiTick = (midi.initialTempoMicros / 1000000.0) / midi.ticksPerQuarter;
    final nbsTicksPerMidiTick = secondsPerMidiTick * options.targetTps;

    final song = NbsSong(
      version: 6,
      vanillaInstrumentCount: 20,
      songName: fileName.replaceAll(RegExp(r'\.(mid|midi)$', caseSensitive: false), ''),
      tempo: (options.targetTps * 100).round().clamp(25, 12000),
      timeSignature: midi.timeSigNum.clamp(2, 8),
      midiSchematicFileName: fileName,
      layers: <NbsLayer>[],
    );

    int nextBaseLayer = 0;

    for (final track in midi.tracks) {
      final cfg = options.trackConfigs[track.index];
      if (cfg != null && !cfg.enabled) continue;
      if (track.isPercussion && !options.importPercussion) continue;

      final usedOffsets = <int>{0};
      for (final ev in track.notes) {
        final tick = (ev.startTick * nbsTicksPerMidiTick).round().clamp(0, 65000);
        int inst;
        int key;
        if (ev.channel == 9 || track.isPercussion) {
          final p = gmPercussionToNbs(ev.midiNote);
          inst = p.instrument;
          key = p.key;
        } else {
          inst = cfg?.nbsInstrument ?? gmProgramToNbsInstrument(ev.program);
          key = NbsNote.midiToKey(ev.midiNote) + (cfg?.octaveShift ?? 0) * 12;
          if (options.foldToMinecraftRange) {
            while (key < 33) {
              key += 12;
            }
            while (key > 57) {
              key -= 12;
            }
          } else {
            key = key.clamp(0, 87);
          }
        }
        final vel = options.importVelocity ? ((ev.velocity / 127.0) * 100.0).round().clamp(1, 100) : 100;

        // Allocate polyphonic sub-layer if collision at same tick
        int sub = 0;
        while (sub < options.maxLayersPerTrack && song.getNote(tick, nextBaseLayer + sub) != null) {
          sub++;
        }
        if (sub >= options.maxLayersPerTrack) continue;
        usedOffsets.add(sub);
        song.setNote(
          tick,
          nextBaseLayer + sub,
          NbsNote(instrument: inst, key: key, velocity: vel),
        );
      }

      final allocated = (usedOffsets.reduce(math.max)) + 1;
      for (int s = 0; s < allocated; s++) {
        final idx = nextBaseLayer + s;
        while (song.layers.length <= idx) {
          song.layers.add(NbsLayer(name: 'Layer ${song.layers.length + 1}'));
        }
        song.layers[idx].name = s == 0 ? track.name : '${track.name} (${s + 1})';
      }
      nextBaseLayer += allocated;
    }

    if (song.layers.isEmpty) {
      song.layers.add(NbsLayer(name: 'Layer 1'));
    }
    if (!song.usesV6Instruments) {
      song.version = 5;
      song.vanillaInstrumentCount = 16;
    }
    return song;
  }

  /// Exports an [NbsSong] to a Standard MIDI File (SMF Type 1) byte buffer.
  static Uint8List exportMidi(NbsSong song) {
    const int tpq = 480;
    const int nbsTicksPerQuarter = 4; // 4 ticks per beat
    const int midiTicksPerNbsTick = tpq ~/ nbsTicksPerQuarter; // 120
    final microsPerQuarter = ((60.0 / math.max(1.0, song.bpm)) * 1000000.0).round();

    // Group notes by instrument into MIDI tracks
    final byInst = <int, List<({int tick, NbsNote note, int layerVol, int layerPan})>>{};
    final sortedTicks = song.columns.keys.toList()..sort();
    for (final tick in sortedTicks) {
      final col = song.columns[tick]!;
      for (final e in col.entries) {
        if (!song.isLayerAudible(e.key)) continue;
        final layer = e.key < song.layers.length ? song.layers[e.key] : NbsLayer();
        byInst.putIfAbsent(e.value.instrument, () => []).add((
          tick: tick,
          note: e.value,
          layerVol: layer.volume,
          layerPan: layer.stereo,
        ));
      }
    }

    final trackChunks = <Uint8List>[];

    // Track 0: Tempo & Time Signature meta track
    {
      final tb = BytesBuilder();
      // Track name
      final nameBytes = utf8.encode(song.songName.isEmpty ? 'Note Block Song' : song.songName);
      tb.add([0x00, 0xFF, 0x03]);
      tb.add(_encodeVlq(nameBytes.length));
      tb.add(nameBytes);
      // Tempo
      tb.add([
        0x00, 0xFF, 0x51, 0x03,
        (microsPerQuarter >> 16) & 0xFF,
        (microsPerQuarter >> 8) & 0xFF,
        microsPerQuarter & 0xFF,
      ]);
      // Time signature
      tb.add([0x00, 0xFF, 0x58, 0x04, song.timeSignature.clamp(2, 8), 0x02, 0x18, 0x08]);
      // End of track
      tb.add([0x00, 0xFF, 0x2F, 0x00]);
      trackChunks.add(_wrapMTrk(tb.toBytes()));
    }

    // Instrument tracks
    int nextMelodicCh = 0;
    final instIds = byInst.keys.toList()..sort();
    for (final instId in instIds) {
      final isPerc = instId == 2 || instId == 3 || instId == 4;
      int ch;
      if (isPerc) {
        ch = 9;
      } else {
        ch = nextMelodicCh % 15;
        if (ch >= 9) ch++;
        nextMelodicCh++;
      }

      final events = <({int tick, List<int> data})>[];
      final instName = utf8.encode(song.getInstrument(instId).name);
      events.add((tick: 0, data: [0xFF, 0x03, ..._encodeVlq(instName.length), ...instName]));
      if (!isPerc) {
        events.add((tick: 0, data: [0xC0 | ch, nbsInstrumentToGmProgram(instId)]));
      }

      for (final item in byInst[instId]!) {
        final startMidi = item.tick * midiTicksPerNbsTick;
        final endMidi = startMidi + midiTicksPerNbsTick;
        final midiNote = isPerc
            ? (instId == 2 ? 36 : (instId == 3 ? 38 : 42))
            : NbsNote.keyToMidi(item.note.key);
        final vel = (((item.note.velocity / 100.0) * (item.layerVol / 100.0)) * 127.0)
            .round()
            .clamp(1, 127);
        final pan = ((item.note.panning / 200.0) * 127.0).round().clamp(0, 127);

        events.add((tick: startMidi, data: [0xB0 | ch, 10, pan]));
        events.add((tick: startMidi, data: [0x90 | ch, midiNote, vel]));
        events.add((tick: endMidi, data: [0x80 | ch, midiNote, 0]));
      }

      events.sort((a, b) => a.tick.compareTo(b.tick));
      final tb = BytesBuilder();
      int prev = 0;
      for (final ev in events) {
        tb.add(_encodeVlq(math.max(0, ev.tick - prev)));
        tb.add(ev.data);
        prev = ev.tick;
      }
      tb.add([0x00, 0xFF, 0x2F, 0x00]);
      trackChunks.add(_wrapMTrk(tb.toBytes()));
    }

    // Build MThd header + tracks
    final out = BytesBuilder();
    final hdr = ByteData(14);
    out.add('MThd'.codeUnits);
    hdr.setUint32(0, 6, Endian.big);
    hdr.setUint16(4, 1, Endian.big); // Type 1
    hdr.setUint16(6, trackChunks.length, Endian.big);
    hdr.setUint16(8, tpq, Endian.big);
    out.add(hdr.buffer.asUint8List(0, 10));
    for (final tc in trackChunks) {
      out.add(tc);
    }
    return out.toBytes();
  }

  static Uint8List _wrapMTrk(Uint8List body) {
    final b = BytesBuilder();
    b.add('MTrk'.codeUnits);
    final len = ByteData(4)..setUint32(0, body.length, Endian.big);
    b.add(len.buffer.asUint8List());
    b.add(body);
    return b.toBytes();
  }

  static ({int value, int nextOffset}) _readVlq(Uint8List bytes, int offset, int limit) {
    int val = 0;
    int p = offset;
    for (int i = 0; i < 4 && p < limit; i++) {
      final b = bytes[p++];
      val = (val << 7) | (b & 0x7F);
      if ((b & 0x80) == 0) break;
    }
    return (value: val, nextOffset: p);
  }

  static List<int> _encodeVlq(int value) {
    int v = value;
    final out = <int>[v & 0x7F];
    v >>= 7;
    while (v > 0) {
      out.insert(0, (v & 0x7F) | 0x80);
      v >>= 7;
    }
    return out;
  }
}
