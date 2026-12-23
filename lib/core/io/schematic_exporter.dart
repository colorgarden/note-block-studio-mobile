import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import '../models/nbs_models.dart';

/// Exports an [NbsSong] into physical Minecraft Redstone Note Block structures:
/// 1. Legacy MCEdit `.schematic` (GZip NBT, compatible with WorldEdit/Litematica/1.12+)
/// 2. Modern Sponge Schematic v2 `.schem` (GZip NBT, compatible with WorldEdit 1.13–1.21+)
class SchematicExporter {
  /// Mapping from NBS vanilla instrument ID (0..19) to Minecraft block state under the Note Block.
  static const List<String> instrumentUnderBlockModern = [
    'minecraft:dirt',              // 0 Harp
    'minecraft:oak_planks',        // 1 Double Bass
    'minecraft:stone',             // 2 Bass Drum
    'minecraft:sand',              // 3 Snare Drum
    'minecraft:glass',             // 4 Click
    'minecraft:white_wool',        // 5 Guitar
    'minecraft:clay',              // 6 Flute
    'minecraft:gold_block',        // 7 Bell
    'minecraft:packed_ice',        // 8 Chime
    'minecraft:bone_block',        // 9 Xylophone
    'minecraft:iron_block',        // 10 Iron Xylophone
    'minecraft:soul_sand',         // 11 Cow Bell
    'minecraft:pumpkin',           // 12 Didgeridoo
    'minecraft:emerald_block',     // 13 Bit
    'minecraft:hay_block',         // 14 Banjo
    'minecraft:glowstone',         // 15 Pling
    'minecraft:copper_block',      // 16 Trumpet
    'minecraft:exposed_copper',    // 17 Exposed Trumpet
    'minecraft:weathered_copper',  // 18 Weathered Trumpet
    'minecraft:oxidized_copper',   // 19 Oxidized Trumpet
  ];

  static const List<int> instrumentUnderBlockLegacyId = [
    3,   // dirt
    5,   // oak_planks
    1,   // stone
    12,  // sand
    20,  // glass
    35,  // wool
    82,  // clay
    41,  // gold_block
    174, // packed_ice
    216, // bone_block
    42,  // iron_block
    88,  // soul_sand
    86,  // pumpkin
    133, // emerald_block
    170, // hay_block
    89,  // glowstone
    41,  // fallback gold for legacy
    41,
    41,
    41,
  ];

