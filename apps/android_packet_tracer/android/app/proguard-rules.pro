# Flutter embedding, engine, and generated plugin registrant
-keep class io.flutter.** { *; }

# file_picker (android_file_picker)
-keep class com.mr.flutter.plugin.filepicker.** { *; }

# share_plus (SharePlusPlugin, ShareFileProvider, SharePlusPendingIntent)
-keep class dev.fluttercommunity.plus.share.** { *; }

# path_provider_android (via jni / jni_flutter)
-keep class com.github.dart_lang.jni.** { *; }
-keep class com.github.dart_lang.jni_flutter.** { *; }

# Flutter engine optional Play Store deferred-components references (unused in offline build)
-dontwarn com.google.android.play.core.splitcompat.SplitCompatApplication
-dontwarn com.google.android.play.core.splitinstall.SplitInstallException
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManager
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManagerFactory
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest$Builder
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest
-dontwarn com.google.android.play.core.splitinstall.SplitInstallSessionState
-dontwarn com.google.android.play.core.splitinstall.SplitInstallStateUpdatedListener
-dontwarn com.google.android.play.core.tasks.OnFailureListener
-dontwarn com.google.android.play.core.tasks.OnSuccessListener
-dontwarn com.google.android.play.core.tasks.Task

