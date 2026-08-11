# Push Notification Diagnostic Report

**Application:** PortScan (Expertise Manager)  
**Generated:** 2026-07-21  
**Purpose:** Provide a complete technical overview of the push notification implementation so another AI engineer can determine why notifications are not working.

---

## 1. Project Overview

| Item                        | Value                                                                  |
|-----------------------------|------------------------------------------------------------------------|
| Application name            | PortScan (package: `expertise_manager`)                                |
| Framework and version       | Flutter (Dart SDK `^3.12.2`)                                           |
| Programming language        | Dart (client), TypeScript/Deno (backend Edge Functions)                |
| Backend technology          | Supabase (PostgreSQL, Edge Functions, Realtime, Auth)                  |
| Database                    | PostgreSQL (Supabase-hosted)                                           |
| Cloud provider              | Supabase Cloud + Firebase (for push delivery only)                     |
| Push notification provider  | Firebase Cloud Messaging (FCM) via HTTP v1 API                        |

---

## 2. Architecture

### Notification Flow Diagram

```
User Action (e.g., vehicle import, chat message, vehicle found)
       ↓
Database Mutation (INSERT / UPDATE on Supabase PostgreSQL)
       ↓
┌──────────────────────────────────────────────────────────────┐
│  PATH A: In-App Notifications (Supabase Realtime)           │
│                                                              │
│  PostgreSQL Trigger Function                                 │
│       ↓                                                      │
│  INSERT INTO public.notifications                            │
│       ↓                                                      │
│  Supabase Realtime (notifications table in publication)      │
│       ↓                                                      │
│  Flutter client (NotificationRepository.watchNotifications)  │
│       ↓                                                      │
│  In-app notification bell / list UI                          │
└──────────────────────────────────────────────────────────────┘

┌──────────────────────────────────────────────────────────────┐
│  PATH B: Push Notifications (FCM via Edge Function)          │
│                                                              │
│  Client-side Dart code (explicit invocation)                 │
│       ↓                                                      │
│  supabase.functions.invoke('send-push', body: {...})         │
│       ↓                                                      │
│  Supabase Edge Function: send-push/index.ts                 │
│       ↓                                                      │
│  Query member_devices table for FCM tokens                   │
│       ↓                                                      │
│  OAuth2 JWT → Google access token (service account)          │
│       ↓                                                      │
│  POST to FCM HTTP v1 API                                     │
│       ↓                                                      │
│  FCM delivers to Android/iOS device                          │
│       ↓                                                      │
│  FirebaseMessaging.onMessage listener (foreground only)       │
│       ↓                                                      │
│  flutter_local_notifications shows system notification        │
└──────────────────────────────────────────────────────────────┘
```

### Step-by-step explanation

1. **User Action:** A user performs an action in the app (e.g., imports vehicles, sends a chat message, marks a vehicle as found/done).
2. **Database Mutation:** The Dart client writes to a Supabase table (`vehicles`, `reserve_inspections`, `inspections`, `chat_messages`).
3. **PATH A — In-App Notification:** PostgreSQL `AFTER INSERT/UPDATE` triggers fire and insert a row into the `notifications` table. The Flutter client subscribes to this table via Supabase Realtime streams and renders in-app notifications.
4. **PATH B — Push Notification:** Specific Dart code paths explicitly invoke the `send-push` Supabase Edge Function with a target `member_id`, title, body, and data payload. The Edge Function looks up the member's FCM tokens from the `member_devices` table, authenticates with Firebase using a service account, and sends the notification via the FCM HTTP v1 API.
5. **Device Receipt:** The `FirebaseMessaging.onMessage` listener in `PushNotificationService` receives the notification while the app is in the foreground and uses `flutter_local_notifications` to display it as a system notification.

**Key observation:** PATH A (in-app) and PATH B (push) are **completely independent**. In-app notifications are driven by database triggers; push notifications are driven by explicit Dart code calling the Edge Function. There is **no database trigger that automatically fires push notifications** — push is only sent when Dart code explicitly calls `send-push`.

---

## 3. Client Configuration

### Notification library used

| Library                       | Purpose                                                   |
|-------------------------------|-----------------------------------------------------------|
| `firebase_messaging: ^16.4.1` | FCM token retrieval, foreground message listener           |
| `flutter_local_notifications: ^18.0.1` | Display system-level notifications in foreground   |
| `firebase_core: ^4.11.0`     | Firebase SDK initialization (required by firebase_messaging) |

### Installed package versions (from `pubspec.yaml`)

```yaml
firebase_core: ^4.11.0
firebase_messaging: ^16.4.1
flutter_local_notifications: ^18.0.1
```

### Initialization code

**File:** `lib/main.dart` (lines 93–106)

```dart
// Listen to session changes to register push notification tokens dynamically
ref.listen<AppSession?>(sessionProvider, (previous, next) {
  if (next != null && next.companyId.isNotEmpty && next.memberId.isNotEmpty) {
    final supabase = Supabase.instance.client;
    PushNotificationService.initialize(supabase, next.companyId, next.memberId);
  }
});

// Initialize push notifications immediately if already logged in on startup
final session = ref.read(sessionProvider);
if (session != null && session.companyId.isNotEmpty && session.memberId.isNotEmpty) {
  final supabase = Supabase.instance.client;
  PushNotificationService.initialize(supabase, session.companyId, session.memberId);
}
```

**File:** `lib/core/services/push_notification_service.dart` (lines 66–77)

```dart
static Future<void> initialize(
  SupabaseClient supabase,
  String companyId,
  String memberId,
) async {
  try {
    final service = PushNotificationService();
    await service.initialise(memberId);
  } catch (e) {
    debugPrint('[PUSH] Static initialize error: $e');
  }
}
```

