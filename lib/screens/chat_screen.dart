import 'dart:typed_data';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:uuid/uuid.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import '../widgets/chat_message_bubble.dart';
import '../widgets/chat_welcome_view.dart';
import '../services/auth_service.dart';
import '../models/chat_message.dart';
import '../services/max_api.dart';
import '../services/chat_response_service.dart';
import '../services/voice_service.dart';
import '../services/attachment_service.dart';
import '../services/preferences_service.dart';
import 'workspace_screen.dart';
import 'settings_screen.dart';

class ChatScreen extends StatefulWidget{
  const ChatScreen({super.key,required this.onSignOut});final Future<void> Function() onSignOut;
  @override State<ChatScreen> createState()=>_ChatScreenState();
}
class _ChatScreenState extends State<ChatScreen> with SingleTickerProviderStateMixin{
  final _api=MaxApi(),_input=TextEditingController(),_scroll=ScrollController(),_uuid=const Uuid();
  final _conversationSearch = TextEditingController();
  String _conversationQuery = '';
  late final ChatResponseService _responseService = ChatResponseService(api: _api);
  final _speech=SpeechToText();
  late final AnimationController _orbController;
  Timer? _welcomeTimer;
  int _welcomeIndex=0;
  bool _listening=false;
  int _taskElapsedSeconds=0;
  Timer? _taskTimer;
  final List<ChatMessage> _messages=[];final List<PlatformFile> _attachments=[];List<Map<String,dynamic>> _conversations=[];String? _conversationId;bool _loading=true,_sending=false,_betaFeatures=false,_temporaryConversation=false;String? _error;
  @override void initState(){super.initState();_orbController=AnimationController(vsync:this,duration:const Duration(seconds:9))..repeat();_welcomeTimer=Timer.periodic(const Duration(seconds:5),(_){if(mounted&&_messages.isEmpty)setState(()=>_welcomeIndex=(_welcomeIndex+1)%ChatWelcomeView.promptCount);});_initializeChat();}
  Future<void> _initializeChat() async {
    setState(() => _loading = true);
    _betaFeatures = await MaxPreferences.getBool('betaFeatures', fallback: false);

    // A temporary conversation is deleted at the next launch, so disabling
    // history does not leave a permanent cloud transcript behind.
    await _cleanupTemporaryConversations();

    final historyEnabled = await MaxPreferences.getBool(
      'conversationHistory',
      fallback: true,
    );
    if (!historyEnabled) {
      _temporaryConversation = true;
      _conversationId = null;
      _conversations = [];
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      _conversations = await _api.conversations();
      if (_conversations.isNotEmpty) {
        await _selectConversation(
          (_conversations.first['id'] ?? '').toString(),
        );
        return;
      }
    } catch (error) {
      _error = error.toString();
    }
    await _newChat();
  }

  Future<void> _refreshConversations()async{if(!(await MaxPreferences.getBool('conversationHistory',fallback:true))){_conversations=[];return;}try{_conversations=await _api.conversations();if(mounted)setState((){});}catch(_){} }
  Future<void> _selectConversation(String id)async{
    if(id.isEmpty||_sending)return;
    setState(()=>_loading=true);
    try{final data=await _api.conversation(id);final raw=data['messages']??[];_messages
      ..clear()
      ..addAll(raw is List
          ? raw.whereType<Map>().map((message) {
              final attachments = message['attachments'];
              return ChatMessage(
                (message['role'] ?? 'assistant').toString().toLowerCase(),
                (message['content'] ?? '').toString(),
                id: message['id']?.toString(),
                remoteAttachments: attachments is List
                    ? attachments
                        .whereType<Map>()
                        .map((item) => ChatAttachment.fromJson(
                              Map<String, dynamic>.from(item),
                            ))
                        .toList()
                    : const [],
              );
            })
          : []);
      if (_temporaryConversation) await _deleteCurrentTemporaryConversation();
      _conversationId=id;_temporaryConversation=false;_error=null;
    }catch(e){_error=e.toString();}
    if(mounted)setState(()=>_loading=false);
  }
  Future<List<String>> _temporaryConversationIds() async {
    final raw = await MaxPreferences.getString(
      'temporaryConversationIds',
      fallback: '',
    );
    return raw
        .split('|')
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
  }

