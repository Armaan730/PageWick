import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';

/// SHA-256 of the whole file, as lowercase hex. This is a document's identity
/// (PLAN.md, design rule 2). Runs in a background isolate and streams the
/// file, so a 200 MB PDF neither freezes the UI nor fills memory.
Future<String> sha256OfFile(String path) => Isolate.run(
  () async => (await sha256.bind(File(path).openRead()).first).toString(),
);
