import 'dart:convert';
import 'dart:typed_data';
import '../codec/nbs_codec.dart';
import '../models/nbs_models.dart';

/// Additional OpenNBS exporters: Branch (.nbs slice) and Text/CSV Sheet Music.
class BranchExporter {
  /// Exports a selected tick range (or current selection) as a standalone `.nbs` branch file.
  static Uint8List exportBranchNbs(NbsSong song, {Set<NoteCoord>? selection, int? startTick, int? endTick}) {
    final branch = NbsSong(
      version: song.version,
      vanillaInstrumentCount: song.vanillaInstrumentCount,
      songName: '${song.songName} (Branch)',
      songAuthor: song.songAuthor,
      originalAuthor: song.originalAuthor,
      description: song.description,
      tempo: song.tempo,
      timeSignature: song.timeSignature,
      layers: song.layers.map((l) => l.copy()).toList(),
      customInstruments: song.customInstruments.map((c) => c.copy()).toList(),
    );

    if (selection != null && selection.isNotEmpty) {
      int minT = 1 << 30;
      for (final c in selection) {
        if (c.tick < minT) minT = c.tick;
      }
      for (final c in selection) {
        final n = song.getNote(c.tick, c.layer);
        if (n != null) {
          branch.setNote(c.tick - minT, c.layer, n.copy());
        }
      }
    } else {
      final st = startTick ?? 0;
      final et = endTick ?? song.songLength;
      for (final entry in song.columns.entries) {
        if (entry.key < st || entry.key > et) continue;
        for (final ne in entry.value.entries) {
          branch.setNote(entry.key - st, ne.key, ne.value.copy());
        }
      }
    }
    return NbsCodec.encode(branch);
  }

  /// Exports human-readable Sheet Music / Tablature / CSV note list.
  static Uint8List exportSheetCsv(NbsSong song) {
    final sb = StringBuffer()
      ..writeln('# Open Note Block Studio Sheet Export')
      ..writeln('# Song: ${song.songName} | Tempo: ${song.ticksPerSecond.toStringAsFixed(2)} t/s (${song.bpm.toStringAsFixed(1)} BPM)')
      ..writeln('Tick,Measure,Beat,Layer,Instrument,Note,Key,Velocity,Panning,FinePitch');

    final ticks = song.columns.keys.toList()..sort();
    final ticksPerMeasure = song.timeSignature * 4;
    for (final t in ticks) {
      final col = song.columns[t]!;
      final layers = col.keys.toList()..sort();
      for (final l in layers) {
        final n = col[l]!;
        final inst = song.getInstrument(n.instrument).name;
        final measure = (t ~/ ticksPerMeasure) + 1;
        final beat = ((t % ticksPerMeasure) ~/ 4) + 1;
        sb.writeln(
          '$t,$measure,$beat,$l,"$inst",${NbsNote.keyToName(n.key)},${n.key},${n.velocity},${n.panning},${n.pitch}',
        );
      }
    }
    return Uint8List.fromList(utf8.encode(sb.toString()));
  }
}