  /// Export modern Sponge Schematic v2 (`.schem`) with tuned `minecraft:note_block[note=X]` + repeaters!
  static Uint8List exportSpongeSchem(NbsSong song, {int repeaterDelay = 1}) {
    final len = math.max(1, song.songLength + 1);
    final maxNotesPerTick = song.columns.values.fold<int>(
      1,
      (prev, col) => math.max(prev, col.length),
    ).clamp(1, 32);

    // Layout:
    // Z axis = timeline (2 blocks per NBS tick: repeater + power block)
    // X axis = simultaneous notes (center redstone line at midX, note blocks branching left & right)
    // Y = 0: support floor, Y = 1: instrument blocks + redstone line, Y = 2: note blocks + repeaters
    final halfWidth = ((maxNotesPerTick + 1) ~/ 2) + 1;
    final width = halfWidth * 2 + 1;
    final height = 4;
    final length = math.min(len * 2 + 2, 1024); // guard schematic volume

    final palette = <String, int>{'minecraft:air': 0};
    int paletteId(String state) => palette.putIfAbsent(state, () => palette.length);

    final blockData = List<int>.filled(width * height * length, 0);
    void setBlock(int x, int y, int z, String state) {
      if (x < 0 || x >= width || y < 0 || y >= height || z < 0 || z >= length) return;
      final idx = (y * length + z) * width + x;
      blockData[idx] = paletteId(state);
    }

    final midX = halfWidth;
    final delay = repeaterDelay.clamp(1, 4);

    for (int tick = 0; tick < len && tick * 2 + 1 < length; tick++) {
      final zRep = tick * 2;
      final zNode = tick * 2 + 1;

      // Central redstone walkway
      setBlock(midX, 0, zRep, 'minecraft:smooth_stone');
      setBlock(midX, 0, zNode, 'minecraft:smooth_stone');
      setBlock(midX, 1, zRep, 'minecraft:repeater[facing=north,delay=$delay]');
      setBlock(midX, 1, zNode, 'minecraft:redstone_wire');

      final col = song.columns[tick];
      if (col == null || col.isEmpty) continue;

      final notes = col.entries
          .where((e) => song.isLayerAudible(e.key))
          .map((e) => e.value)
          .take(maxNotesPerTick)
          .toList();

      for (int i = 0; i < notes.length; i++) {
        final note = notes[i];
        final side = i.isEven ? -1 : 1;
        final dist = (i ~/ 2) + 1;
        final x = midX + side * dist;
        if (x < 0 || x >= width) continue;

        final mcNote = _foldKeyTo24(note.key);
        final underBlock = instrumentUnderBlockModern[note.instrument.clamp(0, 19)];

        // Floor + instrument block + tuned note block + wire bus
        setBlock(x, 0, zNode, 'minecraft:smooth_stone');
        setBlock(x, 1, zNode, underBlock);
        setBlock(x, 2, zNode, 'minecraft:note_block[note=$mcNote]');
        if (dist > 1) {
          // Connect power along row
          setBlock(x, 0, zRep, 'minecraft:smooth_stone');
          setBlock(x, 1, zRep, 'minecraft:redstone_wire');
        }
      }
    }

    // Encode BlockData as varint byte array
    final varintBuf = BytesBuilder();
    for (final id in blockData) {
      int v = id;
      while ((v & ~0x7F) != 0) {
        varintBuf.addByte((v & 0x7F) | 0x80);
        v >>>= 7;
      }
      varintBuf.addByte(v & 0x7F);
    }

    // Build Sponge Schematic v2 NBT
    final nbt = _NbtWriter();
    nbt.beginRootCompound('Schematic');
    nbt.writeInt('Version', 2);
    nbt.writeInt('DataVersion', 3953); // MC 1.21
    nbt.writeShort('Width', width);
    nbt.writeShort('Height', height);
    nbt.writeShort('Length', length);
    nbt.writeInt('PaletteMax', palette.length);
    nbt.beginCompound('Palette');
    palette.forEach((state, id) => nbt.writeInt(state, id));
    nbt.endCompound();
    nbt.writeByteArray('BlockData', varintBuf.toBytes());
    nbt.endCompound();

    return Uint8List.fromList(gzip.encode(nbt.toBytes()));
  }