> **⚠️ CRITICAL FINDING:** There is **no call to `Firebase.initializeApp()`** anywhere in the codebase. The `PushNotificationService` directly accesses `FirebaseMessaging.instance` without initializing Firebase first. This will cause a `FirebaseException` at runtime on every platform because Firebase has not been initialized.

### Permission request code

**File:** `lib/core/services/push_notification_service.dart` (lines 11–18)

```dart
final settings = await _messaging.requestPermission(
  alert: true, badge: true, sound: true,
);
if (settings.authorizationStatus != AuthorizationStatus.authorized &&
    settings.authorizationStatus != AuthorizationStatus.provisional) {
  debugPrint('[PUSH] Permission denied');
  return;
}
```

### Token retrieval code

**File:** `lib/core/services/push_notification_service.dart` (lines 25–28)

```dart
final token = await _messaging.getToken();
if (token != null) {
  await _saveToken(memberId, token);
}
```

### Token refresh handling

**File:** `lib/core/services/push_notification_service.dart` (line 30)

```dart
_messaging.onTokenRefresh.listen((newToken) => _saveToken(memberId, newToken));
```

### Foreground notification handler

**File:** `lib/core/services/push_notification_service.dart` (lines 32–49)

```dart
FirebaseMessaging.onMessage.listen((message) {
  final notification = message.notification;
  if (notification != null) {
    _localNotifications.show(
      notification.hashCode,
      notification.title,
      notification.body,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'portscan_default',
          'PortScan',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
    );
  }
});
```

### Background notification handler

**Not implemented.** There is no `FirebaseMessaging.onBackgroundMessage()` handler registered anywhere in the codebase. Background push notifications will be handled by the OS default behavior (displaying the `notification` payload), but no custom Dart logic runs in the background.

### Terminated app handling

**Not implemented.** There is no `FirebaseMessaging.instance.getInitialMessage()` call to handle the case where a user taps a notification that launched the app from a terminated state. No `FirebaseMessaging.onMessageOpenedApp` listener is registered.

### Deep linking behavior

**Not implemented.** The `data` payloads include `click_action: FLUTTER_NOTIFICATION_CLICK` and type-specific fields like `vessel_id`, `channel_id`, `reserve_id`, `type`, but there is no handler that reads these data fields to navigate to a specific screen when the user taps a notification.

### Notification channels (Android)

One channel is defined programmatically in the foreground handler:

| Channel ID         | Channel Name | Importance | Priority |
|--------------------|-------------|------------|----------|
| `portscan_default` | `PortScan`  | High       | High     |

This channel is **not** declared in `AndroidManifest.xml`. It is created at runtime by `flutter_local_notifications.show()`.

### Categories (iOS)

**Not implemented.** No iOS notification categories or actions are defined.

### iOS-specific initialization

The `flutter_local_notifications` `InitializationSettings` only configures Android:

```dart
const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
await _localNotifications.initialize(
  const InitializationSettings(android: androidInit),
);
```

> **⚠️ ISSUE:** No `DarwinInitializationSettings` (iOS) is provided to `InitializationSettings`. This means `flutter_local_notifications` will not work on iOS.

### Relevant source file paths

| File | Purpose |
|------|---------|
| `lib/core/services/push_notification_service.dart` | FCM init, token, foreground handler |
| `lib/main.dart` | PushNotificationService initialization on session |
| `lib/data/repositories/notification_repository.dart` | In-app notification repo (Supabase Realtime) |
| `lib/firebase_options.dart` | Firebase config (Android only) |

---

## 4. Platform Configuration

### Android

#### AndroidManifest.xml

**File:** `android/app/src/main/AndroidManifest.xml`

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>

    <application
        android:label="expertise_manager"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher"
        android:networkSecurityConfig="@xml/network_security_config">
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop"
            ...>
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
        <meta-data
            android:name="flutterEmbedding"
            android:value="2" />
    </application>
    ...
