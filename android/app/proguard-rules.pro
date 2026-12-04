# =====================================================================
# StreamX — custom R8 / ProGuard rules (Phase 17 release hardening)
#
# NOTE: Flutter's Gradle plugin injects its own baseline rules, and every
# plugin (video_player, supabase_flutter, url_launcher, ...) ships
# consumer-rules.pro files that R8 applies automatically. This file only
# carries app-specific hardening flags.
# =====================================================================

# ---------------------------------------------------------------------
# CRITICAL FIX: WorkManager / Room / SQLite keep rules.
#
# Startup crash on release builds:
#   java.lang.RuntimeException: Unable to get provider
#   androidx.startup.InitializationProvider: ... Failed to create an
#   instance of androidx.work.impl.WorkDatabase
#
# R8 was stripping/renaming WorkManager's internal database (WorkDatabase
# is a Room database) and its Room/SQLite annotation-derived
# implementations. Keep the whole androidx.work graph plus the SQLite
# driver and any RoomDatabase implementation untouched so the
# InitializationProvider can construct the database at process start.
#
# Note: WorkManager's own bundled rule file (androidx/work/proguard.pro)
# is normally merged into R8 automatically as an AAR consumer rule, so no
# explicit `-include` is needed here — if AGP ever skips it, the keeps
# below already cover every class it preserves.
# ---------------------------------------------------------------------
-keep class androidx.work.** { *; }
-keep class androidx.work.impl.** { *; }
-keep class androidx.sqlite.** { *; }
-keep class * extends androidx.room.RoomDatabase { *; }
-dontwarn androidx.work.impl.background.systemjob.**

# ---------------------------------------------------------------------
# General hardening (unchanged).
# ---------------------------------------------------------------------
-repackageclasses 'streamx'

# Keep source-line info minimal but crash-understandable: obfuscated stack
# traces stay deobfuscatable through the generated mapping file
# (build/<app>/outputs/mapping/release/mapping.txt).
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
