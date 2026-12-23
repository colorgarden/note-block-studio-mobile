import 'dart:math' as math;
import '../models/nbs_models.dart';

/// Complete Open Note Block Studio Macro Engine.
/// Implements every macro available in desktop OpenNBS:
/// Tremolo, Stereo, Arpeggio, Portamento, Vibrato, Stagger, Chorus,
/// Volume LFO, Fade In/Out, Set Velocity/Panning/Pitch, Reset Properties,
/// Expand/Compress Time, Reverse, Transpose to Minecraft Range, and Compress Layers.
class NbsMacros {
  /// Helper: returns target coords (either current selection, or all notes in song if empty).
  static List<NoteCoord> resolveTargets(NbsSong song, Set<NoteCoord> selection) {
    if (selection.isNotEmpty) {
      return selection.where((c) => song.getNote(c.tick, c.layer) != null).toList()
        ..sort((a, b) => a.tick != b.tick ? a.tick.compareTo(b.tick) : a.layer.compareTo(b.layer));
    }
    final all = <NoteCoord>[];
    final ticks = song.columns.keys.toList()..sort();
    for (final t in ticks) {
      final col = song.columns[t]!;
      final ls = col.keys.toList()..sort();
      for (final l in ls) {
        all.add(NoteCoord(t, l));
      }
    }
    return all;
  }

  /// 1. Tremolo: rapidly repeats selected notes over [lengthTicks] every [spacing] ticks with optional fade.
  static void tremolo(
    NbsSong song,
    Set<NoteCoord> selection, {
    int spacing = 1,
    int repeats = 4,
    bool fadeOut = true,
  }) {
    if (spacing < 1) spacing = 1;
    final targets = resolveTargets(song, selection);
    final additions = <NoteCoord, NbsNote>{};
    for (final c in targets) {
      final base = song.getNote(c.tick, c.layer);
      if (base == null) continue;
      for (int r = 1; r <= repeats; r++) {
        final nt = c.tick + r * spacing;
        if (song.getNote(nt, c.layer) != null) break;
        final factor = fadeOut ? (1.0 - (r / (repeats + 1))) : 1.0;
        final copy = base.copy()
          ..velocity = (base.velocity * factor).round().clamp(1, 100);
        additions[NoteCoord(nt, c.layer)] = copy;
      }
    }
    additions.forEach((coord, note) => song.setNote(coord.tick, coord.layer, note));
  }

  /// 2. Stereo: alternates or sweeps panning across selected notes.
  static void stereo(
    NbsSong song,
    Set<NoteCoord> selection, {
    int width = 50, // 0..100
    bool alternate = true,
  }) {
    final targets = resolveTargets(song, selection);
    if (targets.isEmpty) return;
    final minT = targets.first.tick;
    final maxT = targets.last.tick;
    final span = math.max(1, maxT - minT);
    for (int i = 0; i < targets.length; i++) {
      final c = targets[i];
      final n = song.getNote(c.tick, c.layer);
      if (n == null) continue;
      if (alternate) {
        n.panning = (100 + (i.isEven ? -width : width)).clamp(0, 200);
      } else {
        final tNorm = (c.tick - minT) / span;
        n.panning = (100 - width + (2 * width * tNorm)).round().clamp(0, 200);
      }
    }
  }

  /// 3. Arpeggio: spreads chords into sequential notes (direction: 0=up, 1=down, 2=up-down).
  static void arpeggio(
    NbsSong song,
    Set<NoteCoord> selection, {
    int spacing = 1,
    int direction = 0,
  }) {
    if (spacing < 1) spacing = 1;
    final targets = resolveTargets(song, selection);
    final byTick = <int, List<NoteCoord>>{};
    for (final c in targets) {
      byTick.putIfAbsent(c.tick, () => []).add(c);
    }
    final moved = <NoteCoord, NbsNote>{};
    for (final entry in byTick.entries) {
      final coords = entry.value;
      if (coords.length <= 1) continue;
      final notes = coords.map((c) => MapEntry(c, song.getNote(c.tick, c.layer)!.copy())).toList();
      notes.sort((a, b) => a.value.key.compareTo(b.value.key));
      if (direction == 1) {
        notes.setAll(0, notes.reversed.toList());
      } else if (direction == 2 && notes.length > 2) {
        final up = List<MapEntry<NoteCoord, NbsNote>>.from(notes);
        final down = notes.sublist(1, notes.length - 1).reversed.toList();
        notes
          ..clear()
          ..addAll(up)
          ..addAll(down);
      }
      for (final c in coords) {
        song.removeNote(c.tick, c.layer);
      }
      for (int i = 0; i < notes.length; i++) {
        final nt = entry.key + i * spacing;
        final layer = notes[i].key.layer;
        moved[NoteCoord(nt, layer)] = notes[i].value.copy();
      }
    }
    moved.forEach((coord, note) => song.setNote(coord.tick, coord.layer, note));
  }