</manifest>
```

**Observations:**
- ❌ **No `POST_NOTIFICATIONS` permission** declared. On Android 13+ (API 33+), this permission is required to show notifications. The manifest only declares `INTERNET` and `ACCESS_NETWORK_STATE`.
- ❌ **No Firebase Messaging service** declared. The `firebase_messaging` Flutter plugin auto-registers its service via manifest merging, but this should be verified.
- ❌ **No default notification channel metadata** declared (e.g., `com.google.firebase.messaging.default_notification_channel_id`).
- ❌ **No default notification icon metadata** declared (e.g., `com.google.firebase.messaging.default_notification_icon`).

#### google-services.json location

**File:** `android/app/google-services.json`

```json
{
  "project_info": {
    "project_number": "1070726068431",
    "project_id": "expertise-app1",
    "storage_bucket": "expertise-app1.firebasestorage.app"
  },
  "client": [
    {
      "client_info": {
        "mobilesdk_app_id": "1:1070726068431:android:6eef9eba36a18d87c15fba",
        "android_client_info": {
          "package_name": "com.example.expertise_manager"
        }
      },
      "oauth_client": [],
      "api_key": [
        {
          "current_key": "AIza****************************7IcA"
        }
      ],
      "services": {
        "appinvite_service": {
          "other_platform_oauth_client": []
        }
      }
    }
  ],
  "configuration_version": "1"
}
```

**Note:** `oauth_client` is empty. This is normal for FCM-only projects.

#### Gradle configuration

**File:** `android/build.gradle.kts` (root)

```kotlin
plugins {
    id("com.google.gms.google-services") version "4.4.2" apply false
}
```

**File:** `android/app/build.gradle.kts`

```kotlin
plugins {
    id("com.android.application")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

android {
    namespace = "com.example.expertise_manager"
    compileSdk = 36
    ...
    defaultConfig {
        applicationId = "com.example.expertise_manager"
        minSdk = flutter.minSdkVersion
        targetSdk = 36
        ...
    }
    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("debug")
            isMinifyEnabled = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }
}
```

**Observations:**
- ✅ `com.google.gms.google-services` plugin is applied.
- ⚠️ `isMinifyEnabled = true` in release builds — ProGuard/R8 may strip Firebase Messaging classes if rules are insufficient.
- The `proguard-rules.pro` only has rules for ML Kit, **not** for Firebase Messaging:

```pro
# Google ML Kit Text Recognition
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
-dontwarn com.google.mlkit.vision.text.internal.client.**
-dontwarn com.google.mlkit.vision.text.**
```

> **⚠️ ISSUE:** No ProGuard keep rules for Firebase Messaging. With `isMinifyEnabled = true`, R8 may strip or obfuscate Firebase Messaging classes, causing FCM to fail silently in release builds.

#### Firebase initialization

**⚠️ CRITICAL:** `Firebase.initializeApp()` is **never called** in `main.dart` or anywhere else. The `firebase_options.dart` file exists with Android options but is never imported or used in `main.dart`.

#### Notification permission

No `POST_NOTIFICATIONS` permission in AndroidManifest.xml. The `firebase_messaging` plugin calls `requestPermission()` in Dart, but on Android 13+ the permission must also be present in the manifest.

#### Services / Receivers

No custom FCM services or broadcast receivers are declared in `AndroidManifest.xml`. The Flutter `firebase_messaging` plugin auto-registers `FlutterFirebaseMessagingService` via manifest merging.

---

### iOS

#### GoogleService-Info.plist

**Not present.** No `GoogleService-Info.plist` file was found in the `ios/Runner/` directory or anywhere in the `ios/` directory.

> **⚠️ CRITICAL:** Firebase cannot initialize on iOS without this file. Push notifications on iOS will not work.

#### APNs configuration

**Unable to determine from the current codebase.** No APNs configuration was found. No `.entitlements` file with `aps-environment` key was located.

#### Push capability

**Not configured.** The `ios/Runner/Info.plist` does not contain `UIBackgroundModes` with `remote-notification`. No `Runner.entitlements` file was found with Push Notifications capability.

#### Background modes

**Not configured.** The `Info.plist` has no `UIBackgroundModes` key.

#### Bundle identifier

The `Info.plist` uses `$(PRODUCT_BUNDLE_IDENTIFIER)`, which is resolved from the Xcode project. **Unable to determine the exact value from the current codebase** without reading `Runner.xcodeproj/project.pbxproj`.

#### AppDelegate modifications

**File:** `ios/Runner/AppDelegate.swift`

```swift
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
  }
}
```

**Observations:**
- ❌ No `import Firebase` statement.
- ❌ No `FirebaseApp.configure()` call.
- ❌ No APNs delegate methods (`didRegisterForRemoteNotificationsWithDeviceToken`, `didReceiveRemoteNotification`).
- ❌ No `UNUserNotificationCenter.current().delegate = self` assignment.

#### Firebase initialization (iOS)

**Not implemented.** Firebase is not initialized on iOS.

#### Provisioning profile

**Unable to determine from the current codebase.**

#### APNs authentication key

**Unable to determine from the current codebase.** No `.p8` key file or reference to an APNs auth key was found in the project.

---

## 5. Backend Implementation

### Notification service

The backend push notification delivery is handled by two Supabase Edge Functions:

#### 1. Active Edge Function: `send-push`

**File:** `supabase/functions/send-push/index.ts` (137 lines)

This is the function actively called by the client. It:
- Accepts `member_id`, `title`, `body`, and `data` in the request body.
- Queries the `member_devices` table for all FCM tokens belonging to the target member.
- Generates an OAuth2 access token from a Firebase service account (stored in `FIREBASE_SERVICE_ACCOUNT_JSON` secret).
- Sends notifications via FCM HTTP v1 API to each device token.
- Returns `{ sent: N, failed: N }`.

#### 2. Legacy Edge Function: `send-push-notification`

**File:** `supabase/functions/send-push-notification/index.ts` (65 lines)

This appears to be an older version intended to be triggered by a database webhook. It:
- Expects `payload.record` (a notification row) in the request body.
- Queries `member_devices` using `token` column (not `fcm_token`).
- Uses `google-auth-library` JWT for OAuth2 (different from the `send-push` function which uses `djwt`).

> **⚠️ ISSUE:** This function queries `.select("token")` but the `member_devices` table has a column named `fcm_token`, not `token`. This function would fail silently.

> **⚠️ ISSUE:** This function uses `FIREBASE_SERVICE_ACCOUNT` as the secret name, while the active `send-push` uses `FIREBASE_SERVICE_ACCOUNT_JSON`. These may or may not be the same secret.

### Trigger points (where push notifications are sent from client code)

Push notifications are sent from **three** locations in the Dart client:

| # | File | Method | Trigger |
|---|------|--------|---------|
| 1 | `lib/features/import/notifiers/import_notifier.dart` | `importSelected()` | Reserve match found during vehicle import |
| 2 | `lib/data/repositories/chat_repository.dart` | `sendMessage()` | New chat message sent |
| 3 | `lib/core/services/push_notification_service.dart` | `checkAndNotifyVesselCompletion()` | Vessel completion check (all vehicles done) |

Additionally, `checkAndNotifyVesselCompletion` is called from:
- `lib/data/repositories/inspection_repository.dart` → `addInspection()` (after adding an old-type inspection)
- `lib/data/repositories/vehicle_repository.dart` → `updateVehicleStatus()` (when marking a vehicle as "done")

### Notification queue

**Not implemented.** Notifications are sent synchronously (one-by-one) inline with the user action. There is no queue, retry mechanism, or batch processing.

### Job scheduler / Background workers

**Not implemented** for push notifications. There is an `UploadQueueWorker` for image uploads but it is unrelated to notifications.

### Token storage

FCM tokens are stored in the `member_devices` table:

```sql
CREATE TABLE IF NOT EXISTS public.member_devices (
  id          UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  member_id   UUID        NOT NULL REFERENCES public.members(id) ON DELETE CASCADE,
  company_id  UUID        NOT NULL REFERENCES public.companies(id) ON DELETE CASCADE,
  fcm_token   TEXT        NOT NULL,
  platform    TEXT        NOT NULL,
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (member_id, fcm_token)
);
```

### Token update strategy

Tokens are upserted on conflict of `(member_id, fcm_token)`:

```dart
await Supabase.instance.client.from('member_devices').upsert({
  'member_id': memberId,
  'fcm_token': token,
  'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
  'updated_at': DateTime.now().toUtc().toIso8601String(),
}, onConflict: 'member_id,fcm_token');
```

> **⚠️ ISSUE:** The upsert does **not** include `company_id`, but `member_devices` has a `NOT NULL` constraint on `company_id`. This insert will fail with a NOT NULL violation on `company_id`. The `_saveToken` method in `PushNotificationService` does not have access to `companyId` even though the `initialize` static method receives it — it is never passed through.

### Token cleanup strategy

**Not implemented.** There is no mechanism to remove stale/invalid FCM tokens from the `member_devices` table. Failed push attempts in the Edge Function log the error but do not delete the invalid token.

### Retry mechanism

**Not implemented.** Failed push sends are logged and skipped. No retry logic exists.

### Error handling

Errors are caught and logged via `debugPrint` / `print` on both the client and Edge Function sides. Errors do not propagate to the user.

---

## 6. Firebase / Push Provider Configuration

| Item                          | Value                                                    |
|-------------------------------|----------------------------------------------------------|
| Firebase project ID           | `expertise-app1`                                         |
| Sender ID (project number)    | `1070726068431`                                          |
| Android App ID                | `1:1070726068431:android:6eef9eba36a18d87c15fba`         |
| iOS App ID                    | **Not configured**                                       |
| Web App ID                    | **Not configured**                                       |
| Environment                   | Single environment (no staging/production split)         |
| Authentication method         | Service account JSON (OAuth2 JWT → access token)         |
| API version                   | **FCM HTTP v1 API** (not Legacy)                         |
| Service account configuration | Stored as Supabase secret `FIREBASE_SERVICE_ACCOUNT_JSON`|
| APNs integration status       | **Unable to determine from the current codebase.** There is no APNs key or certificate referenced in any configuration file. |
| Storage bucket                | `expertise-app1.firebasestorage.app`                     |

> **Note:** The API key and App ID are visible in `google-services.json` and `firebase_options.dart`. These are client-side identifiers, not secrets. The actual secret (service account JSON) is stored server-side in Supabase secrets.

---

## 7. Token Lifecycle

### How token is generated

The FCM token is generated by calling `FirebaseMessaging.instance.getToken()` in `PushNotificationService.initialise()`. This call happens after permission is granted.

### Where it is stored

The token is intended to be stored in the `member_devices` table in Supabase PostgreSQL, with columns: `member_id`, `fcm_token`, `platform`, `company_id`, `updated_at`.

### How it is refreshed

A listener is attached to `FirebaseMessaging.instance.onTokenRefresh`:

```dart
_messaging.onTokenRefresh.listen((newToken) => _saveToken(memberId, newToken));
```

### How it is synchronized with backend

The token is upserted into `member_devices` via `SupabaseClient.from('member_devices').upsert(...)` on conflict of `(member_id, fcm_token)`.

> **⚠️ CRITICAL ISSUE:** The upsert will fail because `company_id` is `NOT NULL` in the table schema but is **not included** in the upsert payload. See section 5 for details.

### How invalid tokens are removed

**Not implemented.** When the Edge Function receives an FCM error response for a token, it logs the error but does not delete the token from `member_devices`. Over time, the table may accumulate invalid tokens, leading to repeated failed sends.

---

## 8. Notification Payloads

### Notification payload (foreground display)

The FCM v1 API request sent by the `send-push` Edge Function includes a `notification` object:

```json
{
  "message": {
    "token": "<FCM_DEVICE_TOKEN>",
    "notification": {
      "title": "Navire Complet ! 🎉",
      "body": "Le navire \"MSC Fantasia\" est au complet. Tous les contrôles sont terminés."
    },
    "data": {
      "click_action": "FLUTTER_NOTIFICATION_CLICK",
      "vessel_id": "<REDACTED_UUID>",
      "type": "vessel_completion"
    }
  }
}
```

### Data payload

The `data` field varies by trigger type:

**Vessel completion:**
```json
{
  "click_action": "FLUTTER_NOTIFICATION_CLICK",
  "vessel_id": "<UUID>",
  "type": "vessel_completion"
}
```

**Reserve match:**
```json
{
  "click_action": "FLUTTER_NOTIFICATION_CLICK",
  "reserve_id": "<UUID>",
  "type": "reserve_match"
}
```

**Chat message:**
```json
{
  "click_action": "FLUTTER_NOTIFICATION_CLICK",
  "channel_id": "<UUID>",
  "type": "chat"
}
```

### Combined payload

All payloads sent by the `send-push` Edge Function are combined payloads (both `notification` and `data` are present). This means:
- **Foreground:** The `onMessage` handler fires and `flutter_local_notifications` displays the notification.
- **Background/Terminated:** The OS displays the notification using the `notification` field. The `data` field is delivered when the user taps the notification (but is **never read** because no tap handler exists).

### Example server request

```
POST https://fcm.googleapis.com/v1/projects/expertise-app1/messages:send
Authorization: Bearer ya29.<REDACTED_ACCESS_TOKEN>
Content-Type: application/json

