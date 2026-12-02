import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../config/app_config.dart';
import '../models/meetup.dart';
import '../services/buddy_repository.dart';
import '../services/notification_service.dart';
import '../services/supabase_service.dart';
import '../theme/app_theme.dart';

class MeetupChatSheet extends StatefulWidget {
  final Meetup meetup;

  const MeetupChatSheet({super.key, required this.meetup});

  static Future<void> show(BuildContext context, Meetup meetup) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MeetupChatSheet(meetup: meetup),
    );
  }

  @override
  State<MeetupChatSheet> createState() => _MeetupChatSheetState();
}

class _MeetupChatSheetState extends State<MeetupChatSheet> {
  final _msgController = TextEditingController();
  final _scrollController = ScrollController();
  List<Map<String, dynamic>> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  Timer? _heartbeatTimer;
  WebSocket? _ws;

  static const _quickReplies = [
    "I've arrived at the meeting point",
    'Running 5 mins late',
    'What are you wearing?',
    "I'm near the entrance",
  ];

  bool get _isChatActive =>
      widget.meetup.status == MeetupStatus.confirmed ||
      widget.meetup.status == MeetupStatus.inProgress;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _connectRealtime();
  }

  @override
  void dispose() {
    _heartbeatTimer?.cancel();
    _ws?.close();
    _msgController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _connectRealtime() async {
    if (kIsWeb) {
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 2), (_) => _loadMessages());
      return;
    }
    try {
      final host = Uri.parse(AppConfig.supabaseUrl).host;
      final wsUrl = 'wss://$host/realtime/v1/websocket?apikey=${AppConfig.supabaseAnonKey}&vsn=1.0.0';
      _ws = await WebSocket.connect(wsUrl);
      final topic = 'realtime:public:meetup_messages';
      _ws!.add(jsonEncode({
        'topic': topic,
        'event': 'phx_join',
        'payload': {
          'config': {
            'postgres_changes': [
              {
                'event': 'INSERT',
                'schema': 'public',
                'table': 'meetup_messages',
                'filter': 'meetup_id=eq.${widget.meetup.id}',
              }
            ]
          }
        },
        'ref': '1',
      }));
      _heartbeatTimer = Timer.periodic(const Duration(seconds: 25), (_) {
        _ws?.add(jsonEncode({'topic': 'phoenix', 'event': 'heartbeat', 'payload': {}, 'ref': '0'}));
      });
      _ws!.listen((data) {
        if (!mounted) return;
        try {
          final decoded = jsonDecode(data.toString()) as Map<String, dynamic>;
          if (decoded['event'] == 'postgres_changes') {
            final record = decoded['payload']?['data']?['record'] as Map<String, dynamic>?;
            if (record != null && !_messages.any((m) => m['id'] == record['id'])) {
              setState(() => _messages.add(record));
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (_scrollController.hasClients) {
                  _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
                }
              });
            }
          }
        } catch (_) {}
      });
    } catch (e) {
      debugPrint('[MeetupChatSheet] Realtime connection error: $e');
    }
  }

  Future<void> _loadMessages() async {
    final msgs = await SupabaseService.instance.fetchMeetupMessages(widget.meetup.id);
    final currentUserId = BuddyRepository.instance.currentUser?.id;
    if (currentUserId != null) {
      SupabaseService.instance.markMeetupMessagesAsRead(widget.meetup.id, currentUserId);
    }
    if (!mounted) return;
    final hadCount = _messages.length;
    setState(() {
      _messages = msgs;
      _isLoading = false;
    });
    if (msgs.length > hadCount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    }
  }

  Future<void> _send([String? overrideText]) async {
    final text = (overrideText ?? _msgController.text).trim();
    if (text.isEmpty || _isSending || !_isChatActive) return;

    final user = BuddyRepository.instance.currentUser;
    if (user == null) return;

    if (overrideText == null) _msgController.clear();
    setState(() => _isSending = true);

    await SupabaseService.instance.sendMeetupMessage(
      meetupId: widget.meetup.id,
      senderId: user.id,
      senderName: user.fullName,
      message: text,
    );

    final recipientId = user.id == widget.meetup.clientId
        ? widget.meetup.buddyId
        : widget.meetup.clientId;
    NotificationService.instance.send(
      recipientId: recipientId,
      senderId: user.id,
      senderName: user.fullName,
      meetupId: widget.meetup.id,
      title: 'New Message from ${user.fullName}',
      message: text,
      type: 'meetup_chat',
      currentUserId: user.id,
    );

    if (mounted) {
      setState(() => _isSending = false);
      await _loadMessages();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = BuddyRepository.instance.currentUser?.id;
    final otherName = currentUserId == widget.meetup.clientId
        ? widget.meetup.buddyName
        : widget.meetup.clientName;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.72,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: AppTheme.cardBorderSubtle)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.chat_bubble_rounded, color: AppTheme.primary, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Chat with $otherName',
                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          _isChatActive ? 'Active for this meetup' : 'Read-only (meetup ${_isChatActive ? "active" : widget.meetup.status.name})',
                          style: const TextStyle(fontSize: 11.5, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Messages
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _messages.isEmpty
                      ? const Center(
                          child: Text(
                            'No messages yet. Say hi or use a quick reply below!',
                            style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.all(16),
                          itemCount: _messages.length,
                          itemBuilder: (context, idx) {
                            final m = _messages[idx];
                            final isMe = m['sender_id'] == currentUserId;
                            final rawTime = DateTime.tryParse(m['created_at']?.toString() ?? '');
                            String timeLabel = '';
                            if (rawTime != null) {
                              final ist = rawTime.isUtc
                                  ? rawTime.add(const Duration(hours: 5, minutes: 30))
                                  : rawTime.toLocal();
                              timeLabel = '${ist.hour.toString().padLeft(2, '0')}:${ist.minute.toString().padLeft(2, '0')}';
                            }

                            return Align(
                              alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.72),
                                decoration: BoxDecoration(
                                  color: isMe ? AppTheme.primary : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Column(
                                  crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      m['message']?.toString() ?? '',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: isMe ? Colors.white : const Color(0xFF0F172A),
                                      ),
                                    ),
                                    if (timeLabel.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        timeLabel,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: isMe ? Colors.white70 : AppTheme.textMuted,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),

            // Quick Replies & Input (or Locked banner)
            if (_isChatActive) ...[
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  itemCount: _quickReplies.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final reply = _quickReplies[idx];
                    return ActionChip(
                      label: Text(reply, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                      onPressed: () => _send(reply),
                      backgroundColor: const Color(0xFFF8FAFC),
                      side: BorderSide(color: AppTheme.cardBorder),
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: AppTheme.cardBorderSubtle)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _msgController,
                        textCapitalization: TextCapitalization.sentences,
                        onSubmitted: (_) => _send(),
                        decoration: InputDecoration(
                          hintText: 'Type a message...',
                          hintStyle: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    CircleAvatar(
                      backgroundColor: AppTheme.primary,
                      child: IconButton(
                        icon: _isSending
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                        onPressed: _isSending ? null : () => _send(),
                      ),
                    ),
                  ],
                ),
              ),
            ] else
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                color: const Color(0xFFF8FAFC),
                child: const Text(
                  'Chat is closed for this meetup.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.textSecondary),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
