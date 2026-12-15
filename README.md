# AccessVision AI

A voice-first Android assistant for visually impaired users. It uses the phone camera and an on-device YOLO model to tell the user what is around them out loud, warns about hazards, and reads printed text aloud.

Built with **Flutter**, **TensorFlow Lite (YOLOv10n)**,  and **Firebase**.

> Developed as a lab project for Android App Development at the Institute of Space Technology (KICSIT, Kahuta Campus).

---

## Features

- **Object detection**: detects common objects in the live camera view and speaks them with a direction (left, ahead, right) and a rough closeness estimate.
- **Hazard warnings**: cars, buses, bicycles and similar objects are announced first with "Warning", a vibration, and they interrupt other speech.
- **Continuous scene description**: describes the whole scene by voice until the user says stop.
- **Read text aloud**: capture or pick a photo and the app reads the text block by block (Google ML Kit OCR).
- **Voice control from any screen**: a microphone button, always at the top right, drives the whole app.
- **History**: scenes, texts and alerts are saved per user and synced to Firebase.
- **Accounts**: email/password and Google sign-in.
- **Accessible UI**: high contrast, large touch targets (48 to 64 dp), TalkBack labels and spoken feedback for every action.

Camera frames are processed on the phone and never uploaded. Only history text goes to the cloud.

---

## Tech stack

| Part | Technology |
|---|---|
| Framework | Flutter 3.50, Dart 3.14 |
| Camera | `camera` 0.12.2 with `camera_android_camerax` 0.7.6 (kept inside the project) |
| Object detection | `tflite_flutter` 0.12.1 + `yolov10n.tflite` |
| Text reading | `google_mlkit_text_recognition` 0.15.1 |
| Speech output | `flutter_tts` 4.2.5 |
| Speech input | `speech_to_text` 7.5.0 |
| Accounts | `firebase_auth` 7.1.0, `google_sign_in` 7.2.0 |
| Cloud storage | `cloud_firestore` 7.2.0, `firebase_core` 5.2.0 |
| Local settings | `shared_preferences` 2.5.6 |
| Gallery | `image_picker` 1.2.4 |
| Android build | AGP 9.1.1, Gradle 9.5.0, Kotlin 2.4.20, min SDK 24 |

**Requires Android 7.0 (API 24) or newer.**

---

## Project structure

```
lib/
  main.dart
  firebase_options.dart
  core/
    models/detection.dart
    services/
      detector_service.dart
      announcement_engine.dart
      tts_service.dart
      voice_command_service.dart
      command_bus.dart
      settings_service.dart
      history_service.dart
      cloud_service.dart
    theme/app_theme.dart
    widgets/            (eye_logo, round_action, feature_tile, info_banner)
  features/
    splash/ auth/ shell/ detect/ ocr/ history/ settings/ profile/
assets/models/          (yolov10n.tflite, labels.txt)
```

Screens never talk to the camera, model, speech engine or database directly. They call a service, so the model, speech or storage can be swapped without rewriting the UI.

---

## How it works

### Detection pipeline

1. The camera delivers a frame about every 250 ms (frames that arrive while one is processing are dropped).
2. The YUV frame is converted to RGB, rotated upright if needed, and resized to 640x640.
3. The model runs through the TFLite interpreter using reusable raw byte buffers.
4. For each of the 8400 candidates, the best class score is taken and low-confidence boxes are dropped.
5. Non-maximum suppression (IoU 0.45, max 30 boxes) removes duplicates.
6. The announcement engine filters and prioritises, and the speech service speaks.

**Model facts:** input `(1, 3, 640, 640)` channels-first, values 0 to 1; output `(1, 84, 8400)` (4 box values + 80 COCO class scores). The detector reads the real input shape at startup instead of assuming it.

### Announcement rules

