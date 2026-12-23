import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../models/nbs_models.dart';

/// Full binary encoder/decoder for Open Note Block Studio (.nbs) versions 0 through 6.
/// Strictly conforms to https://opennbs.org/nbs specification.
class NbsCodec {
  static NbsSong decode(Uint8List bytes) {
    final r = _BinaryReader(bytes);

    final firstShort = r.readUint16();
    int version = 0;
    int vanillaCount = 10;
    int songLength = 0;
    int songLayers = 0;

    if (firstShort == 0) {
      version = r.readUint8();
      vanillaCount = r.readUint8();
      if (version >= 3) {
        songLength = r.readUint16();
      }
      songLayers = r.readUint16();
    } else {
      version = 0;
      vanillaCount = 10;
      songLength = firstShort;
      songLayers = r.readUint16();
    }

    final songName = r.readString();
    final songAuthor = r.readString();
    final originalAuthor = r.readString();
    final description = r.readString();
    final tempo = r.readUint16();
    final autoSave = r.readUint8() != 0;
    final autoSaveDuration = r.readUint8();
    final timeSignature = r.readUint8().clamp(2, 8);
    final minutesSpent = r.readUint32();
    final leftClicks = r.readUint32();
    final rightClicks = r.readUint32();
    final noteBlocksAdded = r.readUint32();
    final noteBlocksRemoved = r.readUint32();
    final midiSchematicFileName = r.readString();

    bool loop = false;
    int maxLoopCount = 0;
    int loopStartTick = 0;
    if (version >= 4) {
      loop = r.readUint8() != 0;
      maxLoopCount = r.readUint8();
      loopStartTick = r.readUint16();
    }

    // Part 2: Note Blocks
    final columns = <int, Map<int, NbsNote>>{};
    int tick = -1;
    int maxLayerSeen = songLayers - 1;
    while (!r.eof) {
      final jumpTicks = r.readUint16();
      if (jumpTicks == 0) break;
      tick += jumpTicks;
      int layer = -1;
      final col = columns.putIfAbsent(tick, () => <int, NbsNote>{});
      while (!r.eof) {
        final jumpLayers = r.readUint16();
        if (jumpLayers == 0) break;
        layer += jumpLayers;
        if (layer > maxLayerSeen) maxLayerSeen = layer;

        final instrument = r.readUint8();
        final key = r.readUint8();
        int velocity = 100;
        int panning = 100;
        int pitch = 0;
        if (version >= 4) {
          velocity = r.readUint8();
          panning = r.readUint8();
          pitch = r.readInt16();
        }
        col[layer] = NbsNote(
          instrument: instrument,
          key: key.clamp(0, 87),
          velocity: velocity.clamp(0, 100),
          panning: panning.clamp(0, 200),
          pitch: pitch.clamp(-1200, 1200),
        );
      }
    }

    // Part 3: Layers (optional)
    final targetLayers = (maxLayerSeen + 1) > songLayers ? (maxLayerSeen + 1) : songLayers;
    final layers = <NbsLayer>[];
    if (!r.eof) {
      for (int i = 0; i < songLayers; i++) {
        if (r.eof) break;
        final name = r.readString();
        int lock = 0;
        if (version >= 4 && !r.eof) {
          lock = r.readUint8();
        }
        final volume = !r.eof ? r.readUint8().clamp(0, 100) : 100;
        int stereo = 100;
        if (version >= 2 && !r.eof) {
          stereo = r.readUint8().clamp(0, 200);
        }
        layers.add(NbsLayer(
          name: name,
          lock: lock,
          volume: volume,
          stereo: stereo,
        ));
      }
    }
    while (layers.length < targetLayers || layers.length < 1) {
      layers.add(NbsLayer(name: 'Layer ${layers.length + 1}'));
    }

    // Part 4: Custom Instruments (optional)
    final customInstruments = <NbsInstrument>[];
    if (!r.eof) {
      final customCount = r.readUint8();
      const customPalette = [
        Color(0xFFBA68C8),
        Color(0xFF4DD0E1),
        Color(0xFFFF8A65),
        Color(0xFFAED581),
        Color(0xFFF06292),
        Color(0xFF7986CB),
      ];
      for (int i = 0; i < customCount; i++) {
        if (r.eof) break;
        final cname = r.readString();
        final cfile = r.readString();
        final cpitch = !r.eof ? r.readUint8() : 45;
        final cpress = !r.eof ? (r.readUint8() != 0) : true;
        customInstruments.add(NbsInstrument(
          id: vanillaCount + i,
          name: cname.isEmpty ? 'Custom ${i + 1}' : cname,
          zhName: cname.isEmpty ? '自定义 ${i + 1}' : cname,
          soundFile: cfile,
          keyOffset: cpitch,
          pressKey: cpress,
          isCustom: true,
          color: customPalette[i % customPalette.length],
          shortLabel: 'C${i + 1}',
        ));
      }
    }

    // Normalize vanillaCount for older versions while preserving custom mapping
    final normalizedVanilla = version >= 6
        ? vanillaCount.clamp(16, 20)
        : (version >= 1 ? vanillaCount.clamp(10, 20) : 16);

    // Silence unused variable warning for songLength (derived dynamically from columns)
    assert(songLength >= 0);

    return NbsSong(
      version: version,
      vanillaInstrumentCount: normalizedVanilla,
      songName: songName,
      songAuthor: songAuthor,
      originalAuthor: originalAuthor,
      description: description,
      tempo: tempo == 0 ? 1000 : tempo,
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
      columns: columns,
      layers: layers,
      customInstruments: customInstruments,
    );
  }

