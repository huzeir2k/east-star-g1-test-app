/// Prepares the chat history for searching the handbook and for sending
/// to the model.
library conversation;

import 'dart:math';

import 'gemini_client.dart';

/// Most history turns sent to the model with each question.
const int maxHistoryTurns = 10;

/// Longest question accepted, in UTF-16 code units. The app stops students
/// at 1000 characters, but one visible character can be several units in
/// some languages.
const int maxMessageLength = 4000;

/// Longest earlier turn sent to the model, so a made-up history can't run up
/// the cost. Longer ones are cut.
const int maxTurnLength = 6000;

/// Longest piece of each earlier turn used when searching the handbook.
const int _maxContextChars = 500;

/// Keeps the most recent [maxTurns] turns, starting on a user turn as the
/// Gemini API expects.
List<ChatTurn> trimHistory(
  List<ChatTurn> history, {
  int maxTurns = maxHistoryTurns,
}) {
  return history
      .sublist(max(0, history.length - maxTurns))
      .skipWhile((turn) => turn.role != 'user')
      .map(
        (turn) => turn.text.length <= maxTurnLength
            ? turn
            : ChatTurn(
                role: turn.role,
                text: turn.text.substring(0, maxTurnLength),
              ),
      )
      .toList();
}

/// Builds the text used to search the handbook.
///
/// Includes the previous exchange, because a follow-up like "why?" or "B"
/// says nothing about the topic by itself.
String buildSearchQuery(String message, List<ChatTurn> history) {
  String? lastFrom(String role) {
    for (final turn in history.reversed) {
      if (turn.role == role) return _tail(turn.text);
    }
    return null;
  }

  return [
    lastFrom('user'),
    lastFrom('model'),
    message,
  ].whereType<String>().join('\n');
}

/// The end of [text], where a quiz question or conclusion usually is.
String _tail(String text) => text.length <= _maxContextChars
    ? text
    : text.substring(text.length - _maxContextChars);