{
  "message": {
    "token": "fMr2Hv...<REDACTED>",
    "notification": {
      "title": "Réserve correspondante ! 🎯",
      "body": "Le véhicule Toyota (VIN: ...ABC123) mis en réserve a été associé au navire."
    },
    "data": {
      "click_action": "FLUTTER_NOTIFICATION_CLICK",
      "reserve_id": "<REDACTED_UUID>",
      "type": "reserve_match"
    }
  }
}
```

### Example server response (success)

```json
{
  "name": "projects/expertise-app1/messages/0:1721500000000000%abcdef123456"
}
```

### Example server response (failure — invalid token)

```json
{
  "error": {
    "code": 404,
    "message": "Requested entity was not found.",
    "status": "NOT_FOUND",
    "details": [
      {
        "@type": "type.googleapis.com/google.firebase.fcm.v1.FcmError",
        "errorCode": "UNREGISTERED"
      }
    ]
  }
}
```

---

## 9. Notification Triggers

### Push Notification Triggers (FCM via Edge Function)

| # | Source File | Method | Trigger Condition | Expected Recipient | Payload |
|---|------------|--------|-------------------|-------------------|---------|
| 1 | `lib/features/import/notifiers/import_notifier.dart` | `importSelected()` (line 740) | Reserve match found during vehicle import (`matched == true`) | The employee who originally captured the reserve (`member_id` from `reserve_inspections`) | `{ title: 'Réserve correspondante ! 🎯', body: 'Le véhicule $model (VIN: ...$shortVin)...', data: { type: 'reserve_match', reserve_id, click_action } }` |
| 2 | `lib/data/repositories/chat_repository.dart` | `sendMessage()` (line 420) | New chat message sent | All other channel members (group) or the other DM participant | `{ title: channel_name or sender_name, body: message_content, data: { type: 'chat', channel_id, click_action } }` |
| 3 | `lib/core/services/push_notification_service.dart` | `checkAndNotifyVesselCompletion()` (line 111) | All recent vehicles are done AND all old vehicles are found for a vessel | All active members in the company | `{ title: 'Navire Complet ! 🎉', body: 'Le navire "$vesselName" est au complet...', data: { type: 'vessel_completion', vessel_id, click_action } }` |

### In-App Notification Triggers (Database Triggers → `notifications` table)

| # | Trigger Name | Table | Event | Condition | Recipient |
|---|-------------|-------|-------|-----------|-----------|
| 1 | `trg_vehicles_insert_notification` | `vehicles` | `AFTER INSERT` | Always | Broadcast (all company members) |
| 2 | `trg_vehicles_update_urgent_notification` | `vehicles` | `AFTER UPDATE OF urgent` | `NEW.urgent = true AND (OLD.urgent IS NULL OR OLD.urgent = false)` | Broadcast |
| 3 | `trg_reserve_matched_notification` | `reserve_inspections` | `AFTER UPDATE OF state` | `NEW.state = 'matched' AND OLD.state = 'captured'` | Targeted to `NEW.member_id` |
| 4 | `trg_reserve_insert_notification` | `reserve_inspections` | `AFTER INSERT` | Always | Broadcast |
| 5 | `trg_vehicles_state_change_notification` | `vehicles` | `AFTER UPDATE OF state` | `NEW.state = 'found'` or `NEW.state = 'done'` | Broadcast |
| 6 | `trg_inspections_insert_notification` | `inspections` | `AFTER INSERT` | `NEW.type = 'ancienne'` | Broadcast |

---

## 10. Logging

### Client logs

All push notification logging uses `debugPrint` with the `[PUSH]` prefix:

```
[PUSH] Permission denied
[PUSH] Token saved successfully in Supabase.
[PUSH] Failed to save token: <error>
[PUSH] Static initialize error: <error>
[PUSH] Error sending vessel completion push: <error>
[PUSH] Vessel completion notifier error: <error>
[PUSH] Error sending matching reserve push: <error>
[PUSH] Error sending push: <error>
```

### Backend logs (Edge Function)

```
[send-push] Error querying devices: <error>
[send-push] FCM error for token fMr2Hv...: <error_text>
[send-push] Unexpected error: <error>
```

### Firebase responses

Not logged in detail. The Edge Function only logs FCM errors, not success responses.

### Errors / Warnings / Stack traces

**Unable to determine from the current codebase.** No runtime logs were captured during this analysis. The logging infrastructure exists but requires the app to be running to produce output.

### Key areas to monitor for errors

1. **Firebase initialization:** Look for `[core/no-app]` or `No Firebase App has been created` errors in `adb logcat` or Xcode console.
2. **Token save failures:** Look for `[PUSH] Failed to save token` — this indicates the `member_devices` upsert failed (likely due to missing `company_id`).
3. **Edge Function logs:** Check Supabase Dashboard → Edge Functions → `send-push` → Logs for FCM delivery errors.

---

## 11. Known Issues

### What works

- ✅ **In-app notifications** via Supabase Realtime (`notifications` table + database triggers) are fully implemented and should work.
- ✅ **Notification repository** (`SupabaseNotificationRepository`) watches notifications via Realtime streams and supports per-user read tracking.
- ✅ **Edge Function code** (`send-push/index.ts`) is architecturally correct for FCM HTTP v1 API delivery.
- ✅ **Database schema** for `notifications`, `notification_reads`, and `member_devices` is complete with RLS, indexes, and Realtime publication.

### What does not work

1. **❌ Firebase is never initialized.** `Firebase.initializeApp()` is not called anywhere. `firebase_options.dart` is never imported in `main.dart`. This means `FirebaseMessaging.instance` will throw immediately, preventing all push functionality.

2. **❌ Token save will fail.** The `_saveToken` method upserts to `member_devices` without specifying `company_id`, which is a `NOT NULL` column. Every token save attempt will fail with a PostgreSQL NOT NULL violation.

3. **❌ No iOS Firebase configuration.** No `GoogleService-Info.plist` exists. No `FirebaseApp.configure()` call in `AppDelegate.swift`. No push notifications entitlement. No background modes.

4. **❌ No `POST_NOTIFICATIONS` permission on Android 13+.** The manifest does not declare this permission, so notification display may be blocked on newer Android versions.

5. **❌ No background/terminated message handlers.** No `onBackgroundMessage` handler. No `getInitialMessage()` or `onMessageOpenedApp` listeners. Tapping a notification does nothing beyond opening the app to its last state.

6. **❌ No iOS initialization for `flutter_local_notifications`.** Only `AndroidInitializationSettings` is provided. iOS foreground notifications will not display.

7. **❌ Legacy Edge Function has wrong column name.** `send-push-notification/index.ts` queries `token` column but the table has `fcm_token`.

8. **⚠️ No ProGuard rules for Firebase.** Release builds with `isMinifyEnabled = true` may strip Firebase classes.

9. **⚠️ No invalid token cleanup.** Failed FCM sends don't remove stale tokens from `member_devices`.

### Devices tested

**Unable to determine from the current codebase.**

### Platforms tested

**Unable to determine from the current codebase.** Based on the conversation history, the app has been run on Flutter Web (Chrome) and Android.

### Reproduction steps

1. Build and run the app on an Android device (release or debug).
2. Log in with a valid session (company + member).
3. Observe console logs for `[PUSH]` messages.
4. Expected: Token is generated and saved; notifications are received.
5. Actual: `Firebase.initializeApp()` was never called, so `FirebaseMessaging.instance` throws a `FirebaseException`, and the `catch` in `PushNotificationService.initialize()` silently swallows the error with just a `debugPrint`.

### Expected behavior

- FCM token should be generated on app launch.
- Token should be stored in `member_devices`.
- When a push event occurs (chat message, vehicle import match, vessel completion), the recipient should receive a system notification.
- Tapping the notification should navigate to the relevant screen.

### Actual behavior

- Firebase is never initialized, so FCM token is never obtained.
- Even if Firebase were initialized, `_saveToken` would fail due to missing `company_id`.
- No push notifications are sent or received.
- In-app notifications (PATH A) likely work independently via Supabase Realtime.

---

## 12. Environment

### Development

| Item | Value |
|------|-------|
| Supabase URL | `https://vpkemfplnwbnhdpsfqbp.supabase.co` |
| Supabase Anon Key | Present in `.env.local` |
| Firebase Project | `expertise-app1` |
| Edge Functions | Deployed to Supabase Cloud |
| Flutter run mode | `flutter run` (debug) or `flutter run --release` |

