import 'package:flutter/foundation.dart';

/// Whether this is the Windows app. Everything that isn't Windows takes
/// Android's way, so nothing changes there.
///
/// Tests count as Android, on a Windows PC too; one about Windows sets
/// `debugDefaultTargetPlatformOverride`.
bool get onWindows => defaultTargetPlatform == TargetPlatform.windows;
