import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import '../models/nbs_models.dart';
import 'nbs_macros.dart';

enum EditorTool {
  pencil, // Tap to place / tap existing to select/edit
  eraser, // Tap or drag to erase
  select, // Drag box selection
  hand,   // Pan/scroll grid
}

class ClipboardItem {
  final int relTick;
  final int relLayer;
  final NbsNote note;
  ClipboardItem(this.relTick, this.relLayer, this.note);
}

/// Central state controller for Note Block Studio Mobile.
/// Manages song data, undo/redo history, selection, clipboard, transport, and tools.
class EditorController extends ChangeNotifier {
  NbsSong _song = NbsSong(songName: 'Untitled Song');
  String _fileName = 'Untitled.nbs';
  bool _dirty = false;

  // Editor state
  EditorTool _tool = EditorTool.pencil;
  int _selectedInstrument = 0;
  int _selectedKey = 45; // F#4
  int _defaultVelocity = 100;
  int _defaultPanning = 100;
  int _defaultPitch = 0;

  // Selection & clipboard
  final Set<NoteCoord> _selection = <NoteCoord>{};
  List<ClipboardItem> _clipboard = <ClipboardItem>[];
  NoteCoord? _activeNoteCoord;

  // Playback & transport
  double _currentTick = 0.0;
  bool _isPlaying = false;
  bool _metronomeEnabled = false;
  bool _autoScroll = true;
  bool _showPiano = true;
  bool _showNoteLabels = true;
  bool _highlightOutOfRange = true;
  double _masterVolume = 0.85;
  int _maxPolyphony = 256;

  // Grid viewport zoom
  double _cellWidth = 34.0;
  double _cellHeight = 32.0;

  // Undo/Redo history
  final List<NbsSong> _undoStack = <NbsSong>[];
  final List<NbsSong> _redoStack = <NbsSong>[];
  static const int maxHistory = 60;

  // Live keys currently pressed/triggered (for piano highlight animation)
  final Set<int> _playingKeys = <int>{};

  // Getters
  NbsSong get song => _song;
  String get fileName => _fileName;
  bool get isDirty => _dirty;
  EditorTool get tool => _tool;
  int get selectedInstrument => _selectedInstrument;
  int get selectedKey => _selectedKey;
  int get defaultVelocity => _defaultVelocity;
  int get defaultPanning => _defaultPanning;
  int get defaultPitch => _defaultPitch;
  Set<NoteCoord> get selection => _selection;
  bool get hasClipboard => _clipboard.isNotEmpty;
  NoteCoord? get activeNoteCoord => _activeNoteCoord;
  NbsNote? get activeNote =>
      _activeNoteCoord == null ? null : _song.getNote(_activeNoteCoord!.tick, _activeNoteCoord!.layer);
  double get currentTick => _currentTick;
  bool get isPlaying => _isPlaying;
  bool get metronomeEnabled => _metronomeEnabled;
  bool get autoScroll => _autoScroll;
  bool get showPiano => _showPiano;
  bool get showNoteLabels => _showNoteLabels;
  bool get highlightOutOfRange => _highlightOutOfRange;
  double get masterVolume => _masterVolume;
  int get maxPolyphony => _maxPolyphony;
  double get cellWidth => _cellWidth;
  double get cellHeight => _cellHeight;
  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;
  Set<int> get playingKeys => _playingKeys;

  void _pushUndo() {
    // Avoid massive memory duplication on huge Black MIDI by capping stack dynamically
    final cap = _song.totalNotes > 40000 ? 12 : maxHistory;
    _undoStack.add(_song.deepCopy());
    if (_undoStack.length > cap) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
    _dirty = true;
  }

  void undo() {
    if (_undoStack.isEmpty) return;
    _redoStack.add(_song.deepCopy());
    _song = _undoStack.removeLast();
    _selection.clear();
    _activeNoteCoord = null;
    _dirty = true;
    notifyListeners();
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    _undoStack.add(_song.deepCopy());
    _song = _redoStack.removeLast();
    _selection.clear();
    _activeNoteCoord = null;
    _dirty = true;
    notifyListeners();
  }

