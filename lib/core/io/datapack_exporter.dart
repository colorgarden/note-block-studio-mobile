import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import '../models/nbs_models.dart';
import 'zip_writer.dart';

class DatapackExportOptions {
  final String namespace;
  final String soundSource; // 'record', 'master', 'music'
  final bool modernMc121; // true: pack_format 48 (data/<ns>/function), false: pack_format 26 (functions)
  final bool enableLoop;
  final bool useStereoPositioning;
  final bool includeExtendedOctaveMap;

  const DatapackExportOptions({
    this.namespace = 'nbs_song',
    this.soundSource = 'record',
    this.modernMc121 = true,
    this.enableLoop = false,
    this.useStereoPositioning = true,
    this.includeExtendedOctaveMap = false,
  });
}

/// OpenNBS-compatible Minecraft Java Edition Datapack Exporter (.zip).
/// Generates load/tick/play/pause/stop mcfunctions with exact playsound volume, pitch, and stereo coordinates.
class DatapackExporter {
  static Uint8List exportZip(NbsSong song, DatapackExportOptions options) {
    final ns = _sanitizeNamespace(options.namespace.isEmpty ? song.songName : options.namespace);
    final fnFolder = options.modernMc121 ? 'function' : 'functions';
    final packFormat = options.modernMc121 ? 48 : 26;
    final zip = ZipWriter();

    // 1. pack.mcmeta
    final mcmeta = jsonEncode({
      'pack': {
        'pack_format': packFormat,
        'description': 'Note Block Studio: ${song.songName.isEmpty ? ns : song.songName}',
      }
    });
    zip.addString('pack.mcmeta', mcmeta);

    // 2. Minecraft load & tick tags
    zip.addString(
      'data/minecraft/tags/$fnFolder/load.json',
      jsonEncode({'values': ['$ns:load']}),
    );
    zip.addString(
      'data/minecraft/tags/$fnFolder/tick.json',
      jsonEncode({'values': ['$ns:tick']}),
    );

    // 3. load.mcfunction
    zip.addString(
      'data/$ns/$fnFolder/load.mcfunction',
      '''
# Open Note Block Studio Mobile Datapack: ${song.songName}
scoreboard objectives add ${ns}_tick dummy
scoreboard objectives add ${ns}_play dummy
scoreboard players set #playing ${ns}_play 0
scoreboard players set #tick ${ns}_tick 0
''',
    );

    // 4. play / pause / stop / reset control functions
    zip.addString(
      'data/$ns/$fnFolder/play.mcfunction',
      '''
scoreboard players set #playing ${ns}_play 1
tellraw @a {"text":"[NBS] Playing: ${_escapeJson(song.songName.isEmpty ? ns : song.songName)}","color":"green"}
''',
    );
    zip.addString(
      'data/$ns/$fnFolder/pause.mcfunction',
      'scoreboard players set #playing ${ns}_play 0\n',
    );
    zip.addString(
      'data/$ns/$fnFolder/stop.mcfunction',
      '''
scoreboard players set #playing ${ns}_play 0
scoreboard players set #tick ${ns}_tick 0
stopsound @a ${options.soundSource}
''',
    );

    // 5. Generate note playback tree (chunked into 100-tick sub-functions for fast Minecraft execution!)
    final len = song.songLength;
    final tps = song.ticksPerSecond;
    // Minecraft runs at 20 game ticks/sec -> map NBS tick t to MC game tick round(t * 20 / tps)
    final mcTicks = <int, List<String>>{};
    final sortedTicks = song.columns.keys.toList()..sort();

    for (final nbsTick in sortedTicks) {
      final mcTick = ((nbsTick * 20.0) / tps).round();
      final col = song.columns[nbsTick]!;
      final cmds = mcTicks.putIfAbsent(mcTick, () => <String>[]);

      for (final entry in col.entries) {
        if (!song.isLayerAudible(entry.key)) continue;
        final note = entry.value;
        final layer = entry.key < song.layers.length ? song.layers[entry.key] : NbsLayer();
        final inst = song.getInstrument(note.instrument);

        final volume = ((note.velocity / 100.0) * (layer.volume / 100.0)).clamp(0.01, 1.0);
        // Pitch clamped to vanilla 0.5..2.0 unless extended octave resource pack is enabled
        double pitch;
        String soundId = 'minecraft:${inst.mcSoundId}';
        if (options.includeExtendedOctaveMap && (note.key < 33 || note.key > 57)) {
          final octShift = note.key < 33 ? -1 : 1;
          final adjKey = note.key - octShift * 24;
          pitch = math.pow(2.0, ((adjKey - 45) + note.pitch / 100.0) / 12.0).toDouble().clamp(0.5, 2.0);
          soundId = '$ns:${inst.mcSoundId}_${octShift < 0 ? 'low' : 'high'}';
        } else {
          pitch = note.pitchMultiplier(inst.keyOffset).clamp(0.5, 2.0);
        }

        final combinedPan = layer.stereo == 100
            ? note.panning.toDouble()
            : (layer.stereo + note.panning) * 0.5;
        final panOffset = ((combinedPan - 100.0) / 100.0) * 2.0; // -2.0..+2.0 blocks

        final volStr = volume.toStringAsFixed(3);
        final pitchStr = pitch.toStringAsFixed(4);

        if (options.useStereoPositioning && panOffset.abs() > 0.05) {
          final dx = (-panOffset).toStringAsFixed(2); // ^+x is left in MC local coords
          cmds.add(
            'execute as @a at @s run playsound $soundId ${options.soundSource} @s ^$dx ^ ^ $volStr $pitchStr $volStr',
          );
        } else {
          cmds.add(
            'execute as @a at @s run playsound $soundId ${options.soundSource} @s ~ ~ ~ $volStr $pitchStr $volStr',
          );
        }
      }
    }

    final maxMcTick = mcTicks.isEmpty ? 0 : mcTicks.keys.reduce(math.max);
    final chunkCount = (maxMcTick ~/ 100) + 1;

    for (int c = 0; c < chunkCount; c++) {
      final start = c * 100;
      final end = start + 99;
      final sb = StringBuffer();
      for (int t = start; t <= end; t++) {
        final cmds = mcTicks[t];
        if (cmds == null || cmds.isEmpty) continue;
        for (final cmd in cmds) {
          sb.writeln('execute if score #tick ${ns}_tick matches $t run $cmd');
        }
      }
      if (sb.isNotEmpty) {
        zip.addString('data/$ns/$fnFolder/notes/chunk_$c.mcfunction', sb.toString());
      }
    }

    // 6. tick.mcfunction dispatcher
    final tickBuf = StringBuffer()
      ..writeln('# Master tick dispatcher')
      ..writeln('execute unless score #playing ${ns}_play matches 1 run return 0');
    for (int c = 0; c < chunkCount; c++) {
      final start = c * 100;
      final end = start + 99;
      bool hasAny = false;
      for (int t = start; t <= end; t++) {
        if (mcTicks.containsKey(t)) {
          hasAny = true;
          break;
        }
      }
      if (hasAny) {
        tickBuf.writeln(
          'execute if score #tick ${ns}_tick matches $start..$end run function $ns:notes/chunk_$c',
        );
      }
    }
    tickBuf.writeln('scoreboard players add #tick ${ns}_tick 1');
    final loopStartMc = ((song.loopStartTick * 20.0) / tps).round();
    if (options.enableLoop || song.loop) {
      tickBuf.writeln(
        'execute if score #tick ${ns}_tick matches ${maxMcTick + 1}.. run scoreboard players set #tick ${ns}_tick $loopStartMc',
      );
    } else {
      tickBuf.writeln(
        'execute if score #tick ${ns}_tick matches ${maxMcTick + 1}.. run function $ns:stop',
      );
    }
    zip.addString('data/$ns/$fnFolder/tick.mcfunction', tickBuf.toString());

    // 7. README inside zip
    zip.addString(
      'README.txt',
      '''
Open Note Block Studio Mobile - Minecraft Datapack
Song: ${song.songName}
Author: ${song.songAuthor}
Length: $len NBS ticks (${tps.toStringAsFixed(2)} t/s)

In-game Commands:
  /reload
  /function $ns:play
  /function $ns:pause
  /function $ns:stop
''',
    );

    return zip.build();
  }

  static String _sanitizeNamespace(String raw) {
    final lower = raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9_]'), '_');
    final trimmed = lower.replaceAll(RegExp(r'_+'), '_').replaceAll(RegExp(r'^_|_$'), '');
    return trimmed.isEmpty ? 'nbs_song' : trimmed;
  }

  static String _escapeJson(String s) => s.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
}