  Future<void> _saveTemporaryConversationIds(List<String> ids) async {
    await MaxPreferences.set('temporaryConversationIds', ids.join('|'));
  }

  Future<void> _trackTemporaryConversation(String id) async {
    final ids = await _temporaryConversationIds();
    if (!ids.contains(id)) ids.add(id);
    await _saveTemporaryConversationIds(ids);
  }

  Future<void> _untrackTemporaryConversation(String id) async {
    final ids = await _temporaryConversationIds();
    ids.remove(id);
    await _saveTemporaryConversationIds(ids);
  }

  Future<void> _cleanupTemporaryConversations() async {
    final ids = await _temporaryConversationIds();
    final pending = <String>[];
    for (final id in ids) {
      try {
        await _api.deleteConversation(id);
      } catch (_) {
        // Keep failed cleanup IDs for the next launch or sign-out attempt.
        pending.add(id);
      }
    }
    await _saveTemporaryConversationIds(pending);
  }

  Future<void> _deleteCurrentTemporaryConversation() async {
    final id = _conversationId;
    if (id == null || id.isEmpty || !_temporaryConversation) return;
    try {
      await _api.deleteConversation(id);
      await _untrackTemporaryConversation(id);
    } catch (error) {
      // The pending ID remains persisted and will be retried on the next launch.
      if (mounted) setState(() => _error = 'Temporary chat cleanup is pending: $error');
    }
    _conversationId = null;
    _temporaryConversation = false;
  }