### Testing

**No separate testing environment exists.** Development and testing use the same Supabase project and Firebase project.

### Production

**No separate production environment exists.** The same environment is used across all stages.

### Differences between environments

There is only a single environment. The `.env.local` file is bundled as a Flutter asset and loaded at runtime via `flutter_dotenv`. There is no environment-specific configuration switching.

---

## 13. Dependency List

### Notification-related packages (from `pubspec.yaml` and `pubspec.lock`)

| Package | Version | Purpose |
|---------|---------|---------|
| `firebase_core` | `^4.11.0` | Firebase SDK initialization |
| `firebase_messaging` | `^16.4.1` | FCM token management, message listeners |
| `flutter_local_notifications` | `^18.0.1` | Display system notifications from foreground |
| `supabase_flutter` | `2.14.1` | Supabase client (Edge Function invocation, Realtime) |

### Edge Function dependencies

**`send-push/index.ts`:**
| Import | Source | Purpose |
|--------|--------|---------|
| `serve` | `https://deno.land/std@0.190.0/http/server.ts` | HTTP server |
| `createClient` | `https://esm.sh/@supabase/supabase-js@2` | Supabase client |
| `create`, `getNumericDate` | `https://deno.land/x/djwt@v3.0.2/mod.ts` | JWT creation for OAuth2 |

