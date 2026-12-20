# eaststarg1_frontend

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## AI Coach

The "AI Coach" button in the app's home screen opens a chat where students
can ask questions about the handbook, in any language, and get quizzed. It
talks to a small local backend (not bundled in the app) that keeps the AI
provider's API key safe and does the retrieval-augmented lookup. See
[`../ai_coach_backend/README.md`](../ai_coach_backend/README.md) for setup
and run instructions — the backend must be running for the AI Coach screen
to work.

To use a backend somewhere other than this computer, pass its address:

```
flutter run --dart-define=AI_COACH_URL=http://192.168.1.23:8080
```

## Quiz content

Questions live in `lib/assets/data.json`, with sign pictures in
`lib/assets/images/signs/`. Questions, explanations and pictures come from
the MTO Driver's Handbook. Confirm Ontario's reuse terms before publishing.
Each question needs a unique `id`; progress is saved against it, so don't
reuse an old one for a different question.