  void newSong() {
    _song = NbsSong(songName: 'Untitled Song');
    _fileName = 'Untitled.nbs';
    _dirty = false;
    _undoStack.clear();
    _redoStack.clear();
    _selection.clear();
    _activeNoteCoord = null;
    _currentTick = 0;
    _isPlaying = false;
    notifyListeners();
  }

  void loadSong(NbsSong loaded, {String fileName = 'Song.nbs'}) {
    _song = loaded;
    _fileName = fileName;
    _dirty = false;
    _undoStack.clear();
    _redoStack.clear();
    _selection.clear();
    _activeNoteCoord = null;
    _currentTick = 0;
    _isPlaying = false;
    notifyListeners();
  }

  void markSaved(String fileName) {
    _fileName = fileName;
    _dirty = false;
    notifyListeners();
  }

  // Tool & preferences setters
  void setTool(EditorTool t) {
    _tool = t;
    notifyListeners();
  }

  void setSelectedInstrument(int id) {
    _selectedInstrument = id;
    notifyListeners();
  }

  void setSelectedKey(int key) {
    _selectedKey = key.clamp(0, 87);
    notifyListeners();
  }

  void setDefaultNoteProps({int? velocity, int? panning, int? pitch}) {
    if (velocity != null) _defaultVelocity = velocity.clamp(0, 100);
    if (panning != null) _defaultPanning = panning.clamp(0, 200);
    if (pitch != null) _defaultPitch = pitch.clamp(-1200, 1200);
    notifyListeners();
  }

  void setCurrentTick(double tick) {
    _currentTick = math.max(0.0, tick);
    notifyListeners();
  }

  void setPlaying(bool playing) {
    _isPlaying = playing;
    if (!playing) {
      _playingKeys.clear();
    }
    notifyListeners();
  }

  void updatePlayingKeys(Iterable<int> keys) {
    _playingKeys
      ..clear()
      ..addAll(keys);
    notifyListeners();
  }

  void toggleMetronome() {
    _metronomeEnabled = !_metronomeEnabled;
    notifyListeners();
  }

  void toggleAutoScroll() {
    _autoScroll = !_autoScroll;
    notifyListeners();
  }

  void toggleShowPiano() {
    _showPiano = !_showPiano;
    notifyListeners();
  }

  void toggleShowNoteLabels() {
    _showNoteLabels = !_showNoteLabels;
    notifyListeners();
  }

  void toggleHighlightOutOfRange() {
    _highlightOutOfRange = !_highlightOutOfRange;
    notifyListeners();
  }

  void setMasterVolume(double v) {
    _masterVolume = v.clamp(0.0, 1.5);
    notifyListeners();
  }

  void setMaxPolyphony(int v) {
    _maxPolyphony = v.clamp(16, 1024);
    notifyListeners();
  }

  void setZoom({double? cellWidth, double? cellHeight}) {
    if (cellWidth != null) _cellWidth = cellWidth.clamp(12.0, 72.0);
    if (cellHeight != null) _cellHeight = cellHeight.clamp(18.0, 56.0);
    notifyListeners();
  }

  // Note placement & editing
  void placeOrToggleNote(int tick, int layer, {int? overrideKey, int? overrideInstrument}) {
    if (tick < 0 || layer < 0) return;
    _pushUndo();
    _song.leftClicks++;
    final note = NbsNote(
      instrument: overrideInstrument ?? _selectedInstrument,
      key: (overrideKey ?? _selectedKey).clamp(0, 87),
      velocity: _defaultVelocity,
      panning: _defaultPanning,
      pitch: _defaultPitch,
    );
    _song.setNote(tick, layer, note);
    _activeNoteCoord = NoteCoord(tick, layer);
    notifyListeners();
  }

  void eraseNote(int tick, int layer) {
    if (_song.getNote(tick, layer) == null) return;
    _pushUndo();
    _song.rightClicks++;
    _song.removeNote(tick, layer);
    final coord = NoteCoord(tick, layer);
    _selection.remove(coord);
    if (_activeNoteCoord == coord) _activeNoteCoord = null;
    notifyListeners();
  }

