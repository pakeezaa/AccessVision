# Google ML Kit text recognition: the Flutter plugin mentions the Chinese,
# Devanagari, Japanese and Korean recognisers, but this app only uses the
# Latin one. Tell R8 it is fine that those optional classes are not included.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# TensorFlow Lite (object detection): keep its classes and ignore the
# optional GPU delegate that is not bundled.
-keep class org.tensorflow.lite.** { *; }
-dontwarn org.tensorflow.lite.gpu.**
