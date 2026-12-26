import 'dart:async';

import 'package:flutter/foundation.dart';

import '../navigation/route_names.dart';
import '../models/chat.dart';
import '../services/auth_service.dart' show AuthException;
import '../services/chat_service.dart';
import '../services/token_storage.dart';

// This greeting is a client-only, unsent bubble (never round-trips through
// Gemini) — always in English per user preference, regardless of the
// language the conversation goes on to use once they start replying (the
// backend mirrors whatever language the user writes in from then on).
const _greeting =
    "Hi! I'm NutriBot. I can log a meal for you (add 2 gulab jamun to lunch) or answer questions about your logged meals — like "
    '"How did today go?", "Show me this week\'s pattern", or "How many '
    'times did I eat biryani last week?".';

ChatMessageModel _greetingMessage() =>
    const ChatMessageModel(role: ChatRole.bot, text: _greeting);

/// Owns the NutriBot chat state: the current conversation's messages, the
/// conversation-history list, and whether the floating chat overlay is
/// open. Registered app-wide in main.dart's MultiProvider so the global
/// floating bubble and the overlay sheet share one instance.
///
/// [ChatService]/[TokenStorage] are injectable for tests (same pattern as
/// [InsightsProvider]).
class ChatProvider extends ChangeNotifier {
  ChatProvider({ChatService? service, TokenStorage? tokenStorage, Map<String, dynamic>? Function()? workoutContext})
    : _service = service ?? ChatService(),
      _tokenStorage = tokenStorage ?? SecureTokenStorage(),
      _workoutContext = workoutContext;

  final ChatService _service;
  final TokenStorage _tokenStorage;

  /// Today's workout from the app's plan (null if not known), sent with each
  /// message so NutriBot can say which exercises are due.
  final Map<String, dynamic>? Function()? _workoutContext;

  // --- current conversation ---
  final List<ChatMessageModel> _messages = [_greetingMessage()];
  String? _conversationId;
  bool _isSending = false;
  String? _sendError;

  /// Goes up on every send, stop, new chat, opened chat and reset. A reply
  /// that comes back after it changed belongs to a send that was stopped or
  /// left behind, so it is not shown.
  int _sendRun = 0;

  /// True after the user stopped the last reply (shows "You stopped this
  /// reply."), cleared by the next send or chat change.
  bool _stopped = false;

  // --- history list ---
  List<ChatConversationSummary> _history = const [];
  bool _isLoadingHistory = false;
  String? _historyError;
  bool _isLoadingConversation = false;

  // --- overlay ---
  bool _overlayOpen = false;

  List<ChatMessageModel> get messages => List.unmodifiable(_messages);
  String? get conversationId => _conversationId;
  bool get isSending => _isSending;
  String? get sendError => _sendError;
  bool get stopped => _stopped;

  List<ChatConversationSummary> get history => _history;
  bool get isLoadingHistory => _isLoadingHistory;
  String? get historyError => _historyError;
  bool get isLoadingConversation => _isLoadingConversation;

  bool get overlayOpen => _overlayOpen;

  void setOverlayOpen(bool open) {
    if (_overlayOpen == open) return;
    _overlayOpen = open;
    if (!open) _overlayCloser = null;
    notifyListeners();
  }

  /// Closes the open chat overlay (set by `showChatSheet`, cleared when it
  /// closes). Called when the app moves to another screen, so the chat does
  /// not stay on top of a screen the user just opened from the bottom bar.
  VoidCallback? _overlayCloser;

  void attachOverlayCloser(VoidCallback closer) => _overlayCloser = closer;

  void closeOverlay() => _overlayCloser?.call();

  /// Reset to a fresh, unsaved conversation (the "New Chat" button).
  void startNewChat() {
    _messages
      ..clear()
      ..add(_greetingMessage());
    _conversationId = null;
    _sendError = null;
    _isSending = false;
    _stopped = false;
    _sendRun++;
    notifyListeners();
  }

