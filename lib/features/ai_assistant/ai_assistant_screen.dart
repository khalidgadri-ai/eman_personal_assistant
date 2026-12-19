import 'package:flutter/material.dart';
import '../../core/ai/ai_service.dart';
import '../../core/services/assistant_prompt.dart';
import '../../core/services/profile_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ai_provider_screen.dart';
import '../settings/settings_button.dart';
import '../../l10n/l10n.dart';
import 'assistant_chat_service.dart';

class AIAssistantScreen extends StatefulWidget {
  const AIAssistantScreen({super.key});

  @override
  State<AIAssistantScreen> createState() => _AIAssistantScreenState();
}

/// فقاعة في المحادثة. [saved] false لإشعار التفعيل: يُعرض فقط، فلا يُحفظ ولا يُرسل سياقًا.
class _Bubble {
  const _Bubble(this.message, {this.saved = true});

  final AssistantChatMessage message;
  final bool saved;
}

class _AIAssistantScreenState extends State<AIAssistantScreen> {
  AiService? _aiService;

  /// null إن تعذّر فتح الصندوق: المحادثة تعمل عندها في الذاكرة فقط، كما كانت قبل الحفظ.
  AssistantChatService? _chat;
  String _systemPrompt = buildAssistantSystemPrompt(null);
  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  /// الرسائل بعد الترحيب. الترحيب نفسه لا يُحفظ: يُكتب عند العرض بلغة التطبيق الحالية.
  final List<_Bubble> _bubbles = [];
  bool _isLoading = false;
  bool _isInitialized = false;
  UserProfile? _profile;
  String? _promptLang;

  @override
  void initState() {
    super.initState();
    _initServices();
  }

