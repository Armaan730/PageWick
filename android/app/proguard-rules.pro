# Rules for R8, which shrinks the release build. Flutter's Gradle plugin
# adds this file to the release build when it exists.

# ML Kit (the document scanner) starts by creating the registrars named in
# its manifest entries through their no-argument constructors, by
# reflection. Their library's own rule keeps the classes but not the
# constructors, and R8's full mode (the default since AGP 8) then removes
# them: ML Kit never starts, and the scanner fails with a
# NullPointerException in the release build only (docs/gotchas.md).
-keep class * implements com.google.firebase.components.ComponentRegistrar {
    <init>();
}
