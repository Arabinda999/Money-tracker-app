# -----------------------------------------------------------------------------
# Release minification and resource shrinking are ENABLED in
# android/app/build.gradle.kts (`isMinifyEnabled = true`,
# `isShrinkResources = true`). These keep rules are required for the release
# build to work: see docs/RELEASING.md for the smoke test every release runs.
#
# They matter because the app ships a lot of JNI/reflection-heavy native code:
#   * SQLite / SQLCipher native libs are found by class name + JNI symbols.
#   * ML Kit is loaded reflectively through bundled model assets.
#   * flutter_secure_storage uses Google Tink at runtime.
#   * flutter_local_notifications deserialises scheduled payloads with Gson.
# Strip any of these and the release build crashes or hangs at startup while
# the debug build (no shrinking) keeps working.
# -----------------------------------------------------------------------------

# --- SQLite / SQLCipher (JNI + native methods) ---
-keep class org.sqlite.** { *; }
-keep class net.sqlcipher.** { *; }
-keep class net.zetetic.** { *; }
-keepclasseswithmembernames,includedescriptorclasses class * {
    native <methods>;
}
-dontwarn org.sqlite.**

# --- ML Kit (text recognition) ---
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.internal.mlkit_**

# --- flutter_secure_storage (Google Tink) ---
-keep class com.google.crypto.tink.** { *; }
-dontwarn com.google.crypto.tink.**

# --- flutter_local_notifications (Gson de/serialization) ---
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature
-keepattributes *Annotation*

# --- Kotlin metadata + Flutter embedding ---
-keep class kotlin.Metadata { *; }
-keep class io.flutter.** { *; }
-dontwarn io.flutter.embedding.**
