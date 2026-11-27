# graduation_project

A new Flutter project.

## Voice transcription

Voice entry has two modes:

- **Online · OpenAI** records a WAV note and sends it to the app backend, which
  forwards it to OpenAI's transcription API. Configure `OPENAI_API_KEY` in the
  backend environment; never put this key in the Flutter app. Build the app with
  `--dart-define=SMS_API_BASE_URL=https://your-backend.example.com` so it can
  reach the backend.
- **Offline · on device** uses the downloaded Whisper base model and does not
  upload the recording.

Online transcription requires backend internet access and an OpenAI API key.
Create `backend/.env` from `backend/.env.example` and set the key there. This
file is ignored by Git. Start the backend from the `backend` directory with:

```sh
python -m uvicorn app.main:app --host 0.0.0.0 --port 8000
```

The Android emulator uses `http://10.0.2.2:8000` automatically in debug mode.
For a physical phone, build with a backend address reachable from that phone,
for example `--dart-define=SMS_API_BASE_URL=http://192.168.1.20:8000` using the
computer's LAN address.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
