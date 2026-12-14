# Bee — LifeMate Companion

Bee is a Flutter personal assistant app with a voice-enabled AI chat, reminders,
and Android notification intelligence.

## Features

- Chat with Bee using typed or spoken commands, with speech-to-text and
  text-to-speech.
- Create and manage reminders with local notifications.
- On Android, monitor selected app notifications, classify them with Claude AI,
  and start a voice conversation about a notification.
- Prepare reply and calendar-event drafts with user confirmation. Sending
  messages and syncing calendar events are not currently connected.
- Review Python study flashcards and track progress.
- Store app preferences and content locally on the device.

## Run locally

Install Flutter, then run:

```sh
flutter pub get
flutter run
```

Claude-powered features require a Claude API key. Add it in the app's Settings;
the key is saved on the device and is not included in this repository. Android
notification monitoring requires enabling Bee's notification access in Android
system settings.