**`send-push-notification/index.ts` (legacy):**
| Import | Source | Purpose |
|--------|--------|---------|
| `serve` | `https://deno.land/std@0.168.0/http/server.ts` | HTTP server |
| `createClient` | `https://esm.sh/@supabase/supabase-js@2` | Supabase client |
| `JWT` | `https://esm.sh/google-auth-library@9` | Google OAuth2 |

---

## 14. Relevant Source Files

```
lib/
├── main.dart                                          # App entry, PushNotificationService init
├── firebase_options.dart                              # Firebase config (Android only, never imported)
├── core/
│   └── services/
│       ├── push_notification_service.dart              # FCM init, token, foreground handler, vessel completion
│       └── session_service.dart                        # Session management (provides memberId/companyId)
├── data/
│   └── repositories/
│       ├── notification_repository.dart                # In-app notification repo (Supabase Realtime)
│       ├── chat_repository.dart                        # Chat send → push trigger
│       ├── inspection_repository.dart                  # Inspection add → vessel completion check
│       └── vehicle_repository.dart                     # Vehicle status update → vessel completion check
└── features/
    └── import/
        └── notifiers/
            └── import_notifier.dart                    # Vehicle import → reserve match push trigger

supabase/
└── functions/
    ├── send-push/
    │   └── index.ts                                    # ACTIVE Edge Function (FCM HTTP v1)
    └── send-push-notification/
        └── index.ts                                    # LEGACY Edge Function (wrong column name)

android/
├── app/
│   ├── src/main/AndroidManifest.xml                    # Android manifest (missing POST_NOTIFICATIONS)
│   ├── build.gradle.kts                                # App-level Gradle (google-services plugin)
│   ├── google-services.json                            # Firebase config for Android
│   └── proguard-rules.pro                              # ProGuard rules (missing Firebase rules)
└── build.gradle.kts                                    # Root Gradle (google-services plugin declaration)

ios/
└── Runner/
    ├── AppDelegate.swift                               # App delegate (no Firebase init)
    └── Info.plist                                       # iOS config (no background modes)

db_migration_notifications.sql                          # Full migration: notifications, member_devices, triggers
db_notification_triggers_only.sql                       # Standalone trigger definitions
```

