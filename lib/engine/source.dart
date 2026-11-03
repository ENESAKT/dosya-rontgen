/// Random-access byte source so large files are never read whole.
library;

import 'dart:io';
import 'dart:typed_data';

abstract class FileSource {
  int get length;

  /// Reads up to [count] bytes at [offset]; clamped to the file end.
  Uint8List read(int offset, int count);

  void close() {}
}

class BytesSource extends FileSource {
  BytesSource(this._bytes);
  final Uint8List _bytes;

  @override
  int get length => _bytes.length;

  @override
  Uint8List read(int offset, int count) {
    if (offset < 0 || offset >= _bytes.length || count <= 0) {
      return Uint8List(0);
    }
    final end = offset + count > _bytes.length ? _bytes.length : offset + count;
    return Uint8List.sublistView(_bytes, offset, end);
  }
}

class RandomAccessFileSource extends FileSource {
  RandomAccessFileSource(String path)
      : _file = File(path).openSync(),
        length = File(path).lengthSync();

  final RandomAccessFile _file;

  @override
  final int length;

  @override
  Uint8List read(int offset, int count) {
    if (offset < 0 || offset >= length || count <= 0) return Uint8List(0);
    _file.setPositionSync(offset);
    return _file.readSync(count);
  }

  @override
  void close() => _file.closeSync();
}