  void updateActiveNote({int? key, int? instrument, int? velocity, int? panning, int? pitch}) {
    final c = _activeNoteCoord;
    if (c == null) return;
    final n = _song.getNote(c.tick, c.layer);
    if (n == null) return;
    _pushUndo();
    if (key != null) n.key = key.clamp(0, 87);
    if (instrument != null) n.instrument = instrument;
    if (velocity != null) n.velocity = velocity.clamp(0, 100);
    if (panning != null) n.panning = panning.clamp(0, 200);
    if (pitch != null) n.pitch = pitch.clamp(-1200, 1200);
    notifyListeners();
  }

  void selectSingleNote(int tick, int layer, {bool additive = false}) {
    final coord = NoteCoord(tick, layer);
    if (!additive) _selection.clear();
    if (_song.getNote(tick, layer) != null) {
      if (additive && _selection.contains(coord)) {
        _selection.remove(coord);
      } else {
        _selection.add(coord);
        _activeNoteCoord = coord;
      }
    } else if (!additive) {
      _activeNoteCoord = null;
    }
    notifyListeners();
  }

  void selectRect(int tickA, int layerA, int tickB, int layerB, {bool additive = false}) {
    final tMin = math.min(tickA, tickB);
    final tMax = math.max(tickA, tickB);
    final lMin = math.min(layerA, layerB);
    final lMax = math.max(layerA, layerB);
    if (!additive) _selection.clear();
    for (int t = tMin; t <= tMax; t++) {
      final col = _song.columns[t];
      if (col == null) continue;
      for (final l in col.keys) {
        if (l >= lMin && l <= lMax) {
          _selection.add(NoteCoord(t, l));
        }
      }
    }
    _activeNoteCoord = _selection.isEmpty ? null : _selection.first;
    notifyListeners();
  }

  void selectAll() {
    _selection.clear();
    for (final e in _song.columns.entries) {
      for (final l in e.value.keys) {
        _selection.add(NoteCoord(e.key, l));
      }
    }
    notifyListeners();
  }

  void deselectAll() {
    _selection.clear();
    _activeNoteCoord = null;
    notifyListeners();
  }

  void invertSelection() {
    final next = <NoteCoord>{};
    for (final e in _song.columns.entries) {
      for (final l in e.value.keys) {
        final c = NoteCoord(e.key, l);
        if (!_selection.contains(c)) next.add(c);
      }
    }
    _selection
      ..clear()
      ..addAll(next);
    notifyListeners();
  }

  void selectLayer(int layerIdx) {
    _selection.clear();
    for (final e in _song.columns.entries) {
      if (e.value.containsKey(layerIdx)) {
        _selection.add(NoteCoord(e.key, layerIdx));
      }
    }
    notifyListeners();
  }

  void selectByInstrument(int instrumentId) {
    _selection.clear();
    for (final e in _song.columns.entries) {
      for (final ne in e.value.entries) {
        if (ne.value.instrument == instrumentId) {
          _selection.add(NoteCoord(e.key, ne.key));
        }
      }
    }
    notifyListeners();
  }

  void selectOutOfRange() {
    _selection.clear();
    for (final e in _song.columns.entries) {
      for (final ne in e.value.entries) {
        if (!ne.value.isInMinecraftRange) {
          _selection.add(NoteCoord(e.key, ne.key));
        }
      }
    }
    notifyListeners();
  }

  void deleteSelection() {
    if (_selection.isEmpty) return;
    _pushUndo();
    for (final c in _selection) {
      _song.removeNote(c.tick, c.layer);
    }
    _selection.clear();
    _activeNoteCoord = null;
    notifyListeners();
  }

