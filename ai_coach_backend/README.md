# AI Coach Backend

A tiny local server that powers the "AI Coach" feature in the East Star G1
app. It answers student questions about Ontario's rules of the road, in
whatever language the student asks in, using a RAG (Retrieval-Augmented
Generation) pipeline over `data/handbook.txt` — so answers stay grounded in
it instead of the model guessing. That file is East Star's own study guide,
written from the Highway Traffic Act and its regulations. It isn't the MTO
handbook.

This is a **separate Dart project** (not part of the Flutter app) so the
Flutter app never has to bundle an API key. It talks to Google's Gemini API
directly over HTTPS using the `http` package — no SDK required.

## One-time setup

1. Get a free Gemini API key from [Google AI Studio](https://aistudio.google.com/apikey).
2. Install dependencies:
   ```
   cd ai_coach_backend
   dart pub get
   ```
3. Build the handbook search index (embeds every chunk of the handbook —
   only needs to be done once, or again if you edit `data/handbook.txt`):
   ```
   GEMINI_API_KEY=your_key_here dart run bin/build_index.dart
   ```
   This creates `data/handbook_index.json` (not committed to git). Progress
   is saved along the way, so if it hits a rate limit or you stop it, run it
   again to continue.

## Running the server

```
GEMINI_API_KEY=your_key_here dart run bin/server.dart
```

By default it listens on `http://localhost:8080`, and only this computer can
connect. Check it's up with:
```
curl http://localhost:8080/health
```

Optional environment variables:

| Variable | Default | Purpose |
|---|---|---|
| `PORT` | `8080` | Port to listen on |
| `HOST` | `127.0.0.1` | Set to `0.0.0.0` to let other devices on your network connect |
| `DAILY_LIMIT_PER_STUDENT` | `15` | Questions each student can ask a day |
| `DAILY_LIMIT_PER_NETWORK` | `150` | Questions a day from one network address, such as a school's Wi-Fi |
| `DAILY_LIMIT_TOTAL` | `500` | Questions a day from everyone together |
| `TRUST_PROXY` | off | Set to `1` only if your host puts a proxy in front of the server and adds the visitor's address to the end of `X-Forwarded-For`. Without it, everyone behind that proxy counts as one network |
| `GEMINI_CHAT_MODEL` | `gemini-3.5-flash-lite` | Gemini model that writes the answers |

## Daily limits

Counts reset at midnight Ontario time, by the server's clock. Only answered
questions count towards a student's limit. Today's counts are kept in
`data/usage.json` so a restart doesn't clear them, which means the server needs
storage that survives restarts and only one copy of it can run. Network counts
are kept in memory only.

A student is a random ID made by the app, so reinstalling the app gives a new
one. The network and total limits still apply.

Run the tests with `dart test`. They don't need an API key.

## API

Every request except `/health` needs an `X-Student-Id` header of 16 to 64
letters, digits, `-` or `_`.

`POST /ask`
```json
{
  "message": "What does a yield sign mean?",
  "history": [
    { "role": "user", "text": "..." },
    { "role": "model", "text": "..." }
  ]
}
```
Response:
```json
{
  "answer": "...",
  "usage": {
    "limit": 15,
    "remaining": 12,
    "day": "2026-12-25",
    "opensInSeconds": 12000,
    "closedBy": null
  }
}
```
`closedBy` is `student`, `network` or `everyone` once that limit is reached.
`GET /usage` returns the same `usage` without asking anything.

Errors return `{ "error": "..." }` with status 400 (bad or too-long message),
413 (request too large), 429 (daily limit reached, with `usage`), 503 (busy), 504 (too slow) or 500. The details are printed in the server's
terminal only.

## Connecting the Flutter app

- **Chrome/desktop:** the app's default `http://localhost:8080` works as-is.
- **Android emulator:** use `http://10.0.2.2:8080` (the emulator's alias for
  your computer's localhost). See `lib/services/ai_coach_service.dart` in
  the Flutter app.
- **Physical phone:** put both on the same Wi-Fi, start the server with
  `HOST=0.0.0.0`, and run the app with your computer's LAN IP:
  `flutter run --dart-define=AI_COACH_URL=http://192.168.1.23:8080`.
  Anyone on that network can then use the server, so only do this on one you
  trust.

This server is meant for local development/testing. To make the AI Coach
work without your computer running, you'd deploy this server somewhere
reachable and point the app at that URL. Add access control
first: the daily limits cap the cost, but anyone who can reach the server can
use up the day's questions.