  /// Encode [song] to NBS binary format.
  /// If [targetVersion] is null, selects v6 when v6 instruments (16..19) are used, else v5.
  static Uint8List encode(NbsSong song, {int? targetVersion}) {
    final ver = targetVersion ?? (song.usesV6Instruments ? 6 : (song.version >= 6 ? 6 : 5));
    final vanillaCount = ver >= 6 ? 20 : (ver == 0 ? 10 : 16);
    final w = _BinaryWriter();

    final songLength = song.songLength.clamp(0, 65535);
    final layerCount = song.layers.length.clamp(0, 65535);

    // Part 1: Header
    if (ver == 0) {
      w.writeUint16(songLength);
      w.writeUint16(layerCount);
    } else {
      w.writeUint16(0); // Modern NBS marker
      w.writeUint8(ver);
      w.writeUint8(vanillaCount);
      if (ver >= 3) {
        w.writeUint16(songLength);
      }
      w.writeUint16(layerCount);
    }

    w.writeString(song.songName);
    w.writeString(song.songAuthor);
    w.writeString(song.originalAuthor);
    w.writeString(song.description);
    w.writeUint16(song.tempo.clamp(25, 65535));
    w.writeUint8(song.autoSave ? 1 : 0);
    w.writeUint8(song.autoSaveDuration.clamp(1, 60));
    w.writeUint8(song.timeSignature.clamp(2, 8));
    w.writeUint32(song.minutesSpent);
    w.writeUint32(song.leftClicks);
    w.writeUint32(song.rightClicks);
    w.writeUint32(song.noteBlocksAdded);
    w.writeUint32(song.noteBlocksRemoved);
    w.writeString(song.midiSchematicFileName);

    if (ver >= 4) {
      w.writeUint8(song.loop ? 1 : 0);
      w.writeUint8(song.maxLoopCount.clamp(0, 255));
      w.writeUint16(song.loopStartTick.clamp(0, 65535));
    }

    // Part 2: Note Blocks (sorted by tick, then by layer)
    final ticks = song.columns.keys.where((t) => (song.columns[t]?.isNotEmpty ?? false)).toList()
      ..sort();
    int prevTick = -1;
    for (final tick in ticks) {
      final col = song.columns[tick]!;
      final deltaTick = tick - prevTick;
      if (deltaTick <= 0) continue;
      // Handle gaps larger than 65535 ticks safely
      int remTick = deltaTick;
      while (remTick > 65535) {
        w.writeUint16(65535);
        w.writeUint16(0); // empty column jump
        remTick -= 65535;
      }
      w.writeUint16(remTick);
      prevTick = tick;

      final layerKeys = col.keys.toList()..sort();
      int prevLayer = -1;
      for (final layer in layerKeys) {
        final note = col[layer]!;
        final deltaLayer = layer - prevLayer;
        if (deltaLayer <= 0 || deltaLayer > 65535) continue;
        w.writeUint16(deltaLayer);
        prevLayer = layer;

        final instId = ver == 0 ? note.instrument.clamp(0, 9) : note.instrument.clamp(0, 255);
        w.writeUint8(instId);
        w.writeUint8(note.key.clamp(0, 87));
        if (ver >= 4) {
          w.writeUint8(note.velocity.clamp(0, 100));
          w.writeUint8(note.panning.clamp(0, 200));
          w.writeInt16(note.pitch.clamp(-1200, 1200));
        }
      }
      w.writeUint16(0); // end of tick
    }
    w.writeUint16(0); // end of note blocks

    // Part 3: Layers
    for (int i = 0; i < layerCount; i++) {
      final l = song.layers[i];
      w.writeString(l.name);
      if (ver >= 4) {
        w.writeUint8(l.lock.clamp(0, 2));
      }
      w.writeUint8(l.volume.clamp(0, 100));
      if (ver >= 2) {
        w.writeUint8(l.stereo.clamp(0, 200));
      }
    }

    // Part 4: Custom Instruments
    final maxCustom = ver >= 6 ? 236 : (ver >= 5 ? 240 : 18);
    final customCount = song.customInstruments.length.clamp(0, maxCustom);
    w.writeUint8(customCount);
    for (int i = 0; i < customCount; i++) {
      final ci = song.customInstruments[i];
      w.writeString(ci.name);
      w.writeString(ci.soundFile);
      w.writeUint8(ci.keyOffset.clamp(0, 87));
      w.writeUint8(ci.pressKey ? 1 : 0);
    }

    return w.toBytes();
  }
}