  void copySelection() {
    if (_selection.isEmpty) return;
    int minT = 1 << 30;
    int minL = 1 << 30;
    for (final c in _selection) {
      if (c.tick < minT) minT = c.tick;
      if (c.layer < minL) minL = c.layer;
    }
    final items = <ClipboardItem>[];
    for (final c in _selection) {
      final n = _song.getNote(c.tick, c.layer);
      if (n != null) {
        items.add(ClipboardItem(c.tick - minT, c.layer - minL, n.copy()));
      }
    }
    _clipboard = items;
    notifyListeners();
  }

  void cutSelection() {
    copySelection();
    deleteSelection();
  }

  void pasteAt(int baseTick, int baseLayer, {bool overwrite = true}) {
    if (_clipboard.isEmpty) return;
    _pushUndo();
    _selection.clear();
    for (final item in _clipboard) {
      final t = baseTick + item.relTick;
      final l = baseLayer + item.relLayer;
      if (!overwrite && _song.getNote(t, l) != null) continue;
      _song.setNote(t, l, item.note.copy());
      _selection.add(NoteCoord(t, l));
    }
    notifyListeners();
  }

  void moveSelection(int deltaTick, int deltaLayer) {
    if (_selection.isEmpty || (deltaTick == 0 && deltaLayer == 0)) return;
    _pushUndo();
    final extracted = <MapEntry<NoteCoord, NbsNote>>[];
    for (final c in _selection) {
      final n = _song.getNote(c.tick, c.layer);
      if (n != null) {
        extracted.add(MapEntry(c, n.copy()));
        _song.removeNote(c.tick, c.layer);
      }
    }
    _selection.clear();
    for (final e in extracted) {
      final nt = math.max(0, e.key.tick + deltaTick);
      final nl = math.max(0, e.key.layer + deltaLayer);
      _song.setNote(nt, nl, e.value);
      _selection.add(NoteCoord(nt, nl));
    }
    notifyListeners();
  }

  // Insert/Delete empty ticks
  void insertTicks(int atTick, int count) {
    if (count <= 0) return;
    _pushUndo();
    final moved = <int, Map<int, NbsNote>>{};
    final keys = _song.columns.keys.where((t) => t >= atTick).toList()..sort((a, b) => b.compareTo(a));
    for (final t in keys) {
      moved[t + count] = _song.columns.remove(t)!;
    }
    _song.columns.addAll(moved);
    _selection.clear();
    notifyListeners();
  }

  void deleteTicks(int atTick, int count) {
    if (count <= 0) return;
    _pushUndo();
    for (int t = atTick; t < atTick + count; t++) {
      _song.columns.remove(t);
    }
    final keys = _song.columns.keys.where((t) => t >= atTick + count).toList()..sort();
    for (final t in keys) {
      _song.columns[t - count] = _song.columns.remove(t)!;
    }
    _selection.clear();
    notifyListeners();
  }

  // Layer operations
  void addLayer({String? name}) {
    _pushUndo();
    _song.layers.add(NbsLayer(name: name ?? 'Layer ${_song.layers.length + 1}'));
    notifyListeners();
  }

  void insertLayerAt(int index) {
    _pushUndo();
    final idx = index.clamp(0, _song.layers.length);
    _song.layers.insert(idx, NbsLayer(name: 'Layer ${idx + 1}'));
    // Shift all notes on layers >= idx down by 1
    for (final col in _song.columns.values) {
      final keys = col.keys.where((l) => l >= idx).toList()..sort((a, b) => b.compareTo(a));
      for (final l in keys) {
        col[l + 1] = col.remove(l)!;
      }
    }
    _selection.clear();
    notifyListeners();
  }

  void deleteLayerAt(int index) {
    if (_song.layers.length <= 1 || index < 0 || index >= _song.layers.length) return;
    _pushUndo();
    _song.layers.removeAt(index);
    for (final col in _song.columns.values) {
      col.remove(index);
      final keys = col.keys.where((l) => l > index).toList()..sort();
      for (final l in keys) {
        col[l - 1] = col.remove(l)!;
      }
    }
    _song.columns.removeWhere((_, c) => c.isEmpty);
    _selection.clear();
    notifyListeners();
  }

