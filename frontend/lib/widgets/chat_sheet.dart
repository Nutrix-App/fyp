import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/voice_input.dart';
import '../models/chat.dart';
import '../providers/chat_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import 'brand_motion.dart';

bool _isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

/// The light green glow at the top of the card (approved "Aura" design).
Color _glowOf(BuildContext context) =>
    _isDark(context) ? const Color(0x2934C685) : const Color(0xFFDDF4E9);

/// NutriBot's reply bubble: a soft mint, or a green-tinted charcoal in dark mode.
Color _botBubbleOf(BuildContext context) =>
    _isDark(context) ? const Color(0xFF1F2A25) : const Color(0xFFF1F8F4);

/// Suggested-prompt pills and the EN/UR chip.
Color _pillOf(BuildContext context) =>
    _isDark(context) ? const Color(0xFF22302A) : const Color(0xFFEFF6F2);

/// The saffron end of the input box's border.
const _auraSaffron = Color(0xFFF7C873);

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
void showChatSheet(BuildContext context, {OverlayState? overlay, VoiceInput? voiceInput}) {
  final chatProvider = context.read<ChatProvider>();
  if (chatProvider.overlayOpen) return; // already open

  final overlayState = overlay ?? Overlay.of(context, rootOverlay: true);
  chatProvider.setOverlayOpen(true);

  late OverlayEntry entry;
  var closed = false;
  void close() {
    if (closed) return; // guards a double-fire (e.g. scrim + X in one frame)
    closed = true;
    // Let go of the message box's focus first: removing the overlay while
    // the box still had focus left a focus node with no layout behind, and
    // the web build then crashed asking for its position.
    FocusManager.instance.primaryFocus?.unfocus();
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
    // When the keyboard is open it covers the bottom nav too, so the card
    // stops just above the keyboard instead (and the message box stays in
    // sight while typing).
    final keyboard = media.viewInsets.bottom;
    final bottomReserved = keyboard > 0 ? keyboard : _bottomNavClearance + media.padding.bottom;

    // Opens with a short fade, and the card rises into place (no motion
    // when the phone asks for less of it).
    final openFor = motionAllowed(context) ? const Duration(milliseconds: 320) : Duration.zero;
    return Positioned.fill(
      bottom: bottomReserved,
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onClose,
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 0.45),
                duration: openFor,
                builder: (context, a, _) => ColoredBox(color: Colors.black.withValues(alpha: a)),
              ),
            ),
          ),
          // Equal margin on every side — this Padding IS the margin, the
          // card fills whatever's left, so all four sides match exactly.
          // On a real phone the top margin starts below the status bar /
          // notch, so the header and its X are never hidden under it.
          Padding(
            padding: EdgeInsets.fromLTRB(24, 24 + media.padding.top, 24, 24),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: openFor,
              curve: Curves.easeOutCubic,
              builder: (context, t, child) => Opacity(
                opacity: t,
                child: Transform.translate(
                  offset: Offset(0, 28 * (1 - t)),
                  child: Transform.scale(scale: 0.96 + 0.04 * t, child: child),
                ),
              ),
              // The card already sits clear of the status bar and the
              // gesture bar, so its insides need no extra safe-area space.
              child: MediaQuery.removeViewInsets(
                context: context,
                removeBottom: true,
                child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                removeBottom: true,
                child: Material(
                  color: AppColors.scaffoldBg(context),
                  borderRadius: BorderRadius.circular(30),
                  clipBehavior: Clip.antiAlias,
                  elevation: 16,
                  child: DecoratedBox(
                    // A soft green glow at the top of the card.
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment.topCenter,
                        radius: 1.2,
                        colors: [_glowOf(context), _glowOf(context).withValues(alpha: 0)],
                        stops: const [0, 0.6],
                      ),
                    ),
                    child: _ChatSheet(onClose: onClose, voiceInput: voiceInput),
                  ),
                ),
              ),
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
  final _searchController = TextEditingController();
  String _search = ''; // what the history search box holds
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
    _searchController.dispose();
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
    _searchController.clear();
    setState(() {
      _view = _View.history;
      _search = '';
    });
    await context.read<ChatProvider>().loadHistory();
  }

  Future<void> _openConversation(String id) async {
    await context.read<ChatProvider>().openConversation(id);
    if (mounted) setState(() => _view = _View.chat);
  }

  void _newChatFromHistory() {
    context.read<ChatProvider>().startNewChat();
    _inputController.clear();
    setState(() => _view = _View.chat);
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
        Expanded(
          child: _view == _View.history ? _historyView(context, chat) : _chatView(context, chat),
        ),
      ],
    );
  }

  /// A round, softly tinted header button.
  Widget _roundButton(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
        color: AppColors.textSecondaryOf(context),
        style: IconButton.styleFrom(overlayColor: Colors.transparent, 
          fixedSize: const Size(38, 38),
          minimumSize: const Size(38, 38),
          backgroundColor: _isDark(context)
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.white.withValues(alpha: 0.75),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, ChatProvider chat) {
    if (_view == _View.history) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(6, 12, 12, 4),
        child: Row(
          children: [
            _roundButton(
              context,
              tooltip: 'Back to chat',
              icon: Icons.arrow_back_rounded,
              onPressed: () => setState(() => _view = _View.chat),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Chat history',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimaryOf(context),
                ),
              ),
            ),
            _roundButton(
              context,
              tooltip: 'Close',
              icon: Icons.close_rounded,
              onPressed: widget.onClose,
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
      child: Row(
        children: [
          Text(
            'NutriBot',
            key: const Key('chatSheetTitle'),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimaryOf(context),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: AppColors.accentOf(context), shape: BoxShape.circle),
          ),
          const Spacer(),
          _roundButton(
            context,
            tooltip: 'New chat',
            icon: Icons.add_rounded,
            onPressed: () {
              context.read<ChatProvider>().startNewChat();
              _inputController.clear();
            },
          ),
          _roundButton(
            context,
            tooltip: 'Chat history',
            icon: Icons.history_rounded,
            onPressed: _openHistory,
          ),
          _roundButton(
            context,
            tooltip: 'Close',
            icon: Icons.close_rounded,
            onPressed: widget.onClose,
          ),
        ],
      ),
    );
  }

  /// A fresh chat: the orb, a hello, and the suggested questions.
  Widget _welcome(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - 24)),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const _AuraOrb(size: 96),
              const SizedBox(height: 24),
              Text(
                "Hi! I'm NutriBot.",
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 25,
                  height: 1.2,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: AppColors.textPrimaryOf(context),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Log a meal, or ask how your day is going.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  color: AppColors.textSecondaryOf(context),
                ),
              ),
              const SizedBox(height: 22),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final prompt in _suggestedPrompts)
                    Material(
                      color: _pillOf(context),
                      borderRadius: BorderRadius.circular(19),
                      child: InkWell(
                        onTap: () => _send(prompt),
                        borderRadius: BorderRadius.circular(19),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 38),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          child: Text(
                            prompt,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: _isDark(context)
                                  ? AppColors.textPrimaryOf(context)
                                  : const Color(0xFF1F3A30),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chatView(BuildContext context, ChatProvider chat) {
    final fresh = chat.messages.length <= 1 && !chat.isSending;

    return Column(
      children: [
        if (chat.isLoadingConversation) const LinearProgressIndicator(minHeight: 2),
        Expanded(
          child: fresh
              ? _welcome(context)
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  itemCount: chat.messages.length + (chat.isSending || chat.stopped ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i == chat.messages.length) {
                      if (chat.isSending) return const _ThinkingRow();
                      return Padding(
                        key: const Key('chat-stopped'),
                        padding: const EdgeInsets.fromLTRB(6, 2, 6, 8),
                        child: Text(
                          'You stopped this reply.',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontStyle: FontStyle.italic,
                            color: AppColors.textMutedOf(context),
                          ),
                        ),
                      );
                    }
                    final message = chat.messages[i];
                    // Answer buttons only under the newest reply that waits for one.
                    final answerable =
                        i == chat.messages.length - 1 && !chat.isSending && message.confirm != null;
                    return _AppearIn(
                      key: ValueKey('msg-$i-${message.role.name}'),
                      child: _Bubble(message: message, onAnswer: answerable ? _send : null),
                    );
                  },
                ),
        ),
        if (chat.sendError != null)
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 4),
            padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    chat.sendError!,
                    style: const TextStyle(color: AppColors.error, fontSize: 12.5),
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
    final dark = _isDark(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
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
            // Green-to-saffron border around the message box.
            Container(
              padding: const EdgeInsets.all(1.5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(29),
                gradient: LinearGradient(
                  colors: chat.isSending
                      ? [AppColors.borderOf(context), AppColors.borderOf(context)]
                      : const [AppColors.primaryOnDark, _auraSaffron],
                ),
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 0, 5, 0),
                constraints: const BoxConstraints(minHeight: 52),
                decoration: BoxDecoration(
                  color: dark ? AppColors.darkCard : Colors.white,
                  borderRadius: BorderRadius.circular(27.5),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _inputController,
                        enabled: !chat.isSending,
                        onSubmitted: _send,
                        textInputAction: TextInputAction.send,
                        style: TextStyle(fontSize: 14.5, color: AppColors.textPrimaryOf(context)),
                        decoration: InputDecoration(
                          hintText: 'Ask about your meals…',
                          hintStyle: TextStyle(
                            color: AppColors.textMutedOf(context),
                            fontSize: 14.5,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                      ),
                    ),
                    // Which language the mic listens in.
                    TextButton(
                      key: const Key('voice-language'),
                      onPressed: _switchLanguage,
                      style: TextButton.styleFrom(overlayColor: Colors.transparent, 
                        minimumSize: const Size(34, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        backgroundColor: _pillOf(context),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        _urdu ? 'UR' : 'EN',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: accent),
                      ),
                    ),
                    IconButton(
                      key: const Key('voice-mic'),
                      tooltip: _listening ? 'Stop' : 'Speak',
                      onPressed: chat.isSending ? null : _toggleMic,
                      icon: Icon(
                        _listening ? Icons.stop_circle_rounded : Icons.mic_none_rounded,
                        color: _listening
                            ? AppColors.error
                            : (chat.isSending ? AppColors.textMutedOf(context) : accent),
                      ),
                    ),
                    Semantics(
                      button: true,
                      label: chat.isSending ? 'Stop the reply' : 'Send',
                      child: InkWell(
                        key: const Key('chat-send'),
                        onTap: chat.isSending
                            ? () => context.read<ChatProvider>().stopSending()
                            : () => _send(_inputController.text),
                        customBorder: const CircleBorder(),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: chat.isSending
                                ? (dark ? AppColors.darkCardElevated : const Color(0xFFD7E6DF))
                                : AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                          child: chat.isSending
                              ? Center(
                                  child: Container(
                                    width: 12,
                                    height: 12,
                                    decoration: BoxDecoration(
                                      color: accent,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                                )
                              : const Icon(
                                  Icons.arrow_upward_rounded,
                                  color: Colors.white,
                                  size: 20,
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _historyView(BuildContext context, ChatProvider chat) {
    if (chat.isLoadingHistory && chat.history.isEmpty) {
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
      return Stack(
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(30, 0, 30, 70),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const _AuraOrb(size: 76),
                  const SizedBox(height: 18),
                  Text(
                    'No past chats yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimaryOf(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Your chats with NutriBot will show here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.45,
                      color: AppColors.textSecondaryOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _newChatButton(context),
        ],
      );
    }

    final now = DateTime.now();
    final query = _search.trim().toLowerCase();
    final shown = query.isEmpty
        ? chat.history
        : chat.history
              .where(
                (c) =>
                    c.title.toLowerCase().contains(query) ||
                    c.lastMessagePreview.toLowerCase().contains(query),
              )
              .toList();

    // Section label, then that section's chats, in the order the backend gives (newest first).
    final items = <Widget>[];
    String? group;
    for (final c in shown) {
      final g = chatHistoryGroup(c.updatedAt, now);
      if (g != group) {
        group = g;
        items.add(_historySectionLabel(context, g));
      }
      items.add(_historyRow(context, c, showDate: g == 'Earlier'));
    }

    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: _historySearch(context),
            ),
            Expanded(
              child: shown.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(bottom: 70),
                      child: Center(
                        child: Text(
                          'No chats match your search.',
                          style: TextStyle(color: AppColors.textSecondaryOf(context)),
                        ),
                      ),
                    )
                  : ListView(padding: const EdgeInsets.fromLTRB(8, 0, 8, 90), children: items),
            ),
          ],
        ),
        // The list fades out under the New chat button.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 90,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.cardOf(context).withValues(alpha: 0),
                    AppColors.cardOf(context),
                  ],
                  stops: const [0, 0.75],
                ),
              ),
            ),
          ),
        ),
        _newChatButton(context),
      ],
    );
  }

  Widget _historySearch(BuildContext context) {
    final dark = _isDark(context);
    return Container(
      height: 42,
      decoration: BoxDecoration(
        color: dark ? AppColors.darkCardElevated : Colors.white,
        borderRadius: BorderRadius.circular(21),
        boxShadow: dark
            ? null
            : const [BoxShadow(color: Color(0x14102A1E), blurRadius: 3, offset: Offset(0, 1))],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 19, color: AppColors.textMutedOf(context)),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              key: const Key('chat-history-search'),
              controller: _searchController,
              onChanged: (v) => setState(() => _search = v),
              textInputAction: TextInputAction.search,
              style: TextStyle(fontSize: 14, color: AppColors.textPrimaryOf(context)),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                hintText: 'Search your chats',
                hintStyle: TextStyle(fontSize: 13.5, color: AppColors.textMutedOf(context)),
              ),
            ),
          ),
          if (_search.isNotEmpty)
            GestureDetector(
              onTap: () {
                _searchController.clear();
                setState(() => _search = '');
              },
              child: Semantics(
                button: true,
                label: 'Clear search',
                child: Icon(Icons.close_rounded, size: 18, color: AppColors.textMutedOf(context)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _historySectionLabel(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 16, 14, 6),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.9,
          color: AppColors.textMutedOf(context),
        ),
      ),
    );
  }

  Widget _historyRow(BuildContext context, ChatConversationSummary c, {required bool showDate}) {
    final accent = AppColors.accentOf(context);
    final preview = c.lastMessagePreview.replaceAll('**', '');
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _openConversation(c.id),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: _pillOf(context), shape: BoxShape.circle),
                child: Icon(Icons.chat_bubble_outline_rounded, size: 18, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimaryOf(context),
                      ),
                    ),
                    if (preview.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        preview,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
                      ),
                    ],
                  ],
                ),
              ),
              if (showDate && c.updatedAt != null) ...[
                const SizedBox(width: 8),
                Text(
                  chatHistoryDate(c.updatedAt!, DateTime.now()),
                  style: TextStyle(fontSize: 11, color: AppColors.textMutedOf(context)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _newChatButton(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 16,
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(23),
            boxShadow: const [
              BoxShadow(color: Color(0x5912805C), blurRadius: 20, offset: Offset(0, 8)),
            ],
          ),
          child: FilledButton.icon(
            key: const Key('chat-history-new-chat'),
            onPressed: _newChatFromHistory,
            icon: const Icon(Icons.add_rounded, size: 19),
            label: const Text('New chat'),
            style: FilledButton.styleFrom(overlayColor: Colors.transparent, 
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 46),
              padding: const EdgeInsets.symmetric(horizontal: 22),
              shape: const StadiumBorder(),
              textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }
}

/// Which section of the chat history a chat goes in, by its last update
/// (the phone's own calendar day): "Today", "Yesterday", "This week"
/// (2-6 days ago) or "Earlier".
String chatHistoryGroup(DateTime? updatedAt, DateTime now) {
  if (updatedAt == null) return 'Earlier';
  final local = updatedAt.toLocal();
  final day = DateTime(local.year, local.month, local.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  if (diff <= 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return 'This week';
  return 'Earlier';
}

const _monthNames = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The date shown next to an older chat: "12 Dec", with the year when it is
/// not this year ("16 Sep 2025").
String chatHistoryDate(DateTime updatedAt, DateTime now) {
  final d = updatedAt.toLocal();
  final base = '${d.day} ${_monthNames[d.month - 1]}';
  return d.year == now.year ? base : '$base ${d.year}';
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, this.onAnswer});

  final ChatMessageModel message;

  /// Sends a tapped answer button's words (null: no buttons).
  final ValueChanged<String>? onAnswer;

  @override
  Widget build(BuildContext context) {
    final isBot = message.role == ChatRole.bot;
    final maxWidth = MediaQuery.of(context).size.width * 0.78;
    final text = Text(
      message.text,
      style: TextStyle(
        fontSize: 15,
        height: 1.45,
        color: isBot ? AppColors.textPrimaryOf(context) : Colors.white,
      ),
    );

    if (!isBot) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Align(
          alignment: Alignment.centerRight,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth * 0.9),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
              decoration: const BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(20),
                  topRight: Radius.circular(20),
                  bottomLeft: Radius.circular(20),
                  bottomRight: Radius.circular(6),
                ),
              ),
              child: text,
            ),
          ),
        ),
      );
    }

    final hasButtons = onAnswer != null && message.confirm != null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: _AuraOrb(size: 28, animate: false),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Container(
                width: hasButtons ? double.infinity : null,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _botBubbleOf(context),
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(6),
                    topRight: Radius.circular(20),
                    bottomLeft: Radius.circular(20),
                    bottomRight: Radius.circular(20),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    text,
                    if (hasButtons) ...[
                      const SizedBox(height: 12),
                      _AnswerButtons(choices: message.confirm!, onAnswer: onAnswer!),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown while NutriBot works on a reply: the orb turns quickly, "Thinking…"
/// shimmers green to saffron, and a line below says what it is doing.
class _ThinkingRow extends StatefulWidget {
  const _ThinkingRow();

  @override
  State<_ThinkingRow> createState() => _ThinkingRowState();
}

class _ThinkingRowState extends State<_ThinkingRow> with SingleTickerProviderStateMixin {
  static const _steps = ['Reading your message…', 'Checking your meals…', 'Writing a reply…'];

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started && motionAllowed(context)) {
      _started = true;
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final secondary = AppColors.textSecondaryOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const _AuraOrb(size: 44, fast: true),
          const SizedBox(width: 16),
          Expanded(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                final phase = _c.value * _steps.length;
                final step = phase.floor() % _steps.length;
                final sweep = phase - phase.floor();
                final title = Text(
                  'Thinking…',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: _started ? Colors.white : secondary,
                  ),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_started)
                      ShaderMask(
                        blendMode: BlendMode.srcIn,
                        shaderCallback: (rect) {
                          final offset = 4 * sweep - 2;
                          return LinearGradient(
                            begin: Alignment(-1 + offset, 0),
                            end: Alignment(1 + offset, 0),
                            colors: [secondary, AppColors.accentOf(context), kSaffron, secondary],
                            stops: const [0.3, 0.45, 0.55, 0.7],
                          ).createShader(rect);
                        },
                        child: title,
                      )
                    else
                      title,
                    const SizedBox(height: 3),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 350),
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0, 0.4),
                            end: Offset.zero,
                          ).animate(animation),
                          child: child,
                        ),
                      ),
                      child: Text(
                        _steps[step],
                        key: ValueKey(step),
                        style: TextStyle(fontSize: 13, color: secondary),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// NutriBot's orb: a green and saffron blob that slowly changes shape and
/// turns. [fast] while it thinks; a resting orb turns a few times and stops,
/// so the phone isn't kept busy. Still when the phone asks for less motion.
class _AuraOrb extends StatefulWidget {
  const _AuraOrb({required this.size, this.fast = false, this.animate = true});

  final double size;
  final bool fast;
  final bool animate;

  @override
  State<_AuraOrb> createState() => _AuraOrbState();
}

class _AuraOrbState extends State<_AuraOrb> with SingleTickerProviderStateMixin {
  static const _restingTurns = 3;

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.fast ? const Duration(milliseconds: 2400) : const Duration(seconds: 7),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started && widget.animate && motionAllowed(context)) {
      _started = true;
      widget.fast ? _c.repeat() : _c.repeat(count: _restingTurns);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Two lumpy shapes; [m] (0..1) moves between them. Each side's two radii
  /// add up to the whole side, so the blob always stays closed and round.
  static BorderRadius _blob(double s, double m) {
    Radius r(double ax, double ay, double bx, double by) =>
        Radius.elliptical(s * (ax + (bx - ax) * m), s * (ay + (by - ay) * m));
    return BorderRadius.only(
      topLeft: r(.42, .48, .58, .55),
      topRight: r(.58, .42, .42, .58),
      bottomRight: r(.55, .58, .45, .42),
      bottomLeft: r(.45, .52, .55, .45),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return ExcludeSemantics(
      child: SizedBox(
        width: s,
        height: s,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final t = _c.value;
            final m = (1 - math.cos(2 * math.pi * t)) / 2;
            final glow = math.sin(math.pi * ((t * 2) % 1));
            final inner = s * 0.14;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                if (widget.animate)
                  Positioned(
                    left: -s * 0.14,
                    top: -s * 0.14,
                    right: -s * 0.14,
                    bottom: -s * 0.14,
                    child: Transform.scale(
                      scale: 1 + 0.16 * glow,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              AppColors.primaryOnDark.withValues(alpha: 0.34 - 0.14 * glow),
                              AppColors.primaryOnDark.withValues(alpha: 0),
                            ],
                            stops: const [0.35, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                Positioned.fill(
                  child: Transform.rotate(
                    angle: 2 * math.pi * t,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: _blob(s, m),
                        gradient: const RadialGradient(
                          center: Alignment(-0.4, -0.4),
                          radius: 0.9,
                          colors: [Color(0xFF8BE8BE), AppColors.primary],
                          stops: [0, 0.75],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: inner,
                  top: inner,
                  right: inner,
                  bottom: inner,
                  child: Transform.rotate(
                    angle: 1 - 2 * math.pi * t,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: _blob(s - 2 * inner, 1 - m),
                        gradient: RadialGradient(
                          center: const Alignment(0.3, 0.3),
                          radius: 0.7,
                          colors: [
                            _auraSaffron.withValues(alpha: 0.9),
                            _auraSaffron.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: s * 0.2,
                  top: s * 0.14,
                  width: s * 0.34,
                  height: s * 0.22,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.all(Radius.elliptical(s * 0.17, s * 0.11)),
                      gradient: RadialGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.5),
                          Colors.white.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A new message fades in and rises a little.
class _AppearIn extends StatefulWidget {
  const _AppearIn({super.key, required this.child});

  final Widget child;

  @override
  State<_AppearIn> createState() => _AppearInState();
}

class _AppearInState extends State<_AppearIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (motionAllowed(context)) {
      _c.forward();
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _t,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: _t.value,
        child: Transform.translate(offset: Offset(0, 12 * (1 - _t.value)), child: child),
      ),
    );
  }
}

class _AnswerButtons extends StatelessWidget {
  const _AnswerButtons({required this.choices, required this.onAnswer});

  final ChatConfirmChoices choices;
  final ValueChanged<String> onAnswer;

  Widget _noButton(BuildContext context) => TextButton(
    key: const Key('chat-confirm-no'),
    onPressed: () => onAnswer(choices.no),
    style: TextButton.styleFrom(overlayColor: Colors.transparent, 
      foregroundColor: AppColors.textSecondaryOf(context),
      minimumSize: const Size(64, 40),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
    ),
    child: Text(choices.no),
  );

  @override
  Widget build(BuildContext context) {
    if (choices.options.isNotEmpty) {
      // Which meal: one button each, two to a row, then "Nahi".
      final optionStyle = FilledButton.styleFrom(overlayColor: Colors.transparent, 
        backgroundColor: _isDark(context) ? AppColors.darkCardElevated : Colors.white,
        foregroundColor: AppColors.textPrimaryOf(context),
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
      );
      return LayoutBuilder(
        builder: (context, box) {
          final half = (box.maxWidth - 8) / 2;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in choices.options)
                    SizedBox(
                      width: half,
                      child: FilledButton(
                        key: Key('chat-option-$option'),
                        onPressed: () => onAnswer(option),
                        style: optionStyle,
                        child: Text(option, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              _noButton(context),
            ],
          );
        },
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilledButton(
          key: const Key('chat-confirm-yes'),
          onPressed: () => onAnswer(choices.yes!),
          style: FilledButton.styleFrom(overlayColor: Colors.transparent, 
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 42),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            textStyle: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          child: Text(choices.yes!),
        ),
        _noButton(context),
      ],
    );
  }
}
