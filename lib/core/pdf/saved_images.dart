import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable, visibleForTesting;

/// The images inside a PDF that PDFium has saved, and putting smaller ones
/// in their place. PDFium always saves the same simple way: one table of
/// objects, none packed into others, every length written out.

/// An image's stored bytes: how many, and a hash of them. It's how an image
/// PDFium finds on a page is found again in the file.
typedef ImageData = ({int length, int hash});

/// A 32-bit FNV-1a hash of [bytes], carrying on from [hash].
int hashBytes(Uint8List bytes, [int hash = 0x811C9DC5]) {
  for (final byte in bytes) {
    hash = ((hash ^ byte) * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}

/// A JPEG waiting in a file of its own, from [start].
typedef StoredJpeg = ({int width, int height, int start, int length});

/// An image in the file PDFium saved: object [number], from [start] to
/// [end].
@immutable
class SavedImage {
  const SavedImage({
    required this.number,
    required this.start,
    required this.end,
    required this.data,
    required this.dict,
    required this.keep,
  });

  final int number;
  final int start;
  final int end;
  final ImageData data;

  /// Everything about it as it's written in the file.
  final String dict;

  /// What a JPEG in its place still needs of that; null when a JPEG can't
  /// take its place.
  final String? keep;

  @override
  bool operator ==(Object other) =>
      other is SavedImage && other.number == number;

  @override
  int get hashCode => number;
}

/// Where every object starts, by its number, and where the table of them
/// does, in a file PDFium saved.
({Map<int, int> objects, int table}) _objectTable(RandomAccessFile file) {
  final length = file.lengthSync();
  String read(int from, int to) {
    file.setPositionSync(from);
    return latin1.decode(file.readSync(to - from));
  }

  final end = read(math.max(0, length - 64), length);
  final table = int.parse(
    RegExp(r'startxref\s+(\d+)').firstMatch(end)!.group(1)!,
  );
  final objects = <int, int>{};
  var number = 0;
  for (final line in read(table, length).split('\r\n').skip(1)) {
    if (line.startsWith('trailer')) break;
    final parts = line.trim().split(' ');
    if (parts.length == 2) {
      number = int.parse(parts[0]);
    } else {
      if (parts[2] == 'n') objects[number] = int.parse(parts[0]);
      number++;
    }
  }
  return (objects: objects, table: table);
}

/// The images in the file at [path], which PDFium saved.
List<SavedImage> savedImages(String path) {
  final file = File(path).openSync();
  try {
    final (:objects, :table) = _objectTable(file);
    final starts = objects.values.toList()..sort();
    final next = {
      for (final (i, start) in starts.indexed)
        start: i + 1 < starts.length ? starts[i + 1] : table,
    };
    String dictOf(int number) {
      final start = objects[number]!;
      file.setPositionSync(start);
      final size = math.min(next[start]! - start, 1 << 16);
      final text = latin1.decode(file.readSync(size));
      final from = text.indexOf('<<');
      return from < 0 ? '' : text.substring(from, _skipValue(text, from));
    }

    final found = <SavedImage>[];
    for (final MapEntry(key: number, value: start) in objects.entries) {
      final dict = dictOf(number);
      if (!dict.contains('/Image')) continue;
      final entries = dictEntries(dict);
      final length = int.tryParse(entries['Length'] ?? '');
      if (entries['Subtype'] != '/Image' || length == null) continue;
      file.setPositionSync(start);
      final head = latin1.decode(
        file.readSync(math.min(next[start]! - start, dict.length + 64)),
      );
      final stream = RegExp(r'stream\r?\n')
          .firstMatch(head.substring(head.indexOf('<<') + dict.length));
      if (stream == null) continue;
      file.setPositionSync(
        start + head.indexOf('<<') + dict.length + stream.end,
      );
      var hash = 0x811C9DC5;
      for (var left = length; left > 0;) {
        final chunk = file.readSync(math.min(left, 1 << 20));
        if (chunk.isEmpty) break;
        hash = hashBytes(chunk, hash);
        left -= chunk.length;
      }
      found.add(
        SavedImage(
          number: number,
          start: start,
          end: next[start]!,
          data: (length: length, hash: hash),
          dict: dict,
          keep: _kept(entries, dictOf),
        ),
      );
    }
    return found;
  } finally {
    file.closeSync();
  }
}

/// See [SavedImage.keep].
String? _kept(Map<String, String> image, String Function(int) dictOf) {
  if (image['ImageMask'] == 'true') return null;
  // One bit per pixel is small already, and a JPEG would blur its edges.
  if (image['BitsPerComponent'] == '1') return null;
  // A colour that's see-through wouldn't stay that exact colour.
  if (image['Mask']?.startsWith('[') ?? false) return null;
  // See-through parts kept inside the image itself.
  if ((image['SMaskInData'] ?? '0') != '0') return null;
  final mask = RegExp(r'^(\d+) \d+ R').firstMatch(image['SMask'] ?? '');
  if (mask != null) {
    // Its colours are mixed with the edge's: both must stay the same size.
    final soft = dictEntries(dictOf(int.parse(mask.group(1)!)));
    if (soft.containsKey('Matte')) return null;
  }
  return [
    for (final key in const [
      'Intent',
      'Interpolate',
      'Mask',
      'OC',
      'SMask',
      'StructParent',
    ])
      if (image[key] case final value?) '/$key $value',
  ].join();
}

/// The entries of the dictionary [dict] (from "<<"), each value as written.
@visibleForTesting
Map<String, String> dictEntries(String dict) {
  final entries = <String, String>{};
  var i = 2;
  while (true) {
    i = _skipSpace(dict, i);
    if (i >= dict.length || dict[i] != '/') return entries;
    final key = _skipValue(dict, i);
    final from = _skipSpace(dict, key);
    final to = _skipValue(dict, from);
    entries[dict.substring(i + 1, key)] = dict.substring(from, to);
    i = to;
  }
}

int _skipSpace(String text, int i) {
  while (i < text.length && ' \r\n\t\f\x00'.contains(text[i])) {
    i++;
  }
  return i;
}

final _reference = RegExp(r'\d+ \d+ R');
const _delimiters = ' \r\n\t\f\x00/[]<>()';

/// Where the value that starts at [i] ends.
int _skipValue(String text, int i) {
  if (i >= text.length) return i;
  if (text.startsWith('<<', i) || text[i] == '[') {
    final close = text[i] == '[' ? ']' : '>>';
    i += close.length;
    while (true) {
      i = _skipSpace(text, i);
      if (i >= text.length) return i;
      if (text.startsWith(close, i)) return i + close.length;
      i = _skipValue(text, i);
    }
  }
  if (text[i] == '<') {
    final end = text.indexOf('>', i);
    return end < 0 ? text.length : end + 1;
  }
  if (text[i] == '(') {
    var depth = 0;
    for (; i < text.length; i++) {
      if (text[i] == r'\') {
        i++;
      } else if (text[i] == '(') {
        depth++;
      } else if (text[i] == ')' && --depth == 0) {
        return i + 1;
      }
    }
    return i;
  }
  if (_reference.matchAsPrefix(text, i) case final reference?) {
    return reference.end;
  }
  do {
    i++;
  } while (i < text.length && !_delimiters.contains(text[i]));
  return i;
}

/// Copies the file at [from], which PDFium saved, to [to] with [jpegs] (kept
/// in the file at [jpegsPath]) in place of their objects. Returns the new
/// file's length.
int writeSwapped(
  String from,
  String to,
  String jpegsPath,
  Map<SavedImage, StoredJpeg> jpegs,
) {
  final source = File(from).openSync();
  final store = jpegs.isEmpty ? null : File(jpegsPath).openSync();
  final out = File(to).openSync(mode: FileMode.write);
  try {
    void copy(RandomAccessFile file, int start, int end) {
      file.setPositionSync(start);
      for (var at = start; at < end;) {
        final chunk = file.readSync(math.min(end - at, 1 << 20));
        if (chunk.isEmpty) throw FileSystemException('Cut short', file.path);
        out.writeFromSync(chunk);
        at += chunk.length;
      }
    }

    final (objects: _, :table) = _objectTable(source);
    var at = 0;
    // How far what follows each swapped object has moved.
    final moves = <(int, int)>[];
    final swapped = jpegs.keys.toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    for (final object in swapped) {
      final (:width, :height, :start, :length) = jpegs[object]!;
      copy(source, at, object.start);
      out.writeFromSync(
        latin1.encode(
          '${object.number} 0 obj\r\n<</Type/XObject/Subtype/Image'
          '/Width $width/Height $height/ColorSpace/DeviceRGB'
          '/BitsPerComponent 8/Filter/DCTDecode/Length $length'
          '${object.keep}>>stream\r\n',
        ),
      );
      copy(store!, start, start + length);
      out.writeFromSync(latin1.encode('\r\nendstream\r\nendobj\r\n'));
      at = object.end;
      moves.add((object.end, out.positionSync() - object.end));
    }
    copy(source, at, table);

    int moved(int offset) {
      var by = 0;
      for (final (end, move) in moves) {
        if (offset < end) break;
        by = move;
      }
      return offset + by;
    }

    final newTable = out.positionSync();
    source.setPositionSync(table);
    final rest = latin1.decode(source.readSync(source.lengthSync() - table));
    final trailer = rest.indexOf('trailer');
    final offsets = rest
        .substring(0, trailer)
        .replaceAllMapped(
          RegExp(r'(\d{10}) (\d{5} n)'),
          (m) => '${'${moved(int.parse(m[1]!))}'.padLeft(10, '0')} ${m[2]}',
        );
    final end = rest
        .substring(trailer)
        .replaceFirst(RegExp(r'startxref\s+\d+'), 'startxref\r\n$newTable');
    out
      ..writeFromSync(latin1.encode('$offsets$end'))
      ..flushSync();
    return out.positionSync();
  } finally {
    source.closeSync();
    store?.closeSync();
    out.closeSync();
  }
}