  /// تغيير لغة التطبيق يعيد بناء تعليمات المساعد بلغته الجديدة. المحادثة تبقى كما هي، والترحيب
  /// يُكتب عند العرض فيتبع اللغة الجديدة وحده.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final lang = context.appLang;
    if (_promptLang != null && _promptLang != lang && _isInitialized) _reloadInstructions(lang);
    _promptLang = lang;
  }

  Future<void> _reloadInstructions(String lang) async {
    final systemPrompt = buildAssistantSystemPrompt(_profile, lang: lang);
    final service = await AiService.create(systemPrompt: systemPrompt);
    if (!mounted) return;
    setState(() {
      _systemPrompt = systemPrompt;
      _aiService = service;
    });
  }

  Future<void> _initServices() async {
    // التعليمات والترحيب يُبنيان من ملف المستخدم نفسه فقط؛ لو تعذّرت قراءته يبقيان عامّين.
    UserProfile? profile;
    try {
      profile = (await ProfileService.getInstance()).profile;
    } catch (_) {
      profile = null;
    }
    final systemPrompt = buildAssistantSystemPrompt(profile);
    final service = await AiService.create(systemPrompt: systemPrompt);
    AssistantChatService? chat;
    var history = const <AssistantChatMessage>[];
    try {
      chat = await AssistantChatService.getInstance();
      history = chat.messages();
    } catch (e) {
      debugPrint('AIAssistantScreen: could not open the saved chat (${e.runtimeType})');
    }
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _systemPrompt = systemPrompt;
      _aiService = service;
      _chat = chat;
      _bubbles
        ..clear()
        ..addAll(history.map(_Bubble.new));
      _isInitialized = true;
    });
    _scrollToBottom(animate: false);
  }

  /// فشل الحفظ لا يوقف المحادثة: الرسالة تبقى ظاهرة، ولا يُطبع إلا نوع الخطأ.
  Future<void> _save(AssistantChatMessage message) async {
    try {
      await _chat?.add(message);
    } catch (e) {
      debugPrint('AIAssistantScreen: could not save a message (${e.runtimeType})');
    }
  }

  bool get _hasSavedMessages => _bubbles.any((b) => b.saved);

  /// «محادثة جديدة»: يمسح المحادثة المحفوظة بعد تأكيد، ولا يمس شيئًا آخر.
  Future<void> _confirmNewChat() async {
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.cardColor,
        title: Text(l10n.assistantNewChatTitle, style: const TextStyle(color: AppTheme.textColor)),
        content: Text(
          l10n.assistantNewChatBody,
          style: const TextStyle(color: AppTheme.subTextColor, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(l10n.cancel, style: const TextStyle(color: AppTheme.subTextColor)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryColor),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(l10n.assistantNewChat, style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await _chat?.clear();
    } catch (e) {
      debugPrint('AIAssistantScreen: could not clear the chat (${e.runtimeType})');
    }
    if (!mounted) return;
    setState(_bubbles.clear);
  }

  /// يفتح شاشة إعداد المزوّد (المزوّد والموديل والمفتاح) ثم يعيد تهيئة الخدمة بما حُفظ.
  Future<void> _openProviderSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AiProviderScreen()),
    );
    final service = await AiService.create(systemPrompt: _systemPrompt);
    if (!mounted) return;
    setState(() {
      final wasConfigured = _aiService?.isConfigured ?? false;
      _aiService = service;
      if (service.isConfigured && !wasConfigured) {
        _bubbles.add(_Bubble(
          AssistantChatMessage(fromUser: false, text: context.l10n.assistantActivated, at: DateTime.now()),
          saved: false,
        ));
      }
    });
    _scrollToBottom();
  }

  void _sendMessage() async {
    if (_aiService == null || _isLoading) return;
    final text = _promptController.text.trim();
    if (text.isEmpty) return;

    if (!_aiService!.isConfigured) {
      final service = await requireAiService(context, systemPrompt: _systemPrompt);
      if (service == null || !mounted) return;
      _aiService = service;
    }

    // السياق من المحادثة قبل هذا السؤال: أزواج مكتملة فقط، بلا رسائل خطأ ولا إشعارات.
    final previous = AssistantChatService.contextFrom([
      for (final bubble in _bubbles)
        if (bubble.saved) bubble.message,
    ]);
    final question = AssistantChatMessage(fromUser: true, text: text, at: DateTime.now());
    setState(() {
      _bubbles.add(_Bubble(question));
      _isLoading = true;
      _promptController.clear();
    });
    _scrollToBottom();
    await _save(question);

    final result = await _aiService!.askAssistantInConversation(previous, text);
    final answer = AssistantChatMessage(
      fromUser: false,
      text: result.text,
      at: DateTime.now(),
      failed: result.failed,
    );
    // يُحفظ الرد حتى لو غادر المستخدم الشاشة قبل وصوله.
    await _save(answer);

    if (!mounted) return;
    setState(() {
      _bubbles.add(_Bubble(answer));
      _isLoading = false;
    });
    _scrollToBottom();
  }

  void _scrollToBottom({bool animate = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final end = _scrollController.position.maxScrollExtent;
      if (animate) {
        _scrollController.animateTo(end, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      } else {
        _scrollController.jumpTo(end);
      }
    });
  }

  @override
  void dispose() {
    _promptController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.assistantTitle),
        actions: [
          IconButton(
            key: const Key('assistant_new_chat'),
            tooltip: context.l10n.assistantNewChat,
            icon: const Icon(Icons.add_comment_outlined, color: AppTheme.accentColor),
            onPressed: _isInitialized && !_isLoading && _hasSavedMessages ? _confirmNewChat : null,
          ),
          // زر إعداد مزوّد الذكاء الاصطناعي ومفتاحه
          IconButton(
            tooltip: context.l10n.assistantProviderSetup,
            icon: const Icon(Icons.vpn_key_rounded, color: AppTheme.accentColor),
            onPressed: _isInitialized ? _openProviderSettings : null,
          ),
          const SettingsButton(),
        ],
      ),
      body: Column(
        children: [
          // شريط حالة التهيئة
          if (!_isInitialized)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
              color: AppTheme.surfaceColor,
              child: Row(
                children: [
                  SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accentColor)),
                  SizedBox(width: 10),
                  Text(context.l10n.assistantStarting, style: TextStyle(color: AppTheme.subTextColor, fontSize: 13)),
                ],
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              // الترحيب أولًا ثم المحادثة المحفوظة.
              itemCount: _isInitialized ? _bubbles.length + 1 : 0,
              itemBuilder: (context, index) {
                final message = index == 0
                    ? AssistantChatMessage(
                        fromUser: false,
                        text: assistantGreeting(_profile?.name ?? ''),
                        at: DateTime.now(),
                      )
                    : _bubbles[index - 1].message;
                final isUser = message.fromUser;
                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isUser ? AppTheme.primaryColor : AppTheme.cardColor,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.82,
                    ),
                    // ردود الذكاء الاصطناعي نص عادي فقط: لا Markdown ولا HTML ولا روابط تُفتح.
                    child: SelectableText(
                      message.text,
                      style: const TextStyle(color: AppTheme.textColor, fontSize: 15, height: 1.5),
                    ),
                  ),
                );
              },
            ),
          ),
          if (_isLoading)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 8.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: AppTheme.accentColor, strokeWidth: 2)),
                  SizedBox(width: 10),
                  Text(context.l10n.assistantThinking, style: TextStyle(color: AppTheme.subTextColor, fontSize: 13)),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.all(12),
            color: AppTheme.cardColor,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _promptController,
                    enabled: _isInitialized,
                    maxLines: null,
                    maxLength: 4000,
                    decoration: InputDecoration(
                      hintText: context.l10n.assistantHint,
                      hintStyle: TextStyle(color: AppTheme.subTextColor),
                      border: InputBorder.none,
                      counterText: '',
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                IconButton(
                  tooltip: context.l10n.send,
                  icon: const Icon(Icons.send_rounded, color: AppTheme.accentColor),
                  onPressed: _isInitialized && !_isLoading ? _sendMessage : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
