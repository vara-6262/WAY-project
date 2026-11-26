# === flutter_local_notifications ===
# Causa n.1 delle notifiche che "funzionano in debug ma non in release":
# con R8/minify attivo, Gson perde la firma generica (TypeToken) usata per
# serializzare le notifiche PROGRAMMATE -> zonedSchedule fallisce in silenzio.
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keepattributes InnerClasses, EnclosingMethod

# Evita che R8 rimuova i costruttori generici usati da Gson via reflection.
-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}
-keep class * extends com.google.gson.reflect.TypeToken { *; }

# Ricevitori di sistema del plugin (alarm programmate + riavvio del device).
-keep class com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver { *; }
-keep class com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver { *; }
