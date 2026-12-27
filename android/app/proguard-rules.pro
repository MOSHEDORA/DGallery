# Preserve Google ML Kit Vision & Face Detection classes (prevents release-only
# NullPointerException: Object.getClass() on null object reference)
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_face.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_text_bundled_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_barcode.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_barcode_bundled.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_label.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_label_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_vision_common.** { *; }
-keep class com.google.android.gms.internal.mlkit_common.** { *; }
-keep class com.google.android.gms.vision.** { *; }
-keep class com.google.android.gms.common.** { *; }
-keep class com.google.android.gms.dynamite.** { *; }
-keep class com.google.android.odml.** { *; }
-keep class com.google_mlkit_face_detection.** { *; }
-keep class com.google_mlkit_text_recognition.** { *; }
-keep class com.google_mlkit_barcode_scanning.** { *; }
-keep class com.google_mlkit_image_labeling.** { *; }
-keep class com.google_mlkit_commons.** { *; }
-keepclassmembers class * {
    @com.google.mlkit.** <methods>;
    @com.google.android.gms.common.annotation.KeepName <methods>;
    @com.google.android.gms.common.annotation.KeepName <fields>;
}

# Preserve Flutter plugins using reflection / JNI
-keep class com.antonkarpenko.** { *; }
-keep class com.arthenica.** { *; }
-keep class com.bumptech.glide.** { *; }
-keep class com.baseflow.geocoding.** { *; }
-keep class com.github.dart_lang.jni.** { *; }
-keep class com.fluttercandies.photo_manager.** { *; }
-keep class androidx.work.** { *; }
-keep class dev.fluttercommunity.workmanager.** { *; }
-keep class org.tensorflow.lite.** { *; }
-keep class com.google.ai.edge.litert.** { *; }

-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod,Exceptions

-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.**
-dontwarn com.google.android.odml.**
-dontwarn com.google.firebase.**
-dontwarn javax.annotation.**
-dontwarn org.tensorflow.lite.**
-dontwarn com.google.ai.edge.litert.**