  /// Export Legacy MCEdit `.schematic` (GZip NBT with Blocks/Data/TileEntities).
  static Uint8List exportLegacySchematic(NbsSong song, {int repeaterDelay = 1}) {
    final len = math.max(1, song.songLength + 1);
    final maxNotesPerTick = song.columns.values.fold<int>(
      1,
      (prev, col) => math.max(prev, col.length),
    ).clamp(1, 24);

    final halfWidth = ((maxNotesPerTick + 1) ~/ 2) + 1;
    final width = halfWidth * 2 + 1;
    final height = 4;
    final length = math.min(len * 2 + 2, 1024);

    final blocks = Uint8List(width * height * length);
    final data = Uint8List(width * height * length);
    final tileEntities = <({int x, int y, int z, int note})>[];

    void setBlk(int x, int y, int z, int id, [int meta = 0]) {
      if (x < 0 || x >= width || y < 0 || y >= height || z < 0 || z >= length) return;
      final idx = (y * length + z) * width + x;
      blocks[idx] = id & 0xFF;
      data[idx] = meta & 0xFF;
    }

    final midX = halfWidth;
    final repMeta = (((repeaterDelay.clamp(1, 4) - 1) << 2) | 2);

    for (int tick = 0; tick < len && tick * 2 + 1 < length; tick++) {
      final zRep = tick * 2;
      final zNode = tick * 2 + 1;
      setBlk(midX, 0, zRep, 1); // stone
      setBlk(midX, 0, zNode, 1);
      setBlk(midX, 1, zRep, 93, repMeta); // unpowered repeater
      setBlk(midX, 1, zNode, 55, 0); // redstone wire

      final col = song.columns[tick];
      if (col == null) continue;
      final notes = col.entries
          .where((e) => song.isLayerAudible(e.key))
          .map((e) => e.value)
          .take(maxNotesPerTick)
          .toList();

      for (int i = 0; i < notes.length; i++) {
        final n = notes[i];
        final side = i.isEven ? -1 : 1;
        final dist = (i ~/ 2) + 1;
        final x = midX + side * dist;
        if (x < 0 || x >= width) continue;

        final underId = instrumentUnderBlockLegacyId[n.instrument.clamp(0, 19)];
        setBlk(x, 0, zNode, 1);
        setBlk(x, 1, zNode, underId);
        setBlk(x, 2, zNode, 25); // Note Block
        tileEntities.add((x: x, y: 2, z: zNode, note: _foldKeyTo24(n.key)));
      }
    }

    final nbt = _NbtWriter();
    nbt.beginRootCompound('Schematic');
    nbt.writeShort('Width', width);
    nbt.writeShort('Height', height);
    nbt.writeShort('Length', length);
    nbt.writeString('Materials', 'Alpha');
    nbt.writeByteArray('Blocks', blocks);
    nbt.writeByteArray('Data', data);
    // TileEntities list of Compound (type 10)
    nbt.beginList('TileEntities', 10, tileEntities.length);
    for (final te in tileEntities) {
      nbt.writeString('id', 'minecraft:noteblock');
      nbt.writeInt('x', te.x);
      nbt.writeInt('y', te.y);
      nbt.writeInt('z', te.z);
      nbt.writeByte('note', te.note);
      nbt.endCompound();
    }
    nbt.endCompound();

    return Uint8List.fromList(gzip.encode(nbt.toBytes()));
  }

  static int _foldKeyTo24(int key) {
    int k = key;
    while (k < 33) {
      k += 12;
    }
    while (k > 57) {
      k -= 12;
    }
    return (k - 33).clamp(0, 24);
  }
}

class _NbtWriter {
  final BytesBuilder _b = BytesBuilder();
  final ByteData _tmp = ByteData(8);

  void _writeName(String name) {
    final utf = utf8.encode(name);
    _tmp.setUint16(0, utf.length, Endian.big);
    _b.add(_tmp.buffer.asUint8List(0, 2));
    _b.add(utf);
  }

  void beginRootCompound(String name) {
    _b.addByte(10); // TAG_Compound
    _writeName(name);
  }

  void beginCompound(String name) {
    _b.addByte(10);
    _writeName(name);
  }

  void endCompound() => _b.addByte(0); // TAG_End

  void writeByte(String name, int v) {
    _b.addByte(1);
    _writeName(name);
    _b.addByte(v & 0xFF);
  }

  void writeShort(String name, int v) {
    _b.addByte(2);
    _writeName(name);
    _tmp.setInt16(0, v, Endian.big);
    _b.add(_tmp.buffer.asUint8List(0, 2));
  }

  void writeInt(String name, int v) {
    _b.addByte(3);
    _writeName(name);
    _tmp.setInt32(0, v, Endian.big);
    _b.add(_tmp.buffer.asUint8List(0, 4));
  }

  void writeByteArray(String name, Uint8List bytes) {
    _b.addByte(7);
    _writeName(name);
    _tmp.setInt32(0, bytes.length, Endian.big);
    _b.add(_tmp.buffer.asUint8List(0, 4));
    _b.add(bytes);
  }

  void writeString(String name, String value) {
    _b.addByte(8);
    _writeName(name);
    final utf = utf8.encode(value);
    _tmp.setUint16(0, utf.length, Endian.big);
    _b.add(_tmp.buffer.asUint8List(0, 2));
    _b.add(utf);
  }

  void beginList(String name, int elementTagId, int count) {
    _b.addByte(9);
    _writeName(name);
    _b.addByte(elementTagId);
    _tmp.setInt32(0, count, Endian.big);
    _b.add(_tmp.buffer.asUint8List(0, 4));
  }

  Uint8List toBytes() => _b.toBytes();
}