---

## 15. Configuration Files

### AndroidManifest.xml

**Path:** `android/app/src/main/AndroidManifest.xml`

- Declares `INTERNET` and `ACCESS_NETWORK_STATE` permissions only.
- No `POST_NOTIFICATIONS` permission.
- No Firebase-specific metadata (default channel, default icon).
- Standard Flutter activity configuration.

### build.gradle.kts (app)

**Path:** `android/app/build.gradle.kts`

- `com.google.gms.google-services` plugin applied.
- `compileSdk = 36`, `targetSdk = 36`.
- `isMinifyEnabled = true` for release builds.
- Core library desugaring enabled.

### build.gradle.kts (root)

**Path:** `android/build.gradle.kts`

- `com.google.gms.google-services` version `4.4.2` declared.
- Forces `compileSdkVersion(36)` on all subprojects.

### google-services.json

**Path:** `android/app/google-services.json`

- Project: `expertise-app1`
- Package: `com.example.expertise_manager`
- Project number: `1070726068431`

### GoogleService-Info.plist

**Not present in the codebase.**

### Firebase configuration (Dart)

**Path:** `lib/firebase_options.dart`

- Only Android options defined.
- iOS: throws `UnsupportedError`.
- Web: throws `UnsupportedError`.
- **This file is never imported or used.**

### Environment variables

**Path:** `.env.local`

| Variable | Value | Masked |
|----------|-------|--------|
| `SUPABASE_URL` | `https://vpkemfplnwbnhdpsfqbp.supabase.co` | No (not a secret) |
| `SUPABASE_ANON_KEY` | `eyJhbGc...` | Yes (JWT, not highly sensitive) |
| `GEMINI_API_KEY` | `AQ.Ab8R...` | Yes |

**Supabase Edge Function secrets (server-side, not in codebase):**

| Secret | Expected Content |
|--------|-----------------|
| `FIREBASE_SERVICE_ACCOUNT_JSON` | Full Firebase service account JSON (used by `send-push`) |
| `FIREBASE_SERVICE_ACCOUNT` | Full Firebase service account JSON (used by legacy `send-push-notification`) |
| `SUPABASE_URL` | Auto-provided by Supabase |
| `SUPABASE_SERVICE_ROLE_KEY` | Auto-provided by Supabase |

---

## 16. Network Requests

### Push notification-related API calls

#### 1. Token save (Client → Supabase)

| Item | Value |
|------|-------|
| **Endpoint** | `POST https://vpkemfplnwbnhdpsfqbp.supabase.co/rest/v1/member_devices` |
| **Method** | UPSERT (via PostgREST `Prefer: resolution=merge-duplicates`) |
| **Authentication** | Supabase anon key + anonymous session JWT |
| **Request body** | `{ member_id, fcm_token, platform, updated_at }` |
| **Expected response** | `201 Created` or `200 OK` (on upsert) |
| **Known error** | `400 Bad Request` — `company_id` is NOT NULL but not provided |

#### 2. Edge Function invocation (Client → Supabase → Edge Function)

| Item | Value |
|------|-------|
| **Endpoint** | `POST https://vpkemfplnwbnhdpsfqbp.supabase.co/functions/v1/send-push` |
| **Authentication** | Supabase anon key + session JWT (passed by `supabase.functions.invoke`) |
| **Request body** | `{ member_id: string, title: string, body: string, data: object }` |
| **Expected response** | `200 OK` with `{ sent: N, failed: N }` |
| **Error codes** | `400` (missing params), `500` (internal error) |

#### 3. FCM HTTP v1 API (Edge Function → Google)

| Item | Value |
|------|-------|
| **Endpoint** | `POST https://fcm.googleapis.com/v1/projects/expertise-app1/messages:send` |
| **Authentication** | `Bearer <OAuth2_access_token>` |
| **Request body** | `{ message: { token, notification: { title, body }, data } }` |
| **Expected response** | `200 OK` with `{ name: "projects/expertise-app1/messages/..." }` |
| **Error codes** | `400` (invalid payload), `401` (auth failure), `404` (token not found / UNREGISTERED), `429` (quota exceeded), `500` (FCM internal) |

