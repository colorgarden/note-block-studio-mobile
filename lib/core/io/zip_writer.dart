import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Pure-Dart ZIP Archive Writer (Deflate + CRC32) with zero third-party dependencies.
class ZipWriter {
  final List<_ZipEntry> _entries = <_ZipEntry>[];

  void addString(String path, String content) {
    addBytes(path, Uint8List.fromList(utf8.encode(content)));
  }

  void addBytes(String path, Uint8List data) {
    final normalized = path.replaceAll('\\', '/');
    final compressed = Uint8List.fromList(ZLibCodec(raw: true, level: 6).encode(data));
    final useDeflate = compressed.length < data.length;
    _entries.add(_ZipEntry(
      nameBytes: Uint8List.fromList(utf8.encode(normalized)),
      uncompressedSize: data.length,
      compressedData: useDeflate ? compressed : data,
      method: useDeflate ? 8 : 0,
      crc32: _crc32(data),
    ));
  }

  Uint8List build() {
    final out = BytesBuilder();
    final centralDir = BytesBuilder();
    int offset = 0;

    for (final e in _entries) {
      final localOffset = offset;
      // Local File Header (30 bytes + name)
      final lfh = ByteData(30);
      lfh.setUint32(0, 0x04034B50, Endian.little);
      lfh.setUint16(4, 20, Endian.little); // version needed
      lfh.setUint16(6, 0x0800, Endian.little); // UTF-8 flag
      lfh.setUint16(8, e.method, Endian.little);
      lfh.setUint16(10, 0, Endian.little); // mod time
      lfh.setUint16(12, 0x5421, Endian.little); // mod date
      lfh.setUint32(14, e.crc32, Endian.little);
      lfh.setUint32(18, e.compressedData.length, Endian.little);
      lfh.setUint32(22, e.uncompressedSize, Endian.little);
      lfh.setUint16(26, e.nameBytes.length, Endian.little);
      lfh.setUint16(28, 0, Endian.little);

      out.add(lfh.buffer.asUint8List());
      out.add(e.nameBytes);
      out.add(e.compressedData);
      offset += 30 + e.nameBytes.length + e.compressedData.length;

      // Central Directory Entry (46 bytes + name)
      final cd = ByteData(46);
      cd.setUint32(0, 0x02014B50, Endian.little);
      cd.setUint16(4, 20, Endian.little);
      cd.setUint16(6, 20, Endian.little);
      cd.setUint16(8, 0x0800, Endian.little);
      cd.setUint16(10, e.method, Endian.little);
      cd.setUint16(12, 0, Endian.little);
      cd.setUint16(14, 0x5421, Endian.little);
      cd.setUint32(16, e.crc32, Endian.little);
      cd.setUint32(20, e.compressedData.length, Endian.little);
      cd.setUint32(24, e.uncompressedSize, Endian.little);
      cd.setUint16(28, e.nameBytes.length, Endian.little);
      cd.setUint16(30, 0, Endian.little);
      cd.setUint16(32, 0, Endian.little);
      cd.setUint16(34, 0, Endian.little);
      cd.setUint16(36, 0, Endian.little);
      cd.setUint32(38, 0, Endian.little);
      cd.setUint32(42, localOffset, Endian.little);

      centralDir.add(cd.buffer.asUint8List());
      centralDir.add(e.nameBytes);
    }

    final cdBytes = centralDir.toBytes();
    final cdOffset = offset;
    out.add(cdBytes);

    // End of Central Directory (22 bytes)
    final eocd = ByteData(22);
    eocd.setUint32(0, 0x06054B50, Endian.little);
    eocd.setUint16(4, 0, Endian.little);
    eocd.setUint16(6, 0, Endian.little);
    eocd.setUint16(8, _entries.length, Endian.little);
    eocd.setUint16(10, _entries.length, Endian.little);
    eocd.setUint32(12, cdBytes.length, Endian.little);
    eocd.setUint32(16, cdOffset, Endian.little);
    eocd.setUint16(20, 0, Endian.little);
    out.add(eocd.buffer.asUint8List());

    return out.toBytes();
  }

  static final List<int> _crcTable = _buildCrcTable();

  static List<int> _buildCrcTable() {
    final table = List<int>.filled(256, 0);
    for (int i = 0; i < 256; i++) {
      int c = i;
      for (int k = 0; k < 8; k++) {
        c = ((c & 1) != 0) ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
      }
      table[i] = c & 0xFFFFFFFF;
    }
    return table;
  }

  static int _crc32(Uint8List data) {
    int crc = 0xFFFFFFFF;
    for (int i = 0; i < data.length; i++) {
      crc = _crcTable[(crc ^ data[i]) & 0xFF] ^ (crc >>> 8);
    }
    return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }
}

class _ZipEntry {
  final Uint8List nameBytes;
  final int uncompressedSize;
  final Uint8List compressedData;
  final int method;
  final int crc32;

  _ZipEntry({
    required this.nameBytes,
    required this.uncompressedSize,
    required this.compressedData,
    required this.method,
    required this.crc32,
  });
}