  void duplicateLayer(int index) {
    if (index < 0 || index >= _song.layers.length) return;
    _pushUndo();
    insertLayerAt(index + 1);
    _song.layers[index + 1] = _song.layers[index].copy()..name = '${_song.layers[index].name} (Copy)';
    for (final col in _song.columns.values) {
      final n = col[index];
      if (n != null) {
        col[index + 1] = n.copy();
      }
    }
    notifyListeners();
  }

  void swapLayers(int a, int b) {
    if (a == b || a < 0 || b < 0 || a >= _song.layers.length || b >= _song.layers.length) return;
    _pushUndo();
    final tmp = _song.layers[a];
    _song.layers[a] = _song.layers[b];
    _song.layers[b] = tmp;
    for (final col in _song.columns.values) {
      final na = col[a];
      final nb = col[b];
      if (na != null) {
        col[b] = na;
      } else {
        col.remove(b);
      }
      if (nb != null) {
        col[a] = nb;
      } else {
        col.remove(a);
      }
    }
    notifyListeners();
  }

  void updateLayer(int index, {String? name, int? volume, int? stereo, int? lock}) {
    if (index < 0 || index >= _song.layers.length) return;
    final l = _song.layers[index];
    if (name != null) l.name = name;
    if (volume != null) l.volume = volume.clamp(0, 100);
    if (stereo != null) l.stereo = stereo.clamp(0, 200);
    if (lock != null) l.lock = lock.clamp(0, 2);
    _dirty = true;
    notifyListeners();
  }

  // Song properties & custom instruments
  void updateSongProperties({
    String? songName,
    String? songAuthor,
    String? originalAuthor,
    String? description,
    int? tempo,
    int? timeSignature,
    bool? loop,
    int? maxLoopCount,
    int? loopStartTick,
    bool? autoSave,
    int? autoSaveDuration,
  }) {
    _pushUndo();
    if (songName != null) _song.songName = songName;
    if (songAuthor != null) _song.songAuthor = songAuthor;
    if (originalAuthor != null) _song.originalAuthor = originalAuthor;
    if (description != null) _song.description = description;
    if (tempo != null) _song.tempo = tempo.clamp(25, 12000);
    if (timeSignature != null) _song.timeSignature = timeSignature.clamp(2, 8);
    if (loop != null) _song.loop = loop;
    if (maxLoopCount != null) _song.maxLoopCount = maxLoopCount.clamp(0, 255);
    if (loopStartTick != null) _song.loopStartTick = loopStartTick.clamp(0, 65535);
    if (autoSave != null) _song.autoSave = autoSave;
    if (autoSaveDuration != null) _song.autoSaveDuration = autoSaveDuration.clamp(1, 60);
    notifyListeners();
  }

  void addCustomInstrument(NbsInstrument inst) {
    _pushUndo();
    _song.customInstruments.add(inst);
    notifyListeners();
  }

  void removeCustomInstrument(int customIdx) {
    if (customIdx < 0 || customIdx >= _song.customInstruments.length) return;
    _pushUndo();
    _song.customInstruments.removeAt(customIdx);
    notifyListeners();
  }

  void toggleMarker(int tick, {String? label}) {
    if (_song.markers.containsKey(tick)) {
      _song.markers.remove(tick);
    } else {
      _song.markers[tick] = label ?? 'Section @ $tick';
    }
    _dirty = true;
    notifyListeners();
  }

  // Run any macro with full Undo support
  void runMacro(void Function(NbsSong song, Set<NoteCoord> sel) action) {
    _pushUndo();
    action(_song, _selection);
    notifyListeners();
  }

  void runTransformMacro(Set<NoteCoord> Function(NbsSong song, Set<NoteCoord> sel) action) {
    _pushUndo();
    final updated = action(_song, _selection);
    if (_selection.isNotEmpty) {
      _selection
        ..clear()
        ..addAll(updated);
    }
    notifyListeners();
  }

  void compressLayers({bool packNotes = false}) {
    _pushUndo();
    NbsMacros.compressLayers(_song, packNotes: packNotes);
    _selection.clear();
    notifyListeners();
  }
}