  /// Stops waiting for the reply to the last message (the stop button).
  /// The user's message stays and they can type again at once. The server
  /// may still finish that message: a late reply is not shown, but if it
  /// started a new conversation that id is kept (so the next message goes
  /// to the same thread), and if it saved a meal, Home and History refresh.
  void stopSending() {
    if (!_isSending) return;
    _sendRun++;
    _isSending = false;
    _sendError = null;
    _stopped = true;
    notifyListeners();
  }

  Future<void> sendMessage(String rawText) async {
    final text = rawText.trim();
    if (text.isEmpty || _isSending) return;

    _messages.add(ChatMessageModel(role: ChatRole.user, text: text, timestamp: DateTime.now()));
    _isSending = true;
    _sendError = null;
    _stopped = false;
    final run = ++_sendRun;
    final startedIn = _conversationId;
    notifyListeners();

    try {
      final token = await _tokenStorage.readToken();
      if (token == null) throw const AuthException('Please log in again.');

      final result = await _service.sendMessage(
        token: token,
        message: text,
        conversationId: startedIn,
        workout: _workoutContext?.call(),
      );
      if (run != _sendRun) {
        // Stopped (or the chat changed) while waiting.
        if (result.mealsLogged) mealsChanged.value++;
        if (_stopped && _conversationId == null && startedIn == null) {
          _conversationId = result.conversationId;
          unawaited(loadHistory(silent: true));
        }
        return;
      }
      _conversationId = result.conversationId;
      if (result.mealsLogged) mealsChanged.value++;
      _messages.add(
        ChatMessageModel(
          role: ChatRole.bot,
          text: result.reply,
          timestamp: DateTime.now(),
          confirm: result.confirm,
        ),
      );
      // Keep the history list fresh so a brand-new thread shows up there.
      unawaited(loadHistory(silent: true));
    } on AuthException catch (e) {
      if (run == _sendRun) _sendError = e.message;
    } finally {
      if (run == _sendRun) {
        _isSending = false;
        notifyListeners();
      }
    }
  }

  /// Retry the last user message after a failed send (drops the stale
  /// error, re-sends the trailing user turn).
  Future<void> retryLastMessage() async {
    if (_isSending) return;
    if (_messages.isEmpty || _messages.last.role != ChatRole.user) return;
    final text = _messages.removeLast().text;
    _sendError = null;
    notifyListeners();
    await sendMessage(text);
  }

  Future<void> loadHistory({bool silent = false}) async {
    if (!silent) {
      _isLoadingHistory = true;
      _historyError = null;
      notifyListeners();
    }
    try {
      final token = await _tokenStorage.readToken();
      if (token == null) throw const AuthException('Please log in again.');
      _history = await _service.listConversations(token: token);
    } on AuthException catch (e) {
      if (!silent) _historyError = e.message;
    } finally {
      _isLoadingHistory = false;
      notifyListeners();
    }
  }

  Future<void> openConversation(String id) async {
    _isLoadingConversation = true;
    _sendError = null;
    _isSending = false;
    _stopped = false;
    _sendRun++;
    notifyListeners();
    try {
      final token = await _tokenStorage.readToken();
      if (token == null) throw const AuthException('Please log in again.');
      final detail = await _service.getConversation(token: token, id: id);
      _conversationId = detail.id;
      _messages
        ..clear()
        ..addAll(detail.messages.isEmpty ? [_greetingMessage()] : detail.messages);
    } on AuthException catch (e) {
      _sendError = e.message;
    } finally {
      _isLoadingConversation = false;
      notifyListeners();
    }
  }

  /// Wipe on sign-out / account deletion so a previous user's chat can't
  /// linger (same pattern as the other providers' reset()).
  void reset() {
    _messages
      ..clear()
      ..add(_greetingMessage());
    _conversationId = null;
    _history = const [];
    _isSending = false;
    _sendError = null;
    _stopped = false;
    _sendRun++;
    _historyError = null;
    closeOverlay();
    _overlayOpen = false;
    _overlayCloser = null;
    notifyListeners();
  }
}