#### 4. OAuth2 token exchange (Edge Function → Google)

| Item | Value |
|------|-------|
| **Endpoint** | `POST https://oauth2.googleapis.com/token` |
| **Authentication** | Self-signed JWT assertion (RS256 with service account private key) |
| **Request body** | `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=<JWT>` |
| **Expected response** | `200 OK` with `{ access_token, token_type, expires_in }` |
| **Error codes** | `400` (invalid assertion / expired key / wrong scopes) |

#### 5. Device token query (Edge Function → Supabase)

| Item | Value |
|------|-------|
| **Endpoint** | `POST https://vpkemfplnwbnhdpsfqbp.supabase.co/rest/v1/member_devices?select=fcm_token&member_id=eq.<UUID>` |
| **Authentication** | Supabase Service Role Key |
| **Expected response** | `200 OK` with array of `{ fcm_token: string }` |

---

## 17. Troubleshooting Already Attempted

Based on the conversation history, the following troubleshooting has been performed:

### Attempt 1: Initial FCM integration

- **What was changed:** Added `firebase_core`, `firebase_messaging`, and `flutter_local_notifications` packages. Created `PushNotificationService` class. Created `firebase_options.dart`.
- **Why:** To enable push notifications for vehicle state changes and chat messages.
- **Result:** Packages were added and code was written, but `Firebase.initializeApp()` was never added to `main.dart`.

### Attempt 2: Database schema for device tokens

- **What was changed:** Created `member_devices` table with `db_migration_notifications.sql`.
- **Why:** To store FCM device tokens per member.
- **Result:** Schema was applied successfully. However, the client-side `_saveToken` method does not populate the `company_id` column.

### Attempt 3: Edge Function for push delivery

- **What was changed:** Created `send-push/index.ts` Supabase Edge Function. Created (and presumably abandoned) `send-push-notification/index.ts`.
- **Why:** To send FCM notifications from the server side using a service account.
- **Result:** The `send-push` function is architecturally correct but has never been verified to work end-to-end because tokens are never registered (due to issues #1 and #2 above).

### Attempt 4: Android build configuration

- **What was changed:** Added `com.google.gms.google-services` plugin, created `google-services.json`.
- **Why:** Required for Firebase SDK on Android.
- **Result:** Gradle configuration is correct. Build succeeds.

### Attempt 5: ProGuard configuration

- **What was changed:** Added `proguard-rules.pro` for ML Kit.
- **Why:** To prevent R8 from stripping ML Kit classes.
- **Result:** ML Kit rules were added, but no Firebase-specific rules were added.

---

## 18. Final Checklist

| # | Item | Status | Notes |
|---|------|--------|-------|
| 1 | Notification permission (runtime) | ⚠️ Partially | `requestPermission()` is called in Dart, but `POST_NOTIFICATIONS` not in AndroidManifest for API 33+ |
| 2 | Firebase initialized | ❌ **NO** | `Firebase.initializeApp()` is never called. `firebase_options.dart` is never imported. |
| 3 | APNs configured (iOS) | ❌ **NO** | No `GoogleService-Info.plist`, no entitlements, no background modes, no `FirebaseApp.configure()` |
| 4 | Token generated | ❌ **NO** | Cannot generate because Firebase is not initialized |
| 5 | Token stored | ❌ **NO** | `_saveToken` omits `company_id` (NOT NULL violation); also blocked by #4 |
| 6 | Token refreshed | ⚠️ Code exists | `onTokenRefresh` listener is set up, but blocked by #4 and #5 |
| 7 | Backend receives token | ❌ **NO** | Blocked by #4 and #5 |
| 8 | Backend sends notification | ⚠️ Code exists | Edge Function `send-push` is implemented but untestable without tokens |
| 9 | FCM accepts notification | **Unable to determine** | No tokens → no requests → no responses |
| 10 | Device receives notification | ❌ **NO** | Blocked by all above |
| 11 | Notification displayed | ⚠️ Code exists | `flutter_local_notifications.show()` is implemented for Android foreground only |
| 12 | Foreground handling | ⚠️ Code exists | `onMessage` listener exists but blocked by Firebase init failure |
| 13 | Background handling | ❌ **NOT IMPLEMENTED** | No `onBackgroundMessage` handler |
| 14 | Terminated handling | ❌ **NOT IMPLEMENTED** | No `getInitialMessage()` or `onMessageOpenedApp` |
| 15 | Notification tap → navigation | ❌ **NOT IMPLEMENTED** | Data payloads include routing info but no handler reads them |
| 16 | iOS local notification init | ❌ **NOT IMPLEMENTED** | No `DarwinInitializationSettings` provided |
| 17 | Invalid token cleanup | ❌ **NOT IMPLEMENTED** | Failed sends don't remove stale tokens |
| 18 | ProGuard rules for Firebase | ❌ **MISSING** | Release builds may strip Firebase classes |

---

## Summary of Root Causes

The push notification system is **non-functional** due to a cascade of issues, the most critical being:

1. **`Firebase.initializeApp()` is never called.** This is the single most important blocker. Without this call, the entire Firebase SDK (including Messaging) cannot operate.

2. **Token save is broken.** Even if Firebase were initialized, the `_saveToken` method would fail because it does not provide the required `company_id` field.

3. **iOS is completely unconfigured.** No `GoogleService-Info.plist`, no entitlements, no APNs setup, no `FirebaseApp.configure()`, and no iOS initialization for `flutter_local_notifications`.

These three issues must be resolved in order before any push notification testing can begin.
