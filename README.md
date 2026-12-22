<p align="center">
  <img src="docs/logo.png" alt="East Star Driving School" width="280">
</p>

# East Star G1 Practice

A practice app for Ontario's G1 knowledge test, made for students of East Star
Driving School. Students can drill road signs and rules of the road, take a
mock test, and ask an AI coach questions about the driver's handbook.

It's built with Flutter and is mainly developed and tested in the browser.
Android, iOS, Windows, macOS and Linux projects are included but haven't been
tested on real devices yet.

<p align="center">
  <img src="docs/screenshots/home.png" alt="Home screen with the mock test on a green highway sign" width="250">
  <img src="docs/screenshots/practice.png" alt="Practice question showing a wrong answer, the right one and why" width="250">
  <img src="docs/screenshots/mock-result.png" alt="Mock test result with a score for each section" width="250">
</p>

## What it does

- **Mock G1 test.** 20 road sign questions and 20 rules questions, picked at
  random. Students need 16 right in each part to pass, and see their results at
  the end.
- **Topic practice.** 70 questions in three topics, with feedback and an
  explanation after every answer. Questions and options are shuffled each time.
- **Real Ontario signs.** Every road sign question shows the sign.
- **Weak questions.** Missed questions are collected into their own quiz until
  the student gets them right.
- **Saved progress.** Best scores, mock test results and missed questions are
  kept on the device. There are no accounts.
- **AI Coach.** A chat that answers from the MTO Driver's Handbook, replies in
  the language the student writes in, and can quiz them.

The layout adapts to phones and computers. On a computer, students can press
1 to 4 to choose an answer and Enter to continue.

![Home screen in two columns on a computer](docs/screenshots/desktop.png)

## How it fits together

| Folder | What it is |
|---|---|
| [`eaststarg1_frontend/`](eaststarg1_frontend/) | The Flutter app. Everything except the AI Coach works without a server. |
| [`ai_coach_backend/`](ai_coach_backend/) | A small Dart server for the AI Coach. It keeps the Gemini API key out of the app. |
| `docs/mto-drivers-handbook.pdf` | The handbook that the questions, sign images and AI Coach are based on. |

When a student asks the coach something:

1. The app sends the question and recent messages to the server.
2. The server finds the handbook passages closest in meaning to the question.
3. It sends those passages and the question to Google's Gemini, which is told to
   answer only from them.
4. The answer goes back to the app.

## Run the app

You need [Flutter](https://docs.flutter.dev/get-started/install) (with Dart 3.6
or later) and a browser.

```
cd eaststarg1_frontend
flutter pub get
flutter run -d web-server --web-port 5000
```

Then open <http://localhost:5000>. Keep the port the same each time, because the
browser saves progress separately for each address.

## Run the AI Coach

You need a Gemini API key from
[Google AI Studio](https://aistudio.google.com/apikey). In a second terminal:

```
cd ai_coach_backend
dart pub get
read -rs GEMINI_API_KEY && export GEMINI_API_KEY
```

Paste the key and press Enter; nothing shows as you paste. Then build the
handbook index, which is only needed once, and start the server:

```
dart run bin/build_index.dart
dart run bin/server.dart
```

If building the index stops at a usage limit, run it again and it carries on
from where it stopped. Never commit the key.

See the [backend README](ai_coach_backend/README.md) for settings, testing on a
phone and the API.

## Run the tests

```
cd eaststarg1_frontend && flutter test
```

```
cd ai_coach_backend && dart test
```

Neither needs an API key.

## Change the questions

Questions are in
[`eaststarg1_frontend/lib/assets/data.json`](eaststarg1_frontend/lib/assets/data.json):

```json
{
  "id": 60,
  "question": "You must not park within what distance of a fire hydrant?",
  "image": null,
  "options": ["One metre", "Three metres", "Six metres", "Nine metres"],
  "correct_option": 1,
  "explanation": "Do not park within three metres of a fire hydrant."
}
```

- `correct_option` counts from 0, so `1` is the second option.
- Give each question four options and a new `id`. Progress is saved by `id`, so
  don't reuse an old one.
- For a sign, set `image` to a picture in `lib/assets/images/signs/`.
- Run `flutter test` afterwards. It catches duplicate ids, missing images and
  invalid answers.

## Before releasing to students

For Google Play, see the [release guide](docs/play-store/README.md). Release builds
leave out the AI Coach unless `AI_COACH_URL` is set.

- [ ] Have a driving instructor check every question and explanation.
- [ ] Have fluent speakers check the AI Coach in the languages students use.
- [ ] Confirm Ontario's terms for reusing the handbook's text and images.
- [ ] Host the AI Coach server, with access control and usage limits. Right now,
      anyone who can reach it can use up the Gemini quota.
- [ ] Tell students not to share personal details with the AI Coach. Google may
      use what is sent on Gemini's free tier to improve its products.
- [ ] Test on real Android and iPhone devices.

The sign-in and registration screens are unfinished placeholders. They're still
in the code, but the app doesn't link to them.

## Credits

- Questions, signs and handbook text are based on the Official MTO Driver's
  Handbook. This is a study aid, not an official Ontario government app. For the
  law itself, see the
  [Highway Traffic Act](https://www.ontario.ca/laws/statute/90h08).
- The [Overpass](https://github.com/RedHatOfficial/Overpass) typeface is used
  under the [SIL Open Font License](eaststarg1_frontend/lib/assets/fonts/Overpass-OFL.txt).