  /// 4. Portamento: creates smooth pitch glide between consecutive notes on the same layer.
  static void portamento(
    NbsSong song,
    Set<NoteCoord> selection, {
    int maxPitchSlide = 1200,
  }) {
    final targets = resolveTargets(song, selection);
    final byLayer = <int, List<NoteCoord>>{};
    for (final c in targets) {
      byLayer.putIfAbsent(c.layer, () => []).add(c);
    }
    for (final entry in byLayer.entries) {
      final coords = entry.value..sort((a, b) => a.tick.compareTo(b.tick));
      for (int i = 0; i < coords.length - 1; i++) {
        final a = coords[i];
        final b = coords[i + 1];
        final na = song.getNote(a.tick, a.layer);
        final nb = song.getNote(b.tick, b.layer);
        if (na == null || nb == null) continue;
        final gap = b.tick - a.tick;
        if (gap <= 1) continue;
        final semitoneDiff = nb.key - na.key;
        final totalCents = (semitoneDiff * 100).clamp(-maxPitchSlide, maxPitchSlide);
        for (int step = 1; step < gap; step++) {
          final frac = step / gap;
          final centsOffset = (totalCents * frac).round();
          final keyDelta = (centsOffset / 100.0).round();
          final remPitch = centsOffset - keyDelta * 100;
          final interp = na.copy()
            ..key = (na.key + keyDelta).clamp(0, 87)
            ..pitch = (na.pitch + remPitch).clamp(-1200, 1200)
            ..velocity = (na.velocity * (1.0 - frac * 0.15)).round().clamp(1, 100);
          song.setNote(a.tick + step, a.layer, interp);
        }
      }
    }
  }

  /// 5. Vibrato: modulates fine pitch sinusoidally across selected notes.
  static void vibrato(
    NbsSong song,
    Set<NoteCoord> selection, {
    int depthCents = 35,
    double periodTicks = 4.0,
  }) {
    final targets = resolveTargets(song, selection);
    if (targets.isEmpty) return;
    final startTick = targets.first.tick;
    for (final c in targets) {
      final n = song.getNote(c.tick, c.layer);
      if (n == null) continue;
      final phase = ((c.tick - startTick) / math.max(0.5, periodTicks)) * 2 * math.pi;
      final delta = (math.sin(phase) * depthCents).round();
      n.pitch = (n.pitch + delta).clamp(-1200, 1200);
    }
  }

  /// 6. Stagger: offsets notes in chords by [stepTicks] per layer for strum/humanize effect.
  static void stagger(
    NbsSong song,
    Set<NoteCoord> selection, {
    int stepTicks = 1,
    bool reverse = false,
  }) {
    final targets = resolveTargets(song, selection);
    final byTick = <int, List<NoteCoord>>{};
    for (final c in targets) {
      byTick.putIfAbsent(c.tick, () => []).add(c);
    }
    final moved = <NoteCoord, NbsNote>{};
    for (final entry in byTick.entries) {
      final coords = entry.value..sort((a, b) => a.layer.compareTo(b.layer));
      if (reverse) coords.setAll(0, coords.reversed.toList());
      for (int i = 0; i < coords.length; i++) {
        final c = coords[i];
        final n = song.getNote(c.tick, c.layer)?.copy();
        if (n == null) continue;
        song.removeNote(c.tick, c.layer);
        moved[NoteCoord(c.tick + i * stepTicks, c.layer)] = n;
      }
    }
    moved.forEach((coord, note) => song.setNote(coord.tick, coord.layer, note));
  }

