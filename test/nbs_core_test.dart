import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:note_block_studio_mobile/audio/pcm_audio_engine.dart';
import 'package:note_block_studio_mobile/audio/wav_codec.dart';
import 'package:note_block_studio_mobile/core/codec/nbs_codec.dart';
import 'package:note_block_studio_mobile/core/editor/nbs_macros.dart';
import 'package:note_block_studio_mobile/core/io/branch_exporter.dart';
import 'package:note_block_studio_mobile/core/io/datapack_exporter.dart';
import 'package:note_block_studio_mobile/core/io/midi_codec.dart';
import 'package:note_block_studio_mobile/core/io/schematic_exporter.dart';
import 'package:note_block_studio_mobile/core/models/nbs_models.dart';

void main() {
  group('NBS v0-v6 Binary Codec', () {
    test('Round-trips NBS v6 with 20 vanilla instruments, fine pitch, stereo, custom instrument', () {
      final song = NbsSong(
        version: 6,
        vanillaInstrumentCount: 20,
        songName: 'Test Song 蜘蛛糸',
        songAuthor: 'Tester',
        originalAuthor: 'Orig',
        description: 'v6 full feature test',
        tempo: 1333,
        timeSignature: 4,
        loop: true,
        maxLoopCount: 3,
        loopStartTick: 8,
      );
      song.layers[0].name = 'Lead Trumpet';
      song.layers[0].volume = 85;
      song.layers[0].stereo = 120;
      song.layers[1].lock = 1; // muted
      song.layers[2].lock = 2; // solo

      song.setNote(0, 0, NbsNote(instrument: 16, key: 45, velocity: 90, panning: 80, pitch: 25));
      song.setNote(4, 0, NbsNote(instrument: 19, key: 70, velocity: 75, panning: 140, pitch: -150));
      song.setNote(12, 1, NbsNote(instrument: 0, key: 33, velocity: 100, panning: 100, pitch: 0));
      song.customInstruments.add(NbsInstrument(
        id: 20,
        name: 'Custom Synth',
        soundFile: 'custom/synth.wav',
        keyOffset: 48,
        pressKey: true,
        isCustom: true,
      ));
      song.setNote(16, 2, NbsNote(instrument: 20, key: 50, velocity: 88, panning: 100, pitch: 12));

      final encoded = NbsCodec.encode(song, targetVersion: 6);
      final decoded = NbsCodec.decode(encoded);

      expect(decoded.version, 6);
      expect(decoded.vanillaInstrumentCount, 20);
      expect(decoded.songName, 'Test Song 蜘蛛糸');
      expect(decoded.tempo, 1333);
      expect(decoded.loop, true);
      expect(decoded.maxLoopCount, 3);
      expect(decoded.loopStartTick, 8);
      expect(decoded.totalNotes, 4);

      final n0 = decoded.getNote(0, 0)!;
      expect(n0.instrument, 16);
      expect(n0.key, 45);
      expect(n0.velocity, 90);
      expect(n0.panning, 80);
      expect(n0.pitch, 25);

      final n1 = decoded.getNote(4, 0)!;
      expect(n1.instrument, 19);
      expect(n1.pitch, -150);

      expect(decoded.layers[0].name, 'Lead Trumpet');
      expect(decoded.layers[1].isMuted, true);
      expect(decoded.layers[2].isSolo, true);
      expect(decoded.customInstruments.length, 1);
      expect(decoded.customInstruments.first.soundFile, 'custom/synth.wav');
    });

    test('Encodes and decodes legacy NBS v0 classic format', () {
      final song = NbsSong(songName: 'Classic', tempo: 1000);
      song.setNote(0, 0, NbsNote(instrument: 0, key: 45));
      song.setNote(8, 1, NbsNote(instrument: 5, key: 50));

      final bytes = NbsCodec.encode(song, targetVersion: 0);
      final decoded = NbsCodec.decode(bytes);
      expect(decoded.version, 0);
      expect(decoded.totalNotes, 2);
      expect(decoded.getNote(8, 1)!.instrument, 5);
    });
  });

  group('Macros & Compatibility', () {
    test('Runs Tremolo, Stereo, Vibrato, Chorus, Fold to MC Range, Compress Layers', () {
      final song = NbsSong(songName: 'Macro Test');
      song.setNote(0, 0, NbsNote(instrument: 0, key: 75)); // out of MC range
      song.setNote(0, 1, NbsNote(instrument: 0, key: 20)); // out of MC range

      final reportBefore = SongCompatibilityReport.analyze(song);
      expect(reportBefore.outOfRangeNotes, 2);

      NbsMacros.foldToMinecraftRange(song, {});
      expect(SongCompatibilityReport.analyze(song).outOfRangeNotes, 0);

      NbsMacros.tremolo(song, {const NoteCoord(0, 0)}, spacing: 1, repeats: 3);
      expect(song.totalNotes, 5);

      NbsMacros.stereo(song, {}, width: 50, alternate: true);
      NbsMacros.vibrato(song, {}, depthCents: 30, periodTicks: 4);
      NbsMacros.chorus(song, {const NoteCoord(0, 0)});
      expect(song.totalNotes, 7);

      NbsMacros.compressLayers(song, packNotes: false);
      expect(song.layers.length, lessThanOrEqualTo(5));
    });
  });

  group('Importers & Exporters (MIDI, Datapack, Schematic, WAV, Branch)', () {
    test('MIDI export and re-import preserves note structure', () {
      final song = NbsSong(songName: 'MidiTest', tempo: 1000);
      song.setNote(0, 0, NbsNote(instrument: 0, key: 45, velocity: 90));
      song.setNote(4, 0, NbsNote(instrument: 6, key: 52, velocity: 85));
      song.setNote(8, 1, NbsNote(instrument: 2, key: 39, velocity: 100));

      final midiBytes = MidiCodec.exportMidi(song);
      expect(String.fromCharCodes(midiBytes.sublist(0, 4)), 'MThd');

      final parsed = MidiCodec.parseMidi(midiBytes);
      expect(parsed.tracks.isNotEmpty, true);
      final opts = MidiCodec.defaultImportOptions(parsed);
      final reimported = MidiCodec.convertToNbs(parsed, opts, fileName: 'test.mid');
      expect(reimported.totalNotes, greaterThanOrEqualTo(3));
    });

    test('Datapack ZIP, Sponge .schem, Legacy .schematic, Branch, WAV all generate valid binaries', () {
      final song = NbsSong(songName: 'Export Demo', tempo: 1000);
      song.setNote(0, 0, NbsNote(instrument: 0, key: 45));
      song.setNote(4, 1, NbsNote(instrument: 16, key: 52));

      // Datapack ZIP header magic PK\x03\x04
      final dpZip = DatapackExporter.exportZip(song, const DatapackExportOptions(namespace: 'demo_song'));
      expect(dpZip.length, greaterThan(200));
      expect(dpZip[0], 0x50);
      expect(dpZip[1], 0x4B);

      // Sponge .schem GZip NBT magic 1F 8B
      final schem = SchematicExporter.exportSpongeSchem(song);
      expect(schem[0], 0x1F);
      expect(schem[1], 0x8B);
      final nbtRaw = gzip.decode(schem);
      expect(nbtRaw.first, 10); // TAG_Compound

      // Legacy .schematic GZip NBT
      final legacy = SchematicExporter.exportLegacySchematic(song);
      expect(legacy[0], 0x1F);
      expect(legacy[1], 0x8B);

      // Branch & Sheet CSV
      final branch = BranchExporter.exportBranchNbs(song, selection: {const NoteCoord(4, 1)});
      expect(NbsCodec.decode(branch).totalNotes, 1);
      final csv = BranchExporter.exportSheetCsv(song);
      expect(String.fromCharCodes(csv).contains('Tick,Measure'), true);

      // Offline WAV rendering with procedural fallback
      final engine = PcmAudioEngine();
      final wav = engine.renderSongToWav(song, tailSeconds: 1);
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
      final decodedWav = WavCodec.decodeMono(wav);
      expect(decodedWav.samples.length, greaterThan(44100));
    });
  });
}
