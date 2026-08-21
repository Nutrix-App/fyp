import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/chat_message.dart';
import '../navigation/route_names.dart';
import '../providers/profile_provider.dart';
import '../services/meal_service.dart';
import '../services/token_storage.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_bottom_nav.dart';
import '../widgets/initials_avatar.dart';
import 'history_screen.dart';
import 'log_screen.dart';
import 'profile_screen.dart';

const _staticReply = 'NutriBot abhi development mein hai — jald aa raha hai!';

const _suggestedPrompts = [
  'What can I eat for 200 kcal?',
  'Log a chicken sandwich',
  'Suggest a high-protein snack',
];

String _formatTime(DateTime dt) {
  final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  final period = dt.hour >= 12 ? 'PM' : 'AM';
  return '$hour12:$minute $period';
}

/// Chat UI shell only — design/NutriBot Chat.png. Per CLAUDE.md, NutriBot
/// is a future feature: no real backend/AI logic yet. Every message the
/// user sends gets the same hardcoded reply.
class NutriBotScreen extends StatefulWidget {
  const NutriBotScreen({super.key, this.mealService, this.tokenStorage});

  /// Forwarded to History (which eager-fetches on open), same reasoning
  /// as HomeScreen's own DI chain — not used by NutriBot itself.
  final MealService? mealService;
  final TokenStorage? tokenStorage;

  @override
  State<NutriBotScreen> createState() => _NutriBotScreenState();
}

class _NutriBotScreenState extends State<NutriBotScreen> {
  final List<ChatMessage> _messages = [];
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _messages.add(
      ChatMessage(
        text:
            "Hi! I'm your personal dietitian assistant. I can help you log meals, track calories, or suggest healthy recipes. What's on your mind today?",
        sender: ChatSender.bot,
        time: _formatTime(DateTime.now()),
      ),
    );
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  void _sendMessage(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    setState(() {
      _messages.add(
        ChatMessage(text: trimmed, sender: ChatSender.user, time: _formatTime(DateTime.now())),
      );
    });
    _inputController.clear();
    _scrollToBottom();

    Future.delayed(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      setState(() {
        _messages.add(
          ChatMessage(text: _staticReply, sender: ChatSender.bot, time: _formatTime(DateTime.now())),
        );
      });
      _scrollToBottom();
    });
  }

  void _push(BuildContext context, Widget screen, {String? name}) {
    Navigator.of(context).push(
      PageRouteBuilder(
        settings: name != null ? RouteSettings(name: name) : null,
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, animation, __) => screen,
        transitionsBuilder: (_, animation, __, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<ProfileProvider>().profile;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBg(context),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: FloatingActionButton(
        onPressed: () => _push(context, const LogScreen()),
        backgroundColor: AppColors.primary,
        shape: const CircleBorder(),
        child: const Icon(Icons.camera_alt_rounded, color: Colors.white),
      ),
      bottomNavigationBar: AppBottomNav(
        current: AppTab.nutriBot,
        onHomeTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
        onHistoryTap: () => _push(
          context,
          HistoryScreen(mealService: widget.mealService, tokenStorage: widget.tokenStorage),
        ),
        onNutriBotTap: () {},
        onProfileTap: () => _push(
          context,
          ProfileScreen(mealService: widget.mealService, tokenStorage: widget.tokenStorage),
          name: profileRouteName,
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('NutriBot', style: AppTextStyles.logo),
                  InkWell(
                    onTap: () => _push(
                      context,
                      ProfileScreen(mealService: widget.mealService, tokenStorage: widget.tokenStorage),
                    ),
                    customBorder: const CircleBorder(),
                    child: InitialsAvatar(
                      name: profile.name,
                      photoBytes: context.watch<ProfileProvider>().photoBytes,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Personal AI Dietitian • Online',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: AppColors.textSecondaryOf(context)),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                itemCount: _suggestedPrompts.length,
                separatorBuilder: (context, index) => const SizedBox(width: 10),
                itemBuilder: (context, index) {
                  final prompt = _suggestedPrompts[index];
                  return InkWell(
                    onTap: () => _sendMessage(prompt),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.cardOf(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.borderOf(context)),
                      ),
                      child: Text(
                        prompt,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimaryOf(context),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                itemCount: _messages.length,
                itemBuilder: (context, index) => _ChatBubble(message: _messages[index]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Attachments coming soon')),
                      );
                    },
                    icon: Icon(Icons.add_circle_outline_rounded, color: AppColors.textSecondaryOf(context)),
                  ),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: AppColors.cardOf(context),
                        borderRadius: BorderRadius.circular(28),
                        border: Border.all(color: AppColors.borderOf(context)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _inputController,
                              onSubmitted: _sendMessage,
                              textInputAction: TextInputAction.send,
                              style: TextStyle(color: AppColors.textPrimaryOf(context)),
                              decoration: InputDecoration(
                                hintText: 'Ask anything about nutrition...',
                                hintStyle: TextStyle(color: AppColors.textMutedOf(context), fontSize: 14),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Voice input coming soon')),
                              );
                            },
                            icon: Icon(Icons.mic_none_rounded, color: AppColors.textMutedOf(context), size: 20),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _sendMessage(_inputController.text),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                      child: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final isBot = message.sender == ChatSender.bot;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: isBot ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          if (isBot) ...[
            Row(
              children: [
                const Icon(Icons.smart_toy_outlined, color: AppColors.primary, size: 16),
                const SizedBox(width: 6),
                Text(
                  'NutriBot',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondaryOf(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isBot ? AppColors.cardOf(context) : AppColors.primaryDark,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                message.text,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: isBot ? AppColors.textPrimaryOf(context) : Colors.white,
                ),
              ),
            ),
          ),
          if (!isBot) ...[
            const SizedBox(height: 4),
            Text(
              message.time,
              style: TextStyle(fontSize: 11, color: AppColors.textMutedOf(context)),
            ),
          ],
        ],
      ),
    );
  }
}