  /// 7. Chorus: duplicates selected notes to new layers below with slight detune and stereo spread.
  static void chorus(
    NbsSong song,
    Set<NoteCoord> selection, {
    int detuneCents = 15,
    int stereoSpread = 45,
    int volumePercent = 70,
  }) {
    final targets = resolveTargets(song, selection);
    if (targets.isEmpty) return;
    final baseLayer = song.layers.length;
    song.layers.add(NbsLayer(name: 'Chorus L', volume: volumePercent, stereo: (100 - stereoSpread).clamp(0, 200)));
    song.layers.add(NbsLayer(name: 'Chorus R', volume: volumePercent, stereo: (100 + stereoSpread).clamp(0, 200)));

    final layerRemap = <int, int>{};
    int nextIdx = 0;
    for (final c in targets) {
      layerRemap.putIfAbsent(c.layer, () => nextIdx++);
    }
    // Create enough chorus layer pairs
    final pairCount = layerRemap.length;
    while (song.layers.length < baseLayer + pairCount * 2) {
      final p = (song.layers.length - baseLayer) ~/ 2 + 1;
      song.layers.add(NbsLayer(name: 'Chorus $p L', volume: volumePercent, stereo: (100 - stereoSpread).clamp(0, 200)));
      song.layers.add(NbsLayer(name: 'Chorus $p R', volume: volumePercent, stereo: (100 + stereoSpread).clamp(0, 200)));
    }

    for (final c in targets) {
      final n = song.getNote(c.tick, c.layer);
      if (n == null) continue;
      final idx = layerRemap[c.layer]!;
      final leftLayer = baseLayer + idx * 2;
      final rightLayer = leftLayer + 1;
      song.setNote(
        c.tick,
        leftLayer,
        n.copy()
          ..pitch = (n.pitch - detuneCents).clamp(-1200, 1200)
          ..panning = (100 - stereoSpread).clamp(0, 200),
      );
      song.setNote(
        c.tick,
        rightLayer,
        n.copy()
          ..pitch = (n.pitch + detuneCents).clamp(-1200, 1200)
          ..panning = (100 + stereoSpread).clamp(0, 200),
      );
    }
  }

  /// 8. Volume LFO: oscillates note velocity (waveform: 0=sine, 1=triangle, 2=sawtooth).
  static void volumeLfo(
    NbsSong song,
    Set<NoteCoord> selection, {
    int minVel = 40,
    int maxVel = 100,
    double periodTicks = 8.0,
    int waveform = 0,
  }) {
    final targets = resolveTargets(song, selection);
    if (targets.isEmpty) return;
    final start = targets.first.tick;
    for (final c in targets) {
      final n = song.getNote(c.tick, c.layer);
      if (n == null) continue;
      final cycle = ((c.tick - start) / math.max(0.5, periodTicks)) % 1.0;
      double val;
      if (waveform == 1) {
        val = cycle < 0.5 ? (cycle * 2.0) : (2.0 - cycle * 2.0);
      } else if (waveform == 2) {
        val = cycle;
      } else {
        val = 0.5 + 0.5 * math.sin(cycle * 2 * math.pi);
      }
      n.velocity = (minVel + (maxVel - minVel) * val).round().clamp(0, 100);
    }
  }

  /// 9. Fade In / Fade Out.
  static void fadeVelocity(
    NbsSong song,
    Set<NoteCoord> selection, {
    required int startVel,
    required int endVel,
  }) {
    final targets = resolveTargets(song, selection);
    if (targets.isEmpty) return;
    final minT = targets.first.tick;
    final maxT = targets.last.tick;
    final span = math.max(1, maxT - minT);
    for (final c in targets) {
      final n = song.getNote(c.tick, c.layer);
      if (n == null) continue;
      final frac = (c.tick - minT) / span;
      n.velocity = (startVel + (endVel - startVel) * frac).round().clamp(0, 100);
    }
  }

  /// 10. Batch Set Velocity / Panning / Pitch / Instrument.
  static void setVelocity(NbsSong song, Set<NoteCoord> selection, int value, {bool relative = false}) {
    for (final c in resolveTargets(song, selection)) {
      final n = song.getNote(c.tick, c.layer);
      if (n != null) {
        n.velocity = (relative ? n.velocity + value : value).clamp(0, 100);
      }
    }
  }

  static void setPanning(NbsSong song, Set<NoteCoord> selection, int value, {bool relative = false}) {
    for (final c in resolveTargets(song, selection)) {
      final n = song.getNote(c.tick, c.layer);
      if (n != null) {
        n.panning = (relative ? n.panning + value : value).clamp(0, 200);
      }
    }
  }

  static void setPitch(NbsSong song, Set<NoteCoord> selection, int value, {bool relative = false}) {
    for (final c in resolveTargets(song, selection)) {
      final n = song.getNote(c.tick, c.layer);
      if (n != null) {
        n.pitch = (relative ? n.pitch + value : value).clamp(-1200, 1200);
      }
    }
  }

  static void resetProperties(NbsSong song, Set<NoteCoord> selection) {
    for (final c in resolveTargets(song, selection)) {
      final n = song.getNote(c.tick, c.layer);
      if (n != null) {
        n.velocity = 100;
        n.panning = 100;
        n.pitch = 0;
      }
    }
  }

  /// 11. Transpose selection by [semitones].
  static void transpose(NbsSong song, Set<NoteCoord> selection, int semitones) {
    for (final c in resolveTargets(song, selection)) {
      final n = song.getNote(c.tick, c.layer);
      if (n != null) {
        n.key = (n.key + semitones).clamp(0, 87);
      }
    }
  }