class _BinaryReader {
  final Uint8List _bytes;
  final ByteData _bd;
  int _offset = 0;

  _BinaryReader(this._bytes) : _bd = ByteData.sublistView(_bytes);

  bool get eof => _offset >= _bytes.length;

  int readUint8() {
    if (_offset + 1 > _bytes.length) return 0;
    final v = _bytes[_offset];
    _offset += 1;
    return v;
  }

  int readUint16() {
    if (_offset + 2 > _bytes.length) {
      _offset = _bytes.length;
      return 0;
    }
    final v = _bd.getUint16(_offset, Endian.little);
    _offset += 2;
    return v;
  }

  int readInt16() {
    if (_offset + 2 > _bytes.length) {
      _offset = _bytes.length;
      return 0;
    }
    final v = _bd.getInt16(_offset, Endian.little);
    _offset += 2;
    return v;
  }

  int readUint32() {
    if (_offset + 4 > _bytes.length) {
      _offset = _bytes.length;
      return 0;
    }
    final v = _bd.getUint32(_offset, Endian.little);
    _offset += 4;
    return v;
  }

  String readString() {
    final len = readUint32();
    if (len <= 0 || _offset >= _bytes.length) return '';
    final end = (_offset + len).clamp(0, _bytes.length);
    final slice = _bytes.sublist(_offset, end);
    _offset = end;
    return utf8.decode(slice, allowMalformed: true);
  }
}

class _BinaryWriter {
  final BytesBuilder _builder = BytesBuilder(copy: false);
  final ByteData _tmp = ByteData(4);

  void writeUint8(int v) => _builder.addByte(v & 0xFF);

  void writeUint16(int v) {
    _tmp.setUint16(0, v & 0xFFFF, Endian.little);
    _builder.add(_tmp.buffer.asUint8List(0, 2));
  }

  void writeInt16(int v) {
    _tmp.setInt16(0, v.clamp(-32768, 32767), Endian.little);
    _builder.add(_tmp.buffer.asUint8List(0, 2));
  }

  void writeUint32(int v) {
    _tmp.setUint32(0, v & 0xFFFFFFFF, Endian.little);
    _builder.add(_tmp.buffer.asUint8List(0, 4));
  }

  void writeString(String s) {
    final encoded = utf8.encode(s);
    writeUint32(encoded.length);
    if (encoded.isNotEmpty) {
      _builder.add(encoded);
    }
  }

  Uint8List toBytes() => _builder.toBytes();
}
