import 'dart:io';
import 'dart:typed_data';

/// 2xray split tunnel: turns IP rule entries into CIDR routes for the TUN.
///
/// Literal addresses and CIDRs are normalized; `geoip:CODE` and
/// `ext:FILE:CODE` entries are read from the installed Geodata files. Missing
/// files, unknown codes and reversed (`!`) entries expand to nothing.
abstract final class GeoIpCidrs {
  static List<String> expand(
    Iterable<String> entries, {
    required String datDir,
    bool ipv6 = true,
  }) {
    final wanted = <String, Set<String>>{};
    final result = <String>{};
    for (final raw in entries) {
      final entry = raw.trim();
      if (entry.isEmpty || entry.startsWith('!')) continue;
      final lower = entry.toLowerCase();
      if (lower.startsWith('geoip:')) {
        final code = entry.substring(6).trim();
        if (code.isEmpty || code.startsWith('!')) continue;
        (wanted['geoip.dat'] ??= <String>{}).add(code.toUpperCase());
      } else if (lower.startsWith('ext:')) {
        final parts = entry.split(':');
        if (parts.length < 3) continue;
        final code = parts.sublist(2).join(':').trim();
        if (code.isEmpty || code.startsWith('!')) continue;
        (wanted[parts[1].trim()] ??= <String>{}).add(code.toUpperCase());
      } else {
        final cidr = literal(entry, ipv6: ipv6);
        if (cidr != null) result.add(cidr);
      }
    }
    for (final item in wanted.entries) {
      try {
        final bytes = File(
          '$datDir${Platform.pathSeparator}${item.key}',
        ).readAsBytesSync();
        result.addAll(read(bytes, item.value, ipv6: ipv6));
      } catch (_) {
        // Xray reports a missing file or code itself when the rule loads.
      }
    }
    return result.toList();
  }

  /// `1.2.3.4` → `1.2.3.4/32`; `10.1.2.3/8` → `10.0.0.0/8`.
  static String? literal(String value, {bool ipv6 = true}) {
    final parts = value.split('/');
    if (parts.length > 2) return null;
    final address = InternetAddress.tryParse(parts.first.trim());
    if (address == null) return null;
    final raw = address.rawAddress;
    if (raw.length == 16 && !ipv6) return null;
    final max = raw.length * 8;
    final prefix = parts.length == 2 ? int.tryParse(parts[1].trim()) : max;
    if (prefix == null || prefix < 0 || prefix > max) return null;
    return _format(Uint8List.fromList(raw), prefix);
  }

  /// Reads the CIDRs of [codes] (upper case) from a geoip.dat document.
  static List<String> read(
    Uint8List data,
    Set<String> codes, {
    bool ipv6 = true,
  }) {
    final out = <String>[];
    var pos = 0;
    while (pos < data.length) {
      final (key, afterKey) = _varint(data, pos);
      pos = afterKey;
      final field = key >> 3;
      final type = key & 7;
      if (field == 1 && type == 2) {
        final (length, start) = _varint(data, pos);
        final end = start + length;
        if (end > data.length) break;
        _geoIp(data, start, end, codes, out, ipv6);
        pos = end;
      } else {
        pos = _skip(data, pos, type);
      }
    }
    return out;
  }

  static void _geoIp(
    Uint8List data,
    int start,
    int end,
    Set<String> codes,
    List<String> out,
    bool ipv6,
  ) {
    String? code;
    var reverse = false;
    final cidrs = <(int, int)>[];
    var pos = start;
    while (pos < end) {
      final (key, afterKey) = _varint(data, pos);
      pos = afterKey;
      final field = key >> 3;
      final type = key & 7;
      if (type == 2) {
        final (length, valueStart) = _varint(data, pos);
        final valueEnd = valueStart + length;
        if (field == 1) {
          code = String.fromCharCodes(data, valueStart, valueEnd).toUpperCase();
          if (!codes.contains(code)) return;
        } else if (field == 2) {
          cidrs.add((valueStart, valueEnd));
        }
        pos = valueEnd;
      } else if (field == 3 && type == 0) {
        final (value, next) = _varint(data, pos);
        reverse = value != 0;
        pos = next;
      } else {
        pos = _skip(data, pos, type);
      }
    }
    if (code == null || !codes.contains(code) || reverse) return;
    for (final (cidrStart, cidrEnd) in cidrs) {
      final cidr = _cidr(data, cidrStart, cidrEnd, ipv6);
      if (cidr != null) out.add(cidr);
    }
  }

  static String? _cidr(Uint8List data, int start, int end, bool ipv6) {
    Uint8List? ip;
    var prefix = -1;
    var pos = start;
    while (pos < end) {
      final (key, afterKey) = _varint(data, pos);
      pos = afterKey;
      final field = key >> 3;
      final type = key & 7;
      if (field == 1 && type == 2) {
        final (length, valueStart) = _varint(data, pos);
        ip = Uint8List.sublistView(data, valueStart, valueStart + length);
        pos = valueStart + length;
      } else if (field == 2 && type == 0) {
        final (value, next) = _varint(data, pos);
        prefix = value;
        pos = next;
      } else {
        pos = _skip(data, pos, type);
      }
    }
    if (ip == null || (ip.length != 4 && ip.length != 16)) return null;
    if (ip.length == 16 && !ipv6) return null;
    // Proto3 omits a zero prefix; never turn that into a default route.
    if (prefix <= 0 || prefix > ip.length * 8) return null;
    return _format(Uint8List.fromList(ip), prefix);
  }

  static String _format(Uint8List bytes, int prefix) {
    for (var i = 0; i < bytes.length; i++) {
      final bits = prefix - i * 8;
      if (bits >= 8) continue;
      bytes[i] = bits <= 0 ? 0 : bytes[i] & ((0xff << (8 - bits)) & 0xff);
    }
    return '${InternetAddress.fromRawAddress(bytes).address}/$prefix';
  }

  static (int, int) _varint(Uint8List data, int start) {
    var result = 0;
    var shift = 0;
    var pos = start;
    while (true) {
      if (pos >= data.length) {
        throw const FormatException('Truncated Geodata varint');
      }
      final byte = data[pos++];
      result |= (byte & 0x7f) << shift;
      if ((byte & 0x80) == 0) return (result, pos);
      shift += 7;
      if (shift > 63) throw const FormatException('Invalid Geodata varint');
    }
  }

  static int _skip(Uint8List data, int pos, int type) {
    switch (type) {
      case 0:
        return _varint(data, pos).$2;
      case 1:
        return pos + 8;
      case 2:
        final (length, start) = _varint(data, pos);
        return start + length;
      case 5:
        return pos + 4;
      default:
        throw const FormatException('Unsupported Geodata wire type');
    }
  }
}