  /// 12. Change Instrument of selection.
  static void changeInstrument(NbsSong song, Set<NoteCoord> selection, int instrumentId) {
    for (final c in resolveTargets(song, selection)) {
      final n = song.getNote(c.tick, c.layer);
      if (n != null) {
        n.instrument = instrumentId;
      }
    }
  }

  /// 13. Expand (2x) or Compress (0.5x) selection timing.
  static Set<NoteCoord> scaleTiming(NbsSong song, Set<NoteCoord> selection, double factor) {
    final targets = resolveTargets(song, selection);
    if (targets.isEmpty) return {};
    final anchor = targets.first.tick;
    final extracted = <MapEntry<NoteCoord, NbsNote>>[];
    for (final c in targets) {
      final n = song.getNote(c.tick, c.layer);
      if (n != null) {
        extracted.add(MapEntry(c, n.copy()));
        song.removeNote(c.tick, c.layer);
      }
    }
    final newSel = <NoteCoord>{};
    for (final e in extracted) {
      final newTick = anchor + ((e.key.tick - anchor) * factor).round();
      song.setNote(newTick, e.key.layer, e.value);
      newSel.add(NoteCoord(newTick, e.key.layer));
    }
    return newSel;
  }

  /// 14. Reverse selection horizontally in time.
  static Set<NoteCoord> reverseSelection(NbsSong song, Set<NoteCoord> selection) {
    final targets = resolveTargets(song, selection);
    if (targets.isEmpty) return {};
    final minT = targets.first.tick;
    final maxT = targets.last.tick;
    final extracted = <MapEntry<NoteCoord, NbsNote>>[];
    for (final c in targets) {
      final n = song.getNote(c.tick, c.layer);
      if (n != null) {
        extracted.add(MapEntry(c, n.copy()));
        song.removeNote(c.tick, c.layer);
      }
    }
    final newSel = <NoteCoord>{};
    for (final e in extracted) {
      final newTick = minT + (maxT - e.key.tick);
      song.setNote(newTick, e.key.layer, e.value);
      newSel.add(NoteCoord(newTick, e.key.layer));
    }
    return newSel;
  }

  /// 15. Fold all out-of-range notes into Minecraft's vanilla 2-octave range (33..57).
  static int foldToMinecraftRange(NbsSong song, Set<NoteCoord> selection) {
    int fixed = 0;
    for (final c in resolveTargets(song, selection)) {
      final n = song.getNote(c.tick, c.layer);
      if (n == null) continue;
      if (n.key < 33 || n.key > 57) {
        while (n.key < 33) {
          n.key += 12;
        }
        while (n.key > 57) {
          n.key -= 12;
        }
        fixed++;
      }
    }
    return fixed;
  }

  /// 16. Compress layers: removes empty layers and optionally packs non-overlapping notes upwards.
  static void compressLayers(NbsSong song, {bool packNotes = false}) {
    if (packNotes) {
      final newCols = <int, Map<int, NbsNote>>{};
      int maxL = 0;
      for (final entry in song.columns.entries) {
        final notes = entry.value.values.toList();
        final packed = <int, NbsNote>{};
        for (int i = 0; i < notes.length; i++) {
          packed[i] = notes[i];
          if (i > maxL) maxL = i;
        }
        newCols[entry.key] = packed;
      }
      song.columns
        ..clear()
        ..addAll(newCols);
      while (song.layers.length > maxL + 1 && song.layers.length > 1) {
        song.layers.removeLast();
      }
      return;
    }

    // Remove completely empty layers
    final used = <int>{};
    for (final col in song.columns.values) {
      used.addAll(col.keys);
    }
    if (used.isEmpty) return;
    final sortedUsed = used.toList()..sort();
    final remap = <int, int>{};
    for (int i = 0; i < sortedUsed.length; i++) {
      remap[sortedUsed[i]] = i;
    }
    final newLayers = <NbsLayer>[];
    for (final oldIdx in sortedUsed) {
      newLayers.add(oldIdx < song.layers.length
          ? song.layers[oldIdx]
          : NbsLayer(name: 'Layer ${newLayers.length + 1}'));
    }
    final newCols = <int, Map<int, NbsNote>>{};
    for (final entry in song.columns.entries) {
      final nc = <int, NbsNote>{};
      for (final ne in entry.value.entries) {
        nc[remap[ne.key]!] = ne.value;
      }
      newCols[entry.key] = nc;
    }
    song.columns
      ..clear()
      ..addAll(newCols);
    song.layers
      ..clear()
      ..addAll(newLayers);
  }
}
