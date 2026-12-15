# Flutter core & engine
-keep class io.flutter.** { *; }
-dontwarn io.flutter.**

# Google Play Services, Mobile Ads and UMP consent
-keep class com.google.android.gms.** { *; }
-dontwarn com.google.android.gms.**
-keep class com.google.android.ump.** { *; }
-dontwarn com.google.android.ump.**

# WorkManager: its Room database implementation is created reflectively.
# Stripping it crashed a sibling app on open in release (securityplusprep
# 1.0.0+2) while debug and seeded emulator runs stayed green.
-keep class androidx.work.** { *; }
-keep class androidx.work.impl.WorkDatabase_Impl { *; }
-dontwarn androidx.work.**

# RevenueCat and Google Play Billing
-keep class com.revenuecat.** { *; }
-dontwarn com.revenuecat.**
-keep class com.android.billingclient.** { *; }
-dontwarn com.android.billingclient.**

# Mediation adapters, if added later
-keep class com.unity3d.ads.** { *; }
-keep class com.google.ads.mediation.unity.** { *; }
-dontwarn com.unity3d.ads.**
-dontwarn com.google.ads.mediation.unity.**

# Generic serialization / enums
-keepattributes *Annotation*, Signature, InnerClasses, EnclosingMethod
-keepclassmembers enum * { *; }
-keepclassmembers class * implements java.io.Serializable {
    static final long serialVersionUID;
    private static final java.io.ObjectStreamField[] serialPersistentFields;
    private void writeObject(java.io.ObjectOutputStream);
    private void readObject(java.io.ObjectInputStream);
    java.lang.Object writeReplace();
    java.lang.Object readResolve();
}
