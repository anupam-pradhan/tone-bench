# Keep Flutter & audio/record plugins safe under R8 release shrinking
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class com.llfbandit.record.** { *; }
-keep class xyz.luan.audioplayers.** { *; }
-keep class dev.fluttercommunity.plus.share.** { *; }
-keep class com.baseflow.permissionhandler.** { *; }
-keep class com.android.billingclient.** { *; }
-dontwarn java.lang.invoke.**
# Flutter refers to Play Core for deferred components, which this app does not use.
-dontwarn com.google.android.play.core.**
