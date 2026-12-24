import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/voice_input.dart';
import '../models/chat.dart';
import '../providers/chat_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

const _suggestedPrompts = [
  'Aaj kaisa raha?',
  'Lunch mein 2 gulab jamun add karo',
  'Is hafte ka pattern dikhao',
  'Pichle hafte kitni baar biryani khaya?',
  'Aaj kaunsi exercise karni hai?',
];

/// Approx. rendered height of `AppBottomNav` (icon + label nav items) plus
/// a safety margin — the overlay's dim area and card both stop here, so
/// the real bottom-nav bar underneath (where the current screen has one)
/// is left completely uncovered: no barrier, no card, so hit-testing falls
/// straight through to it and it stays visible + tappable.
const _bottomNavClearance = 76.0;

/// Shows NutriBot as a true centered modal — equal margin on every side,
/// rounded corners all around — instead of a full-height bottom sheet.
/// Deliberately NOT a Navigator route (no `showDialog`/`showModalBottomSheet`):
/// a routed dialog's barrier is a single full-screen widget, so there's no
/// way to carve the bottom-nav strip out of it and leave that strip
/// genuinely interactive. This manages its own [OverlayEntry] instead, so
/// the reserved bottom strip can have literally nothing painted there.
/// The conversation-history list lives inside the same card (in-place
/// swap), not a separate route.
///
/// "Already open" is guarded via [ChatProvider.overlayOpen] rather than a
/// bare top-level static — the provider instance is what actually owns
/// this state (fresh per app session / per test), so it can't leak stale
/// "still open" state the way a file-level variable would across
/// independent widget-tree lifetimes.
///
/// [overlay] lets a caller pass a pre-resolved [OverlayState] instead of
/// deriving one from [context] via `Overlay.of` — needed by the global
/// floating bubble, whose only reachable context is the Navigator's own
/// element (`appNavigatorKey.currentContext`), which sits *above* that
/// Navigator's Overlay in the tree, not below it, so `Overlay.of` can't
/// find it from there. `NavigatorState.overlay` gets it directly, no
/// ancestor search needed. Test/widget call-sites that already have a
/// context genuinely inside the tree (below some Overlay) can omit it.
void showChatSheet(
  BuildContext context, {
  OverlayState? overlay,
  VoiceInput? voiceInput,
}) {
  final chatProvider = context.read<ChatProvider>();
  if (chatProvider.overlayOpen) return; // already open

  final overlayState = overlay ?? Overlay.of(context, rootOverlay: true);
  chatProvider.setOverlayOpen(true);

  late OverlayEntry entry;
  var closed = false;
  void close() {
    if (closed) return; // guards a double-fire (e.g. scrim + X in one frame)
    closed = true;
    entry.remove();
    chatProvider.setOverlayOpen(false);
  }

  entry = OverlayEntry(
    builder: (_) => ChangeNotifierProvider<ChatProvider>.value(
      value: chatProvider,
      child: _ChatOverlay(onClose: close, voiceInput: voiceInput),
    ),
  );
  overlayState.insert(entry);
  chatProvider.attachOverlayCloser(close);
}

/// The overlay chrome: a scoped dim barrier + the centered card, both
/// confined to the area above [_bottomNavClearance] (+ the device's own
/// bottom safe-area inset, for gesture-nav/notched devices).
class _ChatOverlay extends StatelessWidget {
  const _ChatOverlay({required this.onClose, this.voiceInput});

  final VoidCallback onClose;
  final VoiceInput? voiceInput;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottomReserved = _bottomNavClearance + media.padding.bottom;