  Future<void> _newChat() async {
    if (_sending) return;
    setState(() => _loading = true);

    if (_temporaryConversation) {
      await _deleteCurrentTemporaryConversation();
    }

    final historyEnabled = await MaxPreferences.getBool(
      'conversationHistory',
      fallback: true,
    );
    _messages.clear();
    _attachments.clear();
    _error = null;
    _conversationId = null;
    _temporaryConversation = !historyEnabled;

    if (!historyEnabled) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    try {
      final result = await _api.createConversation();
      _conversationId = result['id']?.toString();
      if (_conversationId == null || _conversationId!.isEmpty) {
        throw Exception('MAX did not return a conversation ID.');
      }
      await _refreshConversations();
    } catch (error) {
      _error = error.toString();
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _handleSettingsReturned() async {
    final betaEnabled =
        await MaxPreferences.getBool('betaFeatures', fallback: false);
    final historyEnabled =
        await MaxPreferences.getBool('conversationHistory', fallback: true);
    if (!mounted) return;
    setState(() => _betaFeatures = betaEnabled);

    if (historyEnabled && _temporaryConversation) {
      if (_conversationId != null) {
        await _untrackTemporaryConversation(_conversationId!);
      }
      _temporaryConversation = false;
      await _refreshConversations();
      if (mounted) setState(() {});
    } else if (!historyEnabled && !_temporaryConversation) {
      await _newChat();
    }
  }

  Future<void> _signOut() async {
    if (_temporaryConversation) {
      await _deleteCurrentTemporaryConversation();
    }
    await _cleanupTemporaryConversations();
    await widget.onSignOut();
  }

  Future<void> _renameConversation(Map<String,dynamic> conversation) async {
    final id = (conversation['id'] ?? '').toString();
    if (id.isEmpty) return;
    final controller = TextEditingController(
      text: (conversation['title'] ?? 'New chat').toString(),
    );
    final title = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rename conversation'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 100,
          decoration: const InputDecoration(labelText: 'Conversation name'),
          onSubmitted: (value) => Navigator.pop(dialogContext, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (title == null || title.isEmpty || !mounted) return;
    try {
      await _api.renameConversation(id, title);
      await _refreshConversations();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _deleteConversation(Map<String,dynamic> conversation) async {
    final id = (conversation['id'] ?? '').toString();
    if (id.isEmpty) return;
    final title = (conversation['title'] ?? 'this conversation').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete conversation?'),
        content: Text('Delete "$title" from your MAX Account history? This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFB91C1C)),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final wasCurrent = id == _conversationId;
    try {
      await _api.deleteConversation(id);
      await _refreshConversations();
      if (wasCurrent) {
        _messages.clear();
        _conversationId = null;
        await _newChat();
      } else if (mounted) {
        setState(() {});
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _exportConversation() async {
    if (_messages.isEmpty) return;
    final matches = _conversations
        .where((item) => item['id']?.toString() == _conversationId)
        .map((item) => item['title']?.toString() ?? 'MAX AI conversation')
        .toList();
    final title = matches.isEmpty ? 'MAX AI conversation' : matches.first;
    final content = _messages.map((message) {
      final role = message.isUser ? 'You' : 'MAX AI';
      final attachmentNames = [
        ...message.attachments.map((file) => file.name),
        ...message.remoteAttachments.map((file) => file.name),
      ];
      final attachmentLine = attachmentNames.isEmpty
          ? ''
          : '\nAttachments: ${attachmentNames.join(', ')}';
      return '$role\n${message.text}$attachmentLine';
    }).join('\n\n');
    try {
      await Share.share(content, subject: title);
    } catch (error) {
      if (mounted) {
        setState(() => _error = 'Could not export this conversation: $error');
      }
    }
  }

  Future<void> _toggleVoiceInput()async{
    if(!(await MaxPreferences.getBool('voiceInput',fallback:true))){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Voice input is disabled in MAX settings.')));return;}
    if(_listening){await _speech.stop();if(mounted)setState(()=>_listening=false);return;}
    final available=await _speech.initialize(onError:(error){if(mounted)setState(()=>_listening=false);},onStatus:(status){if(status=='done'||status=='notListening'){if(mounted)setState(()=>_listening=false);}});
    if(!available){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Speech recognition is unavailable on this device.')));return;}
    if(mounted)setState(()=>_listening=true);
    final language=await MaxPreferences.getString('voiceLanguage',fallback:'auto');
    await _speech.listen(localeId:language=='auto'?null:language,onResult:(result){if(!mounted)return;setState(()=>_input.value=TextEditingValue(text:result.recognizedWords,selection:TextSelection.collapsed(offset:result.recognizedWords.length)));});
  }
  Future<void> _pickFiles()async{
    try{final picked=await MaxAttachmentService.pick();if(!mounted||picked.isEmpty)return;setState(()=>_attachments.addAll(picked));}
    catch(e){if(mounted)setState(()=>_error=e.toString());}
  }
  Future<void> _send() async {
    final typed = _input.text.trim();
    if ((typed.isEmpty && _attachments.isEmpty) || _sending) return;

    final saveHistory =
        await MaxPreferences.getBool('conversationHistory', fallback: true);
    if (!saveHistory && !_temporaryConversation) {
      // Do not append new messages to a previously saved conversation after
      // the user turns history off.
      _conversationId = null;
      _messages.clear();
      _attachments.clear();
      _temporaryConversation = true;
    } else if (saveHistory && _temporaryConversation) {
      // Turning history back on promotes the current temporary session.
      if (_conversationId != null) {
        await _untrackTemporaryConversation(_conversationId!);
      }
      _temporaryConversation = false;
      await _refreshConversations();
    }

    if (_conversationId == null) {
      try {
        final created = await _api.createConversation();
        _conversationId = created['id']?.toString();
        if (_conversationId == null || _conversationId!.isEmpty) {
          throw Exception('MAX did not return a conversation ID.');
        }
        if (!saveHistory) {
          _temporaryConversation = true;
          await _trackTemporaryConversation(_conversationId!);
        } else {
          await _refreshConversations();
        }
      } catch (error) {
        if (mounted) setState(() => _error = error.toString());
        return;
      }
    }

    final conversationId = _conversationId!;

    await MaxVoiceService.instance.stop();
    final selectedAttachments = List<PlatformFile>.from(_attachments);
    final prompt = typed.isEmpty ? 'Please review the attached file(s).' : typed;
    final history = _messages
        .where((message) => message.text.trim().isNotEmpty)
        .toList()
        .reversed
        .take(8)
        .toList()
        .reversed
        .map((message) => {
              'role': message.role,
              'content': message.text.length > 2500
                  ? message.text.substring(0, 2500)
                  : message.text,
            })
        .toList();

    final uploadedAttachmentIds = <String>[];
    var attachmentsLinked = false;
    final userMessageId = _uuid.v4();
    final assistantMessageId = _uuid.v4();
    final showDuration = RegExp(
      r'\b(create|generate|build|code|debug|fix|search|crawl|check|turn off|turn on|rename|convert|export|research)\b',
      caseSensitive: false,
    ).hasMatch(prompt);
    final answer = ChatMessage(
      'assistant',
      '',
      id: assistantMessageId,
      showDuration: showDuration,
    );

    setState(() {
      _messages.add(ChatMessage(
        'user',
        prompt,
        id: userMessageId,
        attachments: selectedAttachments,
      ));
      _messages.add(answer);
      _attachments.clear();
      _input.clear();
      _sending = true;
      _error = null;
      _taskElapsedSeconds = 0;
    });

    _taskTimer?.cancel();
    _taskTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _sending) setState(() => _taskElapsedSeconds++);
    });
    _toBottom();

    try {
      final response = await _responseService.send(
        conversationId: conversationId,
        prompt: prompt,
        attachments: selectedAttachments,
        history: history,
        persistAttachments: saveHistory,
        onTextUpdate: (text) {
          answer.text = text;
          if (mounted) setState(() {});
          _toBottom();
        },
        onMetadata: (metadata) {
          final confirmations = metadata['confirmations'];
          if (confirmations is List) {
            answer.confirmations = confirmations
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList();
          }
          final connections = metadata['connections'];
          if (connections is List) {
            answer.connectionRequests = connections
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList();
          }
          if (mounted) setState(() {});
        },
      );

      uploadedAttachmentIds.addAll(response.attachmentIds);
      answer
        ..text = response.text
        ..artifactBytes = response.artifactBytes
        ..artifactMime = response.artifactMime
        ..artifactName = response.artifactName
        ..confirmations = response.confirmations
        ..connectionRequests = response.connectionRequests;

      if (answer.text.trim().isEmpty && !answer.hasArtifact) {
        throw Exception('MAX returned an empty response.');
      }

      if (saveHistory && response.provider != 'max-orchestrator') {
        final savedUser = selectedAttachments.isEmpty
            ? prompt
            : '$prompt\n[Attachments: ${selectedAttachments.map((file) => file.name).join(', ')}]';
        await _api.recordMessages(conversationId, [
          {
            'id': userMessageId,
            'role': 'user',
            'content': savedUser,
            'provider': response.provider,
            if (response.attachmentIds.isNotEmpty)
              'attachmentIds': response.attachmentIds,
          },
          {
            'id': assistantMessageId,
            'role': 'assistant',
            'content': answer.text,
            'provider': response.provider,
          },
        ]);
        attachmentsLinked = response.attachmentIds.isNotEmpty;
        await _refreshConversations();
      }

      if (mounted) setState(() {});
      if ((await MaxPreferences.getBool('voiceResponses', fallback: false)) &&
          answer.text.trim().isNotEmpty) {
        final voice =
            await MaxPreferences.getString('voiceName', fallback: 'voice2');
        unawaited(
          MaxVoiceService.instance
              .speak(answer.text, voice: voice)
              .catchError((_) {}),
        );
      }
    } catch (error) {
      if (!attachmentsLinked) {
        for (final attachmentId in uploadedAttachmentIds) {
        try {
          await _api.deleteImageAttachment(conversationId, attachmentId);
        } catch (_) {
          // Preserve the original send error; temporary sessions are cleaned up later.
          }
        }
      }
      if (mounted) {
        setState(() {
          _error = error.toString();
          answer.text = 'I couldn’t complete that request. Please try again.';
          _attachments.addAll(selectedAttachments);
        });
      }
    } finally {
      answer.elapsedSeconds = _taskElapsedSeconds;
      _taskTimer?.cancel();
      _taskTimer = null;
      if (mounted) setState(() => _sending = false);
    }
  }
  Future<void> _openConnection(Map<String,dynamic> request)async{
    final raw=request['authorizationUrl']?.toString()??'';
    final uri=Uri.tryParse(raw);
    if(uri==null||!uri.hasScheme){
      if(mounted)setState(()=>_error='MAX Auth did not return a valid connection link.');
      return;
    }
    try{
      final opened=await launchUrl(uri,mode:LaunchMode.externalApplication);
      if(!opened&&mounted)setState(()=>_error='MAX could not open the MAX Auth connection page.');
    }catch(e){
      if(mounted)setState(()=>_error='MAX could not open the connection page. ${e.toString().replaceFirst('Exception: ','')}');
    }
  }
  Future<void> _verifyConnectionAndContinue(
    ChatMessage message,
    Map<String, dynamic> request,
  ) async {
    final opened = await launchUrl(
      Uri.parse('https://chat.max-ai.name.ng'),
      mode: LaunchMode.externalApplication,
    );
    if (!mounted) return;
    setState(() {
      _error = opened
          ? 'Finish connecting this service in MAX Chat. Native connector verification is not enabled for this OAuth client yet.'
          : 'Could not open MAX Chat to finish this connection.';
    });
  }

  Future<void> _runConfirmation(ChatMessage message,Map<String,dynamic> action)async{
    final id=action['id']?.toString()??'';
    if(id.isEmpty)return;
    setState(()=>_error=null);
    try{
      final result=await _api.executeConfirmedAction(id);
      final saved=result['message'];
      final content=saved is Map?saved['content']:null;
      message.text=_responseService.normalizeReply(content);
      message.confirmations.removeWhere((item)=>item['id']?.toString()==id);
      if(message.text.isEmpty)message.text='MAX completed the confirmed action and returned no additional message.';
      if(mounted)setState((){});
      _toBottom();
    }catch(e){
      if(mounted)setState(()=>_error='MAX could not complete the confirmed action. ${e.toString().replaceFirst('Exception: ','')}');
    }
  }
  Future<void> _cancelConfirmation(ChatMessage message,Map<String,dynamic> action)async{
    final id=action['id']?.toString()??'';
    if(id.isEmpty)return;
    try{
      await _api.cancelConfirmation(id);
      message.confirmations.removeWhere((item)=>item['id']?.toString()==id);
      if(mounted)setState((){});
    }catch(e){
      if(mounted)setState(()=>_error='MAX could not cancel that action. ${e.toString().replaceFirst('Exception: ','')}');
    }
  }
  void _toBottom()=>WidgetsBinding.instance.addPostFrameCallback((_){if(_scroll.hasClients)_scroll.animateTo(_scroll.position.maxScrollExtent,duration:const Duration(milliseconds:180),curve:Curves.easeOut);});
  @override void dispose(){_welcomeTimer?.cancel();_taskTimer?.cancel();_orbController.dispose();_api.dispose();_input.dispose();_scroll.dispose();_conversationSearch.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final user=MaxAuthService.instance.user;
    return Scaffold(
      appBar:AppBar(leading:Builder(builder:(c)=>IconButton(onPressed:()=>Scaffold.of(c).openDrawer(),icon:const Icon(Icons.menu))),centerTitle:true,
        title:Row(mainAxisSize:MainAxisSize.min,children:[_animatedOrb(25),const SizedBox(width:8),const Text('MAX AI',style:TextStyle(fontWeight:FontWeight.w700,fontSize:16))]),
        actions:[IconButton(onPressed:_newChat,tooltip:'New chat',icon:const Icon(Icons.add_comment_outlined))]),
      drawer:Drawer(backgroundColor:const Color(0xFF101014),child:SafeArea(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Padding(padding:const EdgeInsets.fromLTRB(20,22,20,18),child:Row(children:[const CircleAvatar(backgroundColor:Color(0xFF2563EB),child:Icon(Icons.auto_awesome)),const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('MAX AI',style:TextStyle(fontWeight:FontWeight.bold)),Text(user?.name??'MAX Account',style:const TextStyle(color:Colors.white60,fontSize:12),overflow:TextOverflow.ellipsis)]))])),
        const Divider(color:Color(0xFF29292F)),_nav(context,Icons.add,'New chat',_newChat),

        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          child: Row(
            children: [
              const Expanded(
                child: Text(
                  'YOUR CHATS',
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.2,
                    color: Colors.white38,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Export current conversation',
                visualDensity: VisualDensity.compact,
                onPressed: _messages.isEmpty ? null : _exportConversation,
                icon: const Icon(Icons.ios_share, size: 17),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: TextField(
            controller: _conversationSearch,
            onChanged: (value) => setState(
              () => _conversationQuery = value.trim().toLowerCase(),
            ),
            decoration: InputDecoration(
              hintText: 'Search conversations',
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _conversationQuery.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _conversationSearch.clear();
                        setState(() => _conversationQuery = '');
                      },
                      icon: const Icon(Icons.close, size: 17),
                    ),
              isDense: true,
              filled: true,
              fillColor: const Color(0xFF1A1A20),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Expanded(
          child: Builder(
            builder: (context) {
              final filtered = _conversations.where((item) {
                final title =
                    (item['title'] ?? 'New chat').toString().toLowerCase();
                return title.contains(_conversationQuery);
              }).toList();
              if (filtered.isEmpty) {
                return const Center(
                  child: Text(
                    'No conversations found',
                    style: TextStyle(color: Colors.white38, fontSize: 12),
                  ),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.only(top: 6),
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final item = filtered[index];
                  final id = (item['id'] ?? '').toString();
                  return ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.chat_bubble_outline,
                      size: 18,
                      color: Colors.white54,
                    ),
                    title: Text(
                      (item['title'] ?? 'New chat').toString(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                    selected: id == _conversationId,
                    onTap: () {
                      Navigator.pop(context);
                      _selectConversation(id);
                    },
                    trailing: PopupMenuButton<String>(
                      icon: const Icon(Icons.more_horiz, size: 18),
                      onSelected: (action) {
                        if (action == 'rename') _renameConversation(item);
                        if (action == 'delete') _deleteConversation(item);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'rename', child: Text('Rename')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
        const Padding(padding:EdgeInsets.fromLTRB(20,18,20,8),child:Text('WORKSPACE',style:TextStyle(fontSize:10,letterSpacing:1.2,color:Colors.white38,fontWeight:FontWeight.w700))),
        _nav(context,Icons.extension_outlined,'Tools & Connectors',()=>_workspace(context,'tools')),
        _nav(context,Icons.home_outlined,'MAX Home',()=>_workspace(context,'home')),
        _nav(context,Icons.memory_outlined,'Memory',()=>_workspace(context,'memory')),
        _nav(context,Icons.image_outlined,'Images',()=>_workspace(context,'images')),
        if(user?.betaTesterApproved==true&&_betaFeatures)_nav(context,Icons.science_outlined,'Beta Tester Tools',()=>_workspace(context,'beta-tools')),
        const Spacer(),_nav(context,Icons.tune,'Settings',(){Navigator.pop(context);Navigator.push(context,MaterialPageRoute(builder:(_)=>const SettingsScreen())).then((_)=>_handleSettingsReturned());}),
        _nav(context,Icons.logout,'Sign out',()async{Navigator.pop(context);await _signOut();}),const SizedBox(height:12),
      ]))),
      body:Column(children:[
        Expanded(child:_loading?const Center(child:CircularProgressIndicator()):_messages.isEmpty
          ?_welcomeView()
          :ListView.builder(controller:_scroll,padding:const EdgeInsets.fromLTRB(16,18,16,24),itemCount:_messages.length,itemBuilder:(c,i)=>_bubble(_messages[i]))),
        if(_error!=null)Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:5),child:Text(_error!,style:const TextStyle(color:Color(0xFFFCA5A5),fontSize:12))),
        if(_attachments.isNotEmpty)Padding(padding:const EdgeInsets.fromLTRB(14,6,14,0),child:Wrap(spacing:6,runSpacing:4,children:_attachments.map((f)=>InputChip(label:Text(f.name,overflow:TextOverflow.ellipsis),onDeleted:_sending?null:()=>setState(()=>_attachments.remove(f)))).toList())),
        SafeArea(top:false,child:Padding(padding:const EdgeInsets.fromLTRB(12,8,12,12),child:Container(decoration:BoxDecoration(color:const Color(0xFF17171B),borderRadius:BorderRadius.circular(24),border:Border.all(color:const Color(0xFF303038))),child:Row(crossAxisAlignment:CrossAxisAlignment.end,children:[
          IconButton(onPressed:_sending?null:_pickFiles,tooltip:'Attach files',icon:const Icon(Icons.attach_file,color:Colors.white70)),Expanded(child:TextField(controller:_input,minLines:1,maxLines:6,textCapitalization:TextCapitalization.sentences,onSubmitted:(_)=>_send(),decoration:const InputDecoration(hintText:'Message MAX…',filled:false,border:InputBorder.none))),
          IconButton(onPressed:_sending?null:_toggleVoiceInput,tooltip:_listening?'Stop voice input':'Voice input',icon:Icon(_listening?Icons.mic:Icons.mic_none,color:_listening?const Color(0xFF60A5FA):Colors.white70)),
          Padding(padding:const EdgeInsets.all(7),child:IconButton.filled(onPressed:_sending||_loading?null:_send,icon:Icon(_sending?Icons.hourglass_top:Icons.arrow_upward),style:IconButton.styleFrom(backgroundColor:const Color(0xFF2563EB))))
        ])))),
        const Padding(padding:EdgeInsets.only(bottom:8),child:Text('MAX can make mistakes. Check important information.',style:TextStyle(color:Colors.white30,fontSize:10))),
      ]),
    );
  }
  Widget _welcomeView() => ChatWelcomeView(
        animation: _orbController,
        promptIndex: _welcomeIndex,
        onPromptSelected: _setPrompt,
      );

  void _setPrompt(String prompt) {
    _input.value = TextEditingValue(
      text: prompt,
      selection: TextSelection.collapsed(offset: prompt.length),
    );
  }

  Widget _bubble(ChatMessage message) {
    final isCurrentTask = !message.isUser &&
        _sending &&
        _messages.isNotEmpty &&
        message.id == _messages.last.id;
    return ChatMessageBubble(
      message: message,
      isCurrentTask: isCurrentTask,
      isSending: _sending,
      typingIndicator: _typingIndicator(),
      onOpenConnection: _openConnection,
      onVerifyConnection: _verifyConnectionAndContinue,
      onDismissConnection: (item, request) {
        setState(() => item.connectionRequests.remove(request));
      },
      onRunConfirmation: _runConfirmation,
      onCancelConfirmation: _cancelConfirmation,
    );
  }

  Widget _animatedOrb(double size)=>AnimatedBuilder(animation:_orbController,builder:(context,child)=>Transform.rotate(angle:_orbController.value*6.283185307,child:Container(width:size,height:size,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const RadialGradient(colors:[Color(0xFF60A5FA),Color(0xFF2563EB),Color(0xFF111827)]),boxShadow:[BoxShadow(color:const Color(0xFF3B82F6).withOpacity(.42),blurRadius:size,spreadRadius:size*.08)]),child:Icon(Icons.auto_awesome_rounded,size:size*.48,color:Colors.white))));
  String _elapsedLabel(){final minutes=(_taskElapsedSeconds~/60).toString().padLeft(2,'0');final seconds=(_taskElapsedSeconds%60).toString().padLeft(2,'0');return '$minutes:$seconds';}
  Widget _typingIndicator()=>Row(mainAxisSize:MainAxisSize.min,children:[_animatedOrb(28),const SizedBox(width:10),Text('MAX is working · ${_elapsedLabel()}',style:const TextStyle(color:Colors.white54,fontSize:12))]);
  Widget _nav(BuildContext c,IconData icon,String label,VoidCallback action)=>ListTile(dense:true,leading:Icon(icon,size:20,color:Colors.white70),title:Text(label,style:const TextStyle(fontSize:14)),onTap:action);
  void _workspace(BuildContext c,String section){
    final images=<Uint8List>[];
    final imageUrls=<String>[];
    for(final message in _messages){
      for(final file in message.attachments){
        final ext=(file.extension??file.name.split('.').last).toLowerCase();
        if(['jpg','jpeg','png','webp'].contains(ext)&&file.bytes!=null)images.add(file.bytes!);
      }
      for(final file in message.remoteAttachments){
        if(file.isImage&&file.url.isNotEmpty)imageUrls.add(file.url);
      }
      if(message.artifactBytes!=null&&(message.artifactMime??'').startsWith('image/'))images.add(message.artifactBytes!);
    }
    Navigator.pop(c);
    Navigator.push(c,MaterialPageRoute(builder:(_)=>WorkspaceScreen(section:section,images:images,imageUrls:imageUrls)));
  }
}
