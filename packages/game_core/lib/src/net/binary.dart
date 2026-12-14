import 'dart:convert';
import 'dart:typed_data';

/// Little-endian binary writer (works on the VM and on the web: no 64-bit
/// integers).
class BinWriter {
  Uint8List _buf;
  late ByteData _bd;
  int _len = 0;

  BinWriter([int capacity = 1024]) : _buf = Uint8List(capacity) {
    _bd = ByteData.view(_buf.buffer);
  }

  int get length => _len;

  void _ensure(int n) {
    if (_len + n <= _buf.length) return;
    var cap = _buf.length * 2;
    while (cap < _len + n) {
      cap *= 2;
    }
    final nb = Uint8List(cap)..setRange(0, _len, _buf);
    _buf = nb;
    _bd = ByteData.view(_buf.buffer);
  }

  void u8(int v) {
    _ensure(1);
    _bd.setUint8(_len, v & 0xFF);
    _len += 1;
  }

  void i8(int v) {
    _ensure(1);
    _bd.setInt8(_len, v.clamp(-128, 127));
    _len += 1;
  }

  void boolean(bool v) => u8(v ? 1 : 0);

  void u16(int v) {
    _ensure(2);
    _bd.setUint16(_len, v.clamp(0, 0xFFFF), Endian.little);
    _len += 2;
  }

  void i16(int v) {
    _ensure(2);
    _bd.setInt16(_len, v.clamp(-32768, 32767), Endian.little);
    _len += 2;
  }

  void u32(int v) {
    _ensure(4);
    _bd.setUint32(_len, v & 0xFFFFFFFF, Endian.little);
    _len += 4;
  }

  void f32(double v) {
    _ensure(4);
    _bd.setFloat32(_len, v, Endian.little);
    _len += 4;
  }

  void f64(double v) {
    _ensure(8);
    _bd.setFloat64(_len, v, Endian.little);
    _len += 8;
  }

  void str(String s) {
    final b = utf8.encode(s);
    u16(b.length);
    _ensure(b.length);
    _buf.setRange(_len, _len + b.length, b);
    _len += b.length;
  }

  Uint8List bytes() => Uint8List.fromList(Uint8List.view(_buf.buffer, 0, _len));
}

class BinReader {
  final Uint8List _buf;
  final ByteData _bd;
  int _pos = 0;

  BinReader(Uint8List data)
      : _buf = data,
        _bd = ByteData.view(data.buffer, data.offsetInBytes, data.lengthInBytes);

  bool get hasMore => _pos < _buf.length;

  int u8() => _bd.getUint8(_pos++);
  int i8() => _bd.getInt8(_pos++);
  bool boolean() => u8() != 0;

  int u16() {
    final v = _bd.getUint16(_pos, Endian.little);
    _pos += 2;
    return v;
  }

  int i16() {
    final v = _bd.getInt16(_pos, Endian.little);
    _pos += 2;
    return v;
  }

  int u32() {
    final v = _bd.getUint32(_pos, Endian.little);
    _pos += 4;
    return v;
  }

  double f32() {
    final v = _bd.getFloat32(_pos, Endian.little);
    _pos += 4;
    return v;
  }

  double f64() {
    final v = _bd.getFloat64(_pos, Endian.little);
    _pos += 8;
    return v;
  }

  String str() {
    final n = u16();
    final s = utf8.decode(Uint8List.sublistView(_buf, _pos, _pos + n),
        allowMalformed: true);
    _pos += n;
    return s;
  }
}