    return Positioned.fill(
      bottom: bottomReserved,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              child: Container(color: Colors.black.withValues(alpha: 0.45)),
            ),
          ),
          // Equal margin on every side — this Padding IS the margin, the
          // card fills whatever's left, so all four sides match exactly.
          // On a real phone the top margin starts below the status bar /
          // notch, so the header and its X are never hidden under it.
          Padding(
            padding: EdgeInsets.fromLTRB(24, 24 + media.padding.top, 24, 24),
            // The card already sits clear of the status bar and the
            // gesture bar, so its insides need no extra safe-area space.
            child: MediaQuery.removePadding(
              context: context,
              removeTop: true,
              removeBottom: true,
              child: Material(
                color: AppColors.scaffoldBg(context),
                borderRadius: BorderRadius.circular(24),
                clipBehavior: Clip.antiAlias,
                elevation: 16,
                child: _ChatSheet(onClose: onClose, voiceInput: voiceInput),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _View { chat, history }

class _ChatSheet extends StatefulWidget {
  const _ChatSheet({required this.onClose, this.voiceInput});

  final VoidCallback onClose;

  /// Speech-to-text for the mic button (tests pass a fake).
  final VoiceInput? voiceInput;

  @override
  State<_ChatSheet> createState() => _ChatSheetState();
}

class _ChatSheetState extends State<_ChatSheet> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  _View _view = _View.chat;
  int _lastMessageCount = 0;

  late final VoiceInput _voice = widget.voiceInput ?? SpeechVoiceInput();
  bool _listening = false; // the user wants the mic on
  bool _urdu = false; // the language the mic listens in
  String? _voiceError;

  /// Each start of the phone's recognizer gets a number. Words from an older
  /// one are ignored, so a late result can't refill the box after a send.
  int _voiceRun = 0;
  DictationJoiner? _dictation; // the words heard since the mic was turned on
  DateTime? _micOnSince;
  int _quietRestarts = 0; // restarts in a row with no new words

  /// The mic keeps listening until the user taps it again or sends; after
  /// this long it stops anyway.
  static const _maxListening = Duration(minutes: 3);

  /// About a minute of silence (Android stops every ~5-8 s): stop the mic.
  static const _maxQuietRestarts = 8;

  /// Mic button: start or stop. The words appear in the box; the user reads
  /// them and taps send, so nothing goes out that they did not see.
  Future<void> _toggleMic() async {
    if (_listening) {
      setState(() => _listening = false);
      // Words still on their way from this run may land in the box.
      await _voice.stop();
      return;
    }
    setState(() {
      _voiceError = null;
      _listening = true;
    });
    _micOnSince = DateTime.now();
    _quietRestarts = 0;
    _dictation = DictationJoiner(_inputController.text);
    await _listen();
  }

  Future<void> _listen() async {
    final run = ++_voiceRun;
    // Keep what was heard so far; if the user changed the box, start from it.
    final dictation = _dictation ??= DictationJoiner(_inputController.text);
    dictation.startRun();
    if (dictation.text != _inputController.text.trim()) {
      _dictation = DictationJoiner(_inputController.text);
    }
    final ok = await _voice.start(
      urdu: _urdu,
      onText: (text, done) {
        if (!mounted || run != _voiceRun) return;
        final dictation = _dictation;
        if (dictation == null) return;
        if (text.trim().isNotEmpty) _quietRestarts = 0;
        dictation.add(text, done: done);
        final value = dictation.text;
        _inputController.value = TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
        );
      },
      onStopped: (canResume) => _onVoiceStopped(run, canResume),
    );
    if (!mounted || run != _voiceRun) return;
    if (!ok) {
      setState(() {
        _listening = false;
        _voiceError =
            "The microphone isn't available. Allow microphone access for NutriX in Settings, then try again.";
      });
    }
  }

  /// The phone stopped listening on its own (often after a pause in speech).
  /// If the user still has the mic on, listen again.
  void _onVoiceStopped(int run, bool canResume) {
    if (!mounted || run != _voiceRun || !_listening) return;
    final tooLong = _micOnSince != null && DateTime.now().difference(_micOnSince!) > _maxListening;
    if (!canResume || tooLong || _quietRestarts >= _maxQuietRestarts) {
      setState(() {
        _listening = false;
        if (!canResume) {
          _voiceError =
              "The microphone stopped. Allow microphone access for NutriX in Settings, then try again.";
        }
      });
      return;
    }
    _quietRestarts++;
    // A moment for the last words of this run to arrive, then listen again.
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (mounted && run == _voiceRun && _listening) _listen();
    });
  }

  /// EN/UR: while the mic is on, it starts again in the new language.
  void _switchLanguage() {
    setState(() => _urdu = !_urdu);
    if (!_listening) return;
    final run = ++_voiceRun; // the old language's words are dropped
    _quietRestarts = 0;
    _voice.stop();
    Future<void>.delayed(const Duration(milliseconds: 350), () {
      if (mounted && run == _voiceRun && _listening) _listen();
    });
  }

  /// Turns the mic off for good and drops any words still on their way.
  void _endVoice() {
    _voiceRun++;
    _dictation = null;
    if (_listening) {
      _voice.stop();
      setState(() => _listening = false);
    }
  }

  @override
  void dispose() {
    _voiceRun++;
    if (_listening) _voice.stop();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  void _send(String text) {
    if (text.trim().isEmpty) return;
    _endVoice(); // a late result must not put this message back in the box
    context.read<ChatProvider>().sendMessage(text);
    _inputController.clear();
  }

  Future<void> _openHistory() async {
    setState(() => _view = _View.history);
    await context.read<ChatProvider>().loadHistory();
  }

  Future<void> _openConversation(String id) async {
    await context.read<ChatProvider>().openConversation(id);
    if (mounted) setState(() => _view = _View.chat);
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();

    if (chat.messages.length != _lastMessageCount) {
      _lastMessageCount = chat.messages.length;
      _scrollToBottom();
    }

    // The card's chrome (background/shape/elevation) is drawn by the
    // Material in _ChatOverlay — this is just the content column. The
    // Padding(all: 24) around that Material gives it (and this Column)
    // tight constraints, so Expanded below works the same as it would in
    // any other fixed-height container.
    return Column(
      children: [
        _header(context, chat),
        const Divider(height: 1),
        Expanded(
          child: _view == _View.history
              ? _historyView(context, chat)
              : _chatView(context, chat),
        ),
      ],
    );
  }

  Widget _header(BuildContext context, ChatProvider chat) {
    if (_view == _View.history) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => setState(() => _view = _View.chat),
            ),
            Text(
              'Chat history',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimaryOf(context),
              ),
            ),
            const Spacer(),
            IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: widget.onClose,
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: AppColors.accentOf(context),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'NutriBot',
            key: const Key('chatSheetTitle'),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimaryOf(context),
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'New chat',
            icon: const Icon(Icons.add_comment_outlined),
            onPressed: () {
              context.read<ChatProvider>().startNewChat();
              _inputController.clear();
            },
          ),
          IconButton(
            tooltip: 'Chat history',
            icon: const Icon(Icons.history_rounded),
            onPressed: _openHistory,
          ),
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close_rounded),
            onPressed: widget.onClose,
          ),
        ],
      ),
    );
  }

  Widget _chatView(BuildContext context, ChatProvider chat) {
    final showSuggestions = chat.messages.length <= 1 && !chat.isSending;

    return Column(
      children: [
        if (chat.isLoadingConversation)
          const LinearProgressIndicator(minHeight: 2),
        if (showSuggestions)
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              itemCount: _suggestedPrompts.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, i) => InkWell(
                onTap: () => _send(_suggestedPrompts[i]),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: AppColors.cardOf(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppColors.borderOf(context)),
                  ),
                  child: Text(
                    _suggestedPrompts[i],
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                ),
              ),
            ),
          ),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            itemCount: chat.messages.length + (chat.isSending ? 1 : 0),
            itemBuilder: (context, i) {
              if (i == chat.messages.length) return const _TypingBubble();
              final message = chat.messages[i];
              // Yes/no buttons only under the newest reply that waits for one.
              final answerable = i == chat.messages.length - 1 && !chat.isSending && message.confirm != null;
              return _Bubble(message: message, onAnswer: answerable ? _send : null);
            },
          ),
        ),
        if (chat.sendError != null)
          Container(
            width: double.infinity,
            color: AppColors.error.withValues(alpha: 0.1),
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    chat.sendError!,
                    style: const TextStyle(
                      color: AppColors.error,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: chat.isSending
                      ? null
                      : () => context.read<ChatProvider>().retryLastMessage(),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        _inputBar(context, chat),
      ],
    );
  }

  Widget _inputBar(BuildContext context, ChatProvider chat) {
    final accent = AppColors.accentOf(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_voiceError != null || _listening)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                child: Text(
                  _voiceError ??
                      (_urdu
                          ? 'Listening in Urdu… tap the mic to stop.'
                          : 'Listening… tap the mic to stop.'),
                  key: const Key('voice-status'),
                  style: TextStyle(
                    fontSize: 12,
                    color: _voiceError != null ? AppColors.error : accent,
                  ),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppColors.cardOf(context),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: AppColors.borderOf(context)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _inputController,
                            enabled: !chat.isSending,
                            onSubmitted: _send,
                            textInputAction: TextInputAction.send,
                            style: TextStyle(
                              color: AppColors.textPrimaryOf(context),
                            ),
                            decoration: InputDecoration(
                              hintText: 'Ask about your meals…',
                              hintStyle: TextStyle(
                                color: AppColors.textMutedOf(context),
                                fontSize: 14,
                              ),
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                        // Which language the mic listens in.
                        TextButton(
                          key: const Key('voice-language'),
                          onPressed: _switchLanguage,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(36, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            _urdu ? 'UR' : 'EN',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ),
                        IconButton(
                          key: const Key('voice-mic'),
                          tooltip: _listening ? 'Stop' : 'Speak',
                          onPressed: chat.isSending ? null : _toggleMic,
                          icon: Icon(
                            _listening
                                ? Icons.stop_circle_rounded
                                : Icons.mic_none_rounded,
                            color: _listening ? AppColors.error : accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: chat.isSending
                      ? null
                      : () => _send(_inputController.text),
                  customBorder: const CircleBorder(),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: chat.isSending
                          ? AppColors.textMutedOf(context)
                          : AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: chat.isSending
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(
                            Icons.send_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _historyView(BuildContext context, ChatProvider chat) {
    if (chat.isLoadingHistory) {
      return const Center(child: CircularProgressIndicator());
    }
    if (chat.historyError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                chat.historyError!,
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyOf(context),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => context.read<ChatProvider>().loadHistory(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    if (chat.history.isEmpty) {
      return Center(
        child: Text('No past chats yet.', style: AppTextStyles.bodyOf(context)),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: chat.history.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final c = chat.history[i];
        return ListTile(
          title: Text(
            c.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimaryOf(context),
            ),
          ),
          subtitle: Text(
            c.lastMessagePreview,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: AppColors.textSecondaryOf(context)),
          ),
          trailing: c.updatedAt == null
              ? null
              : Text(
                  _shortDate(c.updatedAt!),
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textMutedOf(context),
                  ),
                ),
          onTap: () => _openConversation(c.id),
        );
      },
    );
  }
}

String _shortDate(DateTime dt) {
  final now = DateTime.now();
  final d = DateTime(dt.year, dt.month, dt.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(d).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return '${diff}d ago';
  return '${dt.day}/${dt.month}';
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, this.onAnswer});

  final ChatMessageModel message;

  /// Sends a tapped yes/no button's words (null: no buttons).
  final ValueChanged<String>? onAnswer;

  @override
  Widget build(BuildContext context) {
    final isBot = message.role == ChatRole.bot;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: isBot
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          if (isBot)
            Padding(
              padding: const EdgeInsets.only(bottom: 4, left: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.eco_rounded,
                    size: 14,
                    color: AppColors.accentOf(context),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'NutriBot',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.75,
            ),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isBot
                    ? AppColors.cardOf(context)
                    : AppColors.primaryDark,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    message.text,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.4,
                      color: isBot
                          ? AppColors.textPrimaryOf(context)
                          : Colors.white,
                    ),
                  ),
                  if (onAnswer != null && message.confirm != null) ...[
                    const SizedBox(height: 10),
                    _AnswerButtons(choices: message.confirm!, onAnswer: onAnswer!),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: AppColors.cardOf(context),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.accentOf(context),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'NutriBot is thinking…',
                style: TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The buttons under NutriBot's newest question. Tapping one sends its words.
class _AnswerButtons extends StatelessWidget {
  const _AnswerButtons({required this.choices, required this.onAnswer});

  final ChatConfirmChoices choices;
  final ValueChanged<String> onAnswer;

  ButtonStyle get _filled => FilledButton.styleFrom(
    backgroundColor: AppColors.primary,
    foregroundColor: Colors.white,
    minimumSize: const Size(0, 40),
    padding: const EdgeInsets.symmetric(horizontal: 16),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
  );

  Widget _noButton(BuildContext context) => OutlinedButton(
    key: const Key('chat-confirm-no'),
    onPressed: () => onAnswer(choices.no),
    style: OutlinedButton.styleFrom(
      foregroundColor: AppColors.textPrimaryOf(context),
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      side: BorderSide(color: AppColors.borderOf(context)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
    ),
    child: Text(choices.no),
  );

  @override
  Widget build(BuildContext context) {
    if (choices.options.isNotEmpty) {
      // Which meal: one button each, then "Nahi".
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final option in choices.options)
            FilledButton(
              key: Key('chat-option-$option'),
              onPressed: () => onAnswer(option),
              style: _filled,
              child: Text(option),
            ),
          _noButton(context),
        ],
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: FilledButton(
            key: const Key('chat-confirm-yes'),
            onPressed: () => onAnswer(choices.yes!),
            style: _filled,
            child: Text(choices.yes!),
          ),
        ),
        const SizedBox(width: 8),
        _noButton(context),
      ],
    );
  }
}