| Rule | Value |
|---|---|
| Confidence | Set in Settings (40 to 50% recommended); hazards use 10 points less |
| Stability | Object must appear in 3 frames |
| Cooldown | 4 s for hazards, 10 s for others |
| Direction | Centre left of 35% width = left, right of 65% = right, else ahead |
| Closeness | Box height > 60% of frame = very close, > 30% = close |
| Priority | Hazards first, then largest box; max 2 objects per message |

Hazard classes: car, bus, truck, motorcycle, bicycle, train, fire hydrant (plus stairs, pole and vehicle if a custom model provides them).

---

## Voice commands

| Say | Action |
|---|---|
| detect, scan, camera, look, identify | Open Detect tab |
| describe, around me, surroundings, scene, what do you see | Open Detect and start continuous description |
| read, text, sign, label, document | Open Read tab |
| capture, take a picture, photo, snap | Open Read and take the photo |
| history, past, previous | Open History tab |
| settings, options | Open Settings tab |
| profile, account | Open Profile tab |
| pause, stop, quiet, silence | Stop describing / pause detection or reading |
| resume, continue, start | Resume |
| repeat, again | Repeat the last message |

The parser matches keywords inside a sentence, so "please read the text" works too.

---

## Setup and run

1. Install **Flutter 3.50** and **Android Studio**, and connect an Android phone with USB debugging on (an emulator has no useful camera).
2. Open the project folder. Make sure `assets/models/` contains `yolov10n.tflite` and `labels.txt`, and that `pubspec.yaml` lists both under `assets`.
3. In the **Firebase console**:
   - Enable **Email/Password** and **Google** sign-in.
   - Add the **SHA-1** and **SHA-256** fingerprints (run `gradlew signingReport` in the `android` folder).
   - Download `google-services.json` into `android/app`.
   - Create the Firestore database with the rules below.
4. Paste the **Web client ID** (the client of type 3 in `google-services.json`) into `AuthService`.
5. Run:
   ```bash
   flutter clean
   flutter pub get
   flutter run
   ```
6. On the phone, allow camera and microphone access. Install **Speech Services by Google** if voice commands report a problem.

The console prints a line starting with `MODEL loaded` showing the model shapes and label count when everything is working.

### Firestore security rules

```
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /users/{uid}/{document=**} {
      allow read, write: if request.auth != null && request.auth.uid == uid;
    }
  }
}
```

### Data layout

| Path | Fields |
|---|---|
| `users/{uid}` | name, email, lastLogin |
| `users/{uid}/history/{id}` | type (scene / ocr / alert), text, time |

---

## Default settings

| Setting | Default |
|---|---|
| Speech speed | 0.5 |
| Volume | 1.0 |
| Confidence threshold | 50% |
| Vibration | On |
| Voice commands | On |
| Frame interval | 250 ms |
| NMS overlap limit | 0.45 |
| Describe repeat | 12 s if the scene is unchanged |

---

## Testing

Detection logic was verified against the real model on sample photos, and the app was run on a real Android phone. There are **no automated unit tests yet**.

Tips for manual testing: use good light, put a person or chair about 1 to 3 metres away, and set confidence near 40 to 50%.

---

## Limitations

- The model knows only the 80 COCO classes. It cannot recognise doors, stairs, poles, kerbs or walls.
- Distance is estimated from box height, not measured.
- Detection needs good light and a steady phone.
- Voice commands depend on the phone's speech recogniser (may need Google Speech Services, an English pack, or internet).
- Android only; English speech and Latin-script text only.
- **This app is not a replacement for a cane, a guide dog or a person.**

## Future work

1. Fine-tune a model on doors, stairs, poles and kerbs.
2. Estimate real distance using a depth sensor or reference object.
3. Add Urdu speech output and commands.
4. Add an offline speech recogniser.
5. Add an emergency button that sends location to a saved contact.
6. Add unit tests and automated device tests.
7. Move detection to a background isolate for smoother performance on slower phones.

---

## Author

**Pakeeza Bibi**
Department of Computer Science, KICSIT, Kahuta
Submitted to: Sir Uzair Hassan
