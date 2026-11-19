import 'dart:convert';
import 'dart:typed_data';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:file_picker/file_picker.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:uuid/uuid.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/auth_service.dart';
import '../models/chat_message.dart';
import '../services/max_api.dart';
import '../services/voice_service.dart';
import '../services/attachment_service.dart';
import '../services/preferences_service.dart';
import 'workspace_screen.dart';
import 'settings_screen.dart';
import 'artifact_screen.dart';

class ChatScreen extends StatefulWidget{
  const ChatScreen({super.key,required this.onSignOut});final Future<void> Function() onSignOut;
  @override State<ChatScreen> createState()=>_ChatScreenState();
}
class _ChatScreenState extends State<ChatScreen> with SingleTickerProviderStateMixin{
  final _api=MaxApi(),_input=TextEditingController(),_scroll=ScrollController(),_uuid=const Uuid();
  final _speech=SpeechToText();
  late final AnimationController _orbController;
  Timer? _welcomeTimer;
  int _welcomeIndex=0;
  bool _listening=false;
  int _taskElapsedSeconds=0;
  Timer? _taskTimer;
  final List<ChatMessage> _messages=[];final List<PlatformFile> _attachments=[];List<Map<String,dynamic>> _conversations=[];String? _conversationId;bool _loading=true,_sending=false,_betaFeatures=false;String? _error;
  @override void initState(){super.initState();_orbController=AnimationController(vsync:this,duration:const Duration(seconds:9))..repeat();_welcomeTimer=Timer.periodic(const Duration(seconds:5),(_){if(mounted&&_messages.isEmpty)setState(()=>_welcomeIndex=(_welcomeIndex+1)%6);});_initializeChat();}
  static const _welcomePrompts=[['surf the web','Search the web and help me find useful, up-to-date information about '],['manage your smart home','Help me manage my smart home. '],['code','Help me write, understand, or debug code. '],['learn something new','Teach me something new in a clear, step-by-step way. '],['bring your ideas to life','Help me turn an idea into a practical plan. '],['Play a song','Play a song ']];
  void _useWelcomePrompt(){final value=_welcomePrompts[_welcomeIndex][1];_input.value=TextEditingValue(text:value,selection:TextSelection.collapsed(offset:value.length));}
  Future<void> _initializeChat()async{
    setState(()=>_loading=true);
    _betaFeatures=await MaxPreferences.getBool('betaFeatures',fallback:false);
    if(!(await MaxPreferences.getBool('conversationHistory',fallback:true))){_conversationId=_uuid.v4();_conversations=[];if(mounted)setState(()=>_loading=false);return;}
    try{_conversations=await _api.conversations();if(_conversations.isNotEmpty){await _selectConversation((_conversations.first['id']??'').toString());return;}}
    catch(e){_error=e.toString();}
    await _newChat();
  }
  Future<void> _refreshConversations()async{if(!(await MaxPreferences.getBool('conversationHistory',fallback:true))){_conversations=[];return;}try{_conversations=await _api.conversations();if(mounted)setState((){});}catch(_){} }
  Future<void> _selectConversation(String id)async{
    if(id.isEmpty||_sending)return;
    setState(()=>_loading=true);
    try{final data=await _api.conversation(id);final raw=data['messages']??[];_messages
      ..clear()
      ..addAll(raw is List?raw.whereType<Map>().map((m)=>ChatMessage((m['role']??'assistant').toString(),(m['content']??'').toString(),id:m['id']?.toString())):[]);
      _conversationId=id;_error=null;
    }catch(e){_error=e.toString();}
    if(mounted)setState(()=>_loading=false);
  }
  Future<void> _newChat()async{
    if(_sending)return;setState(()=>_loading=true);
    if(!(await MaxPreferences.getBool('conversationHistory',fallback:true))){_conversationId=_uuid.v4();_messages.clear();_attachments.clear();_conversations=[];if(mounted)setState(()=>_loading=false);return;}
    try{final result=await _api.createConversation();_conversationId=result['id']?.toString();_messages.clear();_error=null;if(_conversationId==null)throw Exception('MAX did not return a conversation ID.');await _refreshConversations();}
    catch(e){_error=e.toString();}if(mounted)setState(()=>_loading=false);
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
  Future<void> _send()async{
    final typed=_input.text.trim();
    if((typed.isEmpty&&_attachments.isEmpty)||_sending)return;
    final saveHistory=await MaxPreferences.getBool('conversationHistory',fallback:true);
    if(saveHistory&&!_conversations.any((item)=>item['id']?.toString()==_conversationId)){
      try{final created=await _api.createConversation();_conversationId=created['id']?.toString();await _refreshConversations();}
      catch(e){if(mounted)setState(()=>_error=e.toString());return;}
    }
    final id=_conversationId;if(id==null)return;
    await MaxVoiceService.instance.stop();
    final selected=List<PlatformFile>.from(_attachments);
    final text=typed.isEmpty?'Please review the attached file(s).':typed;
    final history=_messages.where((m)=>m.text.trim().isNotEmpty).toList().reversed.take(8).toList().reversed
      .map((m)=>{'role':m.role,'content':m.text.length>2500?m.text.substring(0,2500):m.text}).toList();
    final userId=_uuid.v4(),assistantId=_uuid.v4();
    final showDuration=RegExp(r'\b(create|generate|build|code|debug|fix|search|crawl|check|turn off|turn on|rename|convert|export|research)\b',caseSensitive:false).hasMatch(text);
    final answer=ChatMessage('assistant','',id:assistantId,showDuration:showDuration);
    setState((){_messages.add(ChatMessage('user',text,id:userId,attachments:selected));_messages.add(answer);_attachments.clear();_input.clear();_sending=true;_error=null;_taskElapsedSeconds=0;});
    _taskTimer?.cancel();
    _taskTimer=Timer.periodic(const Duration(seconds:1),(_){if(mounted&&_sending)setState(()=>_taskElapsedSeconds++);});
    _toBottom();
    try{
      final prepared=selected.isEmpty?null:await MaxAttachmentService.prepare(selected);
      final combinedPrompt=prepared!=null&&prepared.fileContext.isNotEmpty?'$text\n\n[Attached files supplied by the user]\n${prepared.fileContext}':text;
      final prompt=combinedPrompt.substring(0,combinedPrompt.length>10000?10000:combinedPrompt.length);
      Map<String,dynamic> result;
      String provider='botpress';
      if(_isImageGenerationRequest(text)){
        result=await _api.generateImage(text);provider='image-generator';
        final encoded=result['base64']?.toString()??'';
        if(encoded.isEmpty)throw Exception('MAX returned no image data.');
        answer.artifactBytes=base64Decode(encoded);answer.artifactMime=(result['mime']??'image/png').toString();answer.artifactName=(result['filename']??'max-generated-image.png').toString();
        answer.text="Here's the image I created for you.";
      }else if(_isFileGenerationRequest(text)){
        result=await _api.generateFile(text);provider='file-generator';
        final encoded=result['base64']?.toString()??'';
        if(encoded.isEmpty)throw Exception('MAX returned no downloadable file data.');
        answer.artifactBytes=base64Decode(encoded);answer.artifactMime=(result['mime']??'application/octet-stream').toString();answer.artifactName=(result['filename']??'max-generated-file').toString();
        answer.text="I've created **${answer.artifactName}**. Preview or save it below.";
      }else if(prepared!=null&&prepared.images.isNotEmpty){
        result=await _api.visionReply(text,prepared.images,prepared.fileContext,history:history);provider='groq-vision';
        answer.text=_normalizeReply(result['reply']??result['message']??result['output']);
      }else{
        // Use the authenticated MAX backend orchestrator for ordinary conversation,
        // MAX Home, GitHub, YouTube, and connected-service tool execution.
        provider='max-orchestrator';
        final streamed=<String>[];
        await for(final delta in _api.sendMessage(id,prompt,onCompleted:(metadata){
          final raw=metadata['confirmations'];
          if(raw is List){
            answer.confirmations=raw.whereType<Map>().map((item)=>Map<String,dynamic>.from(item)).toList();
            final links=metadata['connections'];
            if(links is List){
              answer.connectionRequests=links.whereType<Map>().map((item)=>Map<String,dynamic>.from(item)).toList();
            }
            if(mounted)setState((){});
          }
        })){
          streamed.add(delta);
          answer.text=streamed.join();
          if(mounted)setState((){});
          _toBottom();
        }
        result={'provider':provider};
      }
      if(answer.text.trim().isEmpty)throw Exception('MAX returned an empty response.');
      // The backend stream persists its own messages and tool metadata.
      if(saveHistory&&provider!='max-orchestrator'){
        final savedUser=selected.isEmpty?text:'$text\n[Attachments: ${selected.map((f)=>f.name).join(', ')}]';
        await _api.recordMessages(id,[
          {'id':userId,'role':'user','content':savedUser,'provider':provider},
          {'id':assistantId,'role':'assistant','content':answer.text,'provider':result['provider']??provider},
        ]);
        await _refreshConversations();
      }
      if(mounted)setState((){});
      if((await MaxPreferences.getBool('voiceResponses',fallback:false))&&answer.text.trim().isNotEmpty){
        final voice=await MaxPreferences.getString('voiceName',fallback:'voice2');
        unawaited(MaxVoiceService.instance.speak(answer.text,voice:voice).catchError((_){}));
      }
    }catch(e){if(mounted)setState((){_error=e.toString();answer.text='I couldn’t complete that request. Please try again.';_attachments.addAll(selected);});}
    finally{answer.elapsedSeconds=_taskElapsedSeconds;_taskTimer?.cancel();_taskTimer=null;if(mounted)setState(()=>_sending=false);}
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
  Future<void> _verifyConnectionAndContinue(ChatMessage message,Map<String,dynamic> request)async{
    final provider=(request['provider']??'').toString().toLowerCase();
    try{
      final accounts=await _api.connectedAccounts();
      final linked=accounts.any((account){
        final name=(account['provider']??account['providerId']??account['name']??'').toString().toLowerCase();
        final status=(account['status']??'').toString().toLowerCase();
        return name.contains(provider)&&account['connected']!=false&&status!='disconnected'&&status!='revoked';
      });
      if(!linked){
        if(mounted)setState(()=>_error='I can’t see ${provider.toUpperCase()} connected to MAX Auth yet. Finish authorization, then check again.');
        return;
      }
      final index=_messages.indexOf(message);
      final originalPrompt=index>0?_messages[index-1].text:'';
      message.connectionRequests.removeWhere((item)=>item['provider']==request['provider']);
      if(mounted)setState(()=>_error=null);
      if(originalPrompt.trim().isNotEmpty){
        _input.value=TextEditingValue(text:originalPrompt,selection:TextSelection.collapsed(offset:originalPrompt.length));
        await _send();
      }else if(mounted){setState((){});}
    }catch(e){
      if(mounted)setState(()=>_error='MAX could not verify the connection yet. ${e.toString().replaceFirst('Exception: ','')}');
    }
  }
  Widget _connectionCard(ChatMessage message,Map<String,dynamic> request){
    final provider=(request['provider']??'service').toString();
    final label=provider=='github'?'GitHub':provider;
    return Container(
      margin:const EdgeInsets.only(top:10),
      padding:const EdgeInsets.all(12),
      decoration:BoxDecoration(color:const Color(0xFF17171B),borderRadius:BorderRadius.circular(14),border:Border.all(color:const Color(0xFF3B82F6).withOpacity(.35))),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Connect $label to MAX AI',style:const TextStyle(fontWeight:FontWeight.w700,fontSize:14)),
        const SizedBox(height:6),
        Text('To complete your request, connect your $label account through MAX Auth.',style:const TextStyle(color:Colors.white70,fontSize:12,height:1.4)),
        const SizedBox(height:10),
        Row(children:[
          Expanded(child:FilledButton(onPressed:()=>_openConnection(request),style:FilledButton.styleFrom(backgroundColor:const Color(0xFF2563EB)),child:const Text('Yes, connect'))),
          const SizedBox(width:7),
          Expanded(child:OutlinedButton(onPressed:()=>setState(()=>message.connectionRequests.remove(request)),child:const Text('No'))),
        ]),
        TextButton(onPressed:()=>_verifyConnectionAndContinue(message,request),child:const Text('I’ve connected — continue')),
      ])
    );
  }
  Future<void> _runConfirmation(ChatMessage message,Map<String,dynamic> action)async{
    final id=action['id']?.toString()??'';
    if(id.isEmpty)return;
    setState(()=>_error=null);
    try{
      final result=await _api.executeConfirmedAction(id);
      final saved=result['message'];
      final content=saved is Map?saved['content']:null;
      message.text=_normalizeReply(content);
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
  String? _youtubeVideoId(String text){
    final match=RegExp(r'(?:youtube\.com/watch\?v=|youtu\.be/|youtube\.com/shorts/)([A-Za-z0-9_-]{11})').firstMatch(text);
    return match?.group(1);
  }
  Widget? _youtubePreviewCard(String text){
    final id=_youtubeVideoId(text);
    if(id==null)return null;
    final titleMatch=RegExp(r'\[([^\]]+)\]\((?:https?://)?(?:www\.)?(?:youtube\.com/watch\?v=|youtu\.be/|youtube\.com/shorts/)[A-Za-z0-9_-]{11}[^)]*\)').firstMatch(text);
    final title=titleMatch?.group(1)??'Watch on YouTube';
    final url=Uri.parse('https://www.youtube.com/watch?v=$id');
    return InkWell(
      onTap:()=>launchUrl(url,mode:LaunchMode.externalApplication),
      borderRadius:BorderRadius.circular(12),
      child:Container(
        margin:const EdgeInsets.only(top:10),
        padding:const EdgeInsets.all(9),
        decoration:BoxDecoration(color:const Color(0xFF17171B),borderRadius:BorderRadius.circular(12),border:Border.all(color:Colors.white12)),
        child:Row(children:[
          ClipRRect(borderRadius:BorderRadius.circular(8),child:Image.network('https://img.youtube.com/vi/$id/hqdefault.jpg',width:116,height:66,fit:BoxFit.cover,errorBuilder:(_,__,___)=>Container(width:116,height:66,color:Colors.white10,child:const Icon(Icons.play_circle_outline,color:Colors.white54)))),
          const SizedBox(width:10),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(title,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w600)),
            const SizedBox(height:4),
            const Text('YouTube · Open video',style:TextStyle(color:Colors.white54,fontSize:10))
          ])),
          const Icon(Icons.play_circle_outline,color:Color(0xFF93C5FD),size:26)
        ])
      )
    );
  }
  Widget _confirmationCard(ChatMessage message,Map<String,dynamic> action){
    final summary=(action['confirmationSummary']??'Allow MAX to perform this action?').toString();
    return Container(
      margin:const EdgeInsets.only(top:10),
      padding:const EdgeInsets.all(12),
      decoration:BoxDecoration(color:const Color(0xFF17171B),borderRadius:BorderRadius.circular(14),border:Border.all(color:const Color(0xFF3B82F6).withOpacity(.35))),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Row(children:[Icon(Icons.verified_user_outlined,size:17,color:Color(0xFF93C5FD)),SizedBox(width:8),Text('Confirmation required',style:TextStyle(fontWeight:FontWeight.w700,fontSize:13))]),
        const SizedBox(height:7),
        Text(summary,style:const TextStyle(fontSize:13,height:1.4)),
        const SizedBox(height:10),
        Row(children:[
          Expanded(child:FilledButton(onPressed:_sending?null:()=>_runConfirmation(message,action),style:FilledButton.styleFrom(backgroundColor:const Color(0xFF2563EB)),child:const Text('Confirm & run'))),
          const SizedBox(width:8),
          TextButton(onPressed:_sending?null:()=>_cancelConfirmation(message,action),child:const Text('Cancel')),
        ])
      ])
    );
  }
  String _normalizeReply(dynamic value,[int depth=0]){
    if(value==null||depth>5)return '';
    if(value is String)return value.trim();
    if(value is List)return value.map((e)=>_normalizeReply(e,depth+1)).where((e)=>e.isNotEmpty).join('\n\n');
    if(value is Map){for(final key in ['text','markdown','content','message','output','value','payload','messages','items']){if(value[key]!=null){final text=_normalizeReply(value[key],depth+1);if(text.isNotEmpty)return text;}}}
    return '';
  }
  void _toBottom()=>WidgetsBinding.instance.addPostFrameCallback((_){if(_scroll.hasClients)_scroll.animateTo(_scroll.position.maxScrollExtent,duration:const Duration(milliseconds:180),curve:Curves.easeOut);});
  @override void dispose(){_welcomeTimer?.cancel();_taskTimer?.cancel();_orbController.dispose();_api.dispose();_input.dispose();_scroll.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final user=MaxAuthService.instance.user;
    return Scaffold(
      appBar:AppBar(leading:Builder(builder:(c)=>IconButton(onPressed:()=>Scaffold.of(c).openDrawer(),icon:const Icon(Icons.menu))),centerTitle:true,
        title:Row(mainAxisSize:MainAxisSize.min,children:[_animatedOrb(25),const SizedBox(width:8),const Text('MAX AI',style:TextStyle(fontWeight:FontWeight.w700,fontSize:16))]),
        actions:[IconButton(onPressed:_newChat,tooltip:'New chat',icon:const Icon(Icons.add_comment_outlined))]),
      drawer:Drawer(backgroundColor:const Color(0xFF101014),child:SafeArea(child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Padding(padding:const EdgeInsets.fromLTRB(20,22,20,18),child:Row(children:[const CircleAvatar(backgroundColor:Color(0xFF2563EB),child:Icon(Icons.auto_awesome)),const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('MAX AI',style:TextStyle(fontWeight:FontWeight.bold)),Text(user?.name??'MAX Account',style:const TextStyle(color:Colors.white60,fontSize:12),overflow:TextOverflow.ellipsis)]))])),
        const Divider(color:Color(0xFF29292F)),_nav(context,Icons.add,'New chat',_newChat),
        const Padding(padding:EdgeInsets.fromLTRB(20,18,20,8),child:Text('YOUR CHATS',style:TextStyle(fontSize:10,letterSpacing:1.2,color:Colors.white38,fontWeight:FontWeight.w700))),
        ..._conversations.take(12).map((chat)=>ListTile(dense:true,leading:const Icon(Icons.chat_bubble_outline,size:18,color:Colors.white54),title:Text((chat['title']??'New chat').toString(),maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:13)),selected:chat['id']?.toString()==_conversationId,onTap:(){Navigator.pop(context);_selectConversation((chat['id']??'').toString());})),
        const Padding(padding:EdgeInsets.fromLTRB(20,18,20,8),child:Text('WORKSPACE',style:TextStyle(fontSize:10,letterSpacing:1.2,color:Colors.white38,fontWeight:FontWeight.w700))),
        _nav(context,Icons.extension_outlined,'Tools & Connectors',()=>_workspace(context,'tools')),
        _nav(context,Icons.home_outlined,'MAX Home',()=>_workspace(context,'home')),
        _nav(context,Icons.memory_outlined,'Memory',()=>_workspace(context,'memory')),
        _nav(context,Icons.image_outlined,'Images',()=>_workspace(context,'images')),
        if(user?.betaTesterApproved==true&&_betaFeatures)_nav(context,Icons.science_outlined,'Beta Tester Tools',()=>_workspace(context,'beta-tools')),
        const Spacer(),_nav(context,Icons.tune,'Settings',(){Navigator.pop(context);Navigator.push(context,MaterialPageRoute(builder:(_)=>const SettingsScreen())).then((_)async{final enabled=await MaxPreferences.getBool('betaFeatures',fallback:false);if(mounted)setState(()=>_betaFeatures=enabled);});}),
        _nav(context,Icons.logout,'Sign out',()async{Navigator.pop(context);await widget.onSignOut();}),const SizedBox(height:12),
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
  Widget _welcomeView(){
    final prompt=_welcomePrompts[_welcomeIndex];
    return LayoutBuilder(builder:(context,box)=>SingleChildScrollView(child:ConstrainedBox(
      constraints:BoxConstraints(minHeight:box.maxHeight),
      child:Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
        AnimatedBuilder(animation:_orbController,builder:(context,child){
          final angle=_orbController.value*6.283185;
          return SizedBox(width:108,height:108,child:Stack(alignment:Alignment.center,children:[
            Transform.rotate(angle:angle,child:Container(width:108,height:108,decoration:BoxDecoration(shape:BoxShape.circle,border:Border.all(color:const Color(0xFF60A5FA).withOpacity(.3))))),
            Transform.rotate(angle:-angle,child:Container(width:88,height:88,decoration:BoxDecoration(shape:BoxShape.circle,border:Border.all(color:const Color(0xFF22D3EE).withOpacity(.25))))),
            Container(width:68,height:68,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const RadialGradient(colors:[Color(0xFF60A5FA),Color(0xFF2563EB),Color(0xFF111827)]),boxShadow:[BoxShadow(color:const Color(0xFF3B82F6).withOpacity(.45),blurRadius:28)]),child:const Icon(Icons.auto_awesome,size:30)),
          ]));
        }),
        const SizedBox(height:22),
        const Text('The MAX AI Ecosystem',style:TextStyle(fontSize:13,fontWeight:FontWeight.w700)),
        const SizedBox(height:12),
        const Text('MAX AI is here to help you',style:TextStyle(fontSize:25,fontWeight:FontWeight.w600,letterSpacing:-.7),textAlign:TextAlign.center),
        const SizedBox(height:18),
        Material(color:const Color(0xFF17171D),borderRadius:BorderRadius.circular(28),child:InkWell(onTap:_useWelcomePrompt,borderRadius:BorderRadius.circular(28),child:Padding(padding:const EdgeInsets.symmetric(horizontal:18,vertical:12),child:Row(mainAxisSize:MainAxisSize.min,children:[
          const Icon(Icons.language,size:17,color:Color(0xFF93C5FD)),const SizedBox(width:9),
          AnimatedSwitcher(duration:const Duration(milliseconds:260),child:Text(prompt[0],key:ValueKey(prompt[0]),style:const TextStyle(fontSize:13,color:Color(0xFFE4E4E7)))),
          const SizedBox(width:8),const Icon(Icons.arrow_forward,size:14,color:Colors.white38),
        ])))),
        const SizedBox(height:24),
        const Text('Or start with something',style:TextStyle(fontSize:12,color:Colors.white38)),
        const SizedBox(height:12),
        Wrap(alignment:WrapAlignment.center,spacing:9,runSpacing:9,children:[
          _welcomeCard(Icons.search,'Research','Find current answers','Search the web and help me research a topic.'),
          _welcomeCard(Icons.code,'Build','Create or debug code','Help me build something with code.'),
          _welcomeCard(Icons.school_outlined,'Learn','Understand something new','Teach me something new, step by step.'),
          _welcomeCard(Icons.auto_awesome,'Create','Bring an idea to life','Help me develop an idea into a practical plan.'),
        ]),
      ]))),
    )));
  }
  Widget _welcomeCard(IconData icon,String title,String subtitle,String prompt){
    return SizedBox(
      width:(MediaQuery.sizeOf(context).width-68)/2,
      child:Material(
        color:const Color(0xFF121216),
        borderRadius:BorderRadius.circular(14),
        child:InkWell(
          onTap:(){_input.value=TextEditingValue(text:prompt,selection:TextSelection.collapsed(offset:prompt.length));},
          borderRadius:BorderRadius.circular(14),
          child:Padding(
            padding:const EdgeInsets.all(12),
            child:Row(children:[
              Icon(icon,size:19,color:const Color(0xFF93C5FD)),
              const SizedBox(width:9),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
                Text(title,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w600)),
                const SizedBox(height:3),
                Text(subtitle,maxLines:1,overflow:TextOverflow.ellipsis,style:const TextStyle(fontSize:10,color:Color(0xFF737373))),
              ])),
            ])),
        ),
      ),
    );
  }
  Widget _bubble(ChatMessage m){
    final isUser=m.role=='user';
    final isCurrentTask=!isUser&&_sending&&_messages.isNotEmpty&&m.id==_messages.last.id;
    return TweenAnimationBuilder<double>(tween:Tween(begin:0.0,end:1.0),duration:const Duration(milliseconds:260),curve:Curves.easeOutCubic,builder:(context,value,child)=>Opacity(opacity:value,child:Transform.translate(offset:Offset(0,10*(1-value)),child:child)),child:Align(alignment:isUser?Alignment.centerRight:Alignment.centerLeft,child:Container(
      constraints:BoxConstraints(maxWidth:MediaQuery.sizeOf(context).width*.88),
      margin:const EdgeInsets.only(bottom:18),padding:EdgeInsets.symmetric(horizontal:isUser?15:2,vertical:isUser?11:2),
      decoration:BoxDecoration(color:isUser?const Color(0xFF20232B):Colors.transparent,borderRadius:BorderRadius.circular(18)),
      child:isUser?Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[Text(m.text,style:const TextStyle(fontSize:15,height:1.45)),if(m.attachments.isNotEmpty)Padding(padding:const EdgeInsets.only(top:8),child:Wrap(spacing:7,runSpacing:7,children:m.attachments.map((file){final ext=(file.extension??'').toLowerCase();final isImage=['jpg','jpeg','png','webp'].contains(ext);return isImage&&file.bytes!=null?ClipRRect(borderRadius:BorderRadius.circular(10),child:Image.memory(file.bytes!,width:132,height:104,fit:BoxFit.cover)):Chip(visualDensity:VisualDensity.compact,label:Text(file.name,style:const TextStyle(fontSize:10)),avatar:Icon(ext=='pdf'?Icons.picture_as_pdf:Icons.attach_file,size:13));}).toList()))]):Column(crossAxisAlignment:CrossAxisAlignment.start,children:[if(m.text.isEmpty&&isCurrentTask)_typingIndicator() else if(m.text.isNotEmpty)MarkdownBody(data:m.text,selectable:true,styleSheet:MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(p:const TextStyle(fontSize:15,height:1.55,color:Color(0xFFE5E7EB)),codeblockDecoration:BoxDecoration(color:const Color(0xFF17171B),borderRadius:BorderRadius.circular(12)))),if(isCurrentTask&&m.text.isNotEmpty)Padding(padding:const EdgeInsets.only(top:8),child:_typingIndicator()),if(m.showDuration&&m.elapsedSeconds!=null)Padding(padding:const EdgeInsets.only(top:6),child:Text('Worked for ${(m.elapsedSeconds!~/60).toString().padLeft(2,'0')}:${(m.elapsedSeconds!%60).toString().padLeft(2,'0')}',style:const TextStyle(color:Colors.white38,fontSize:10))),if(_youtubePreviewCard(m.text)!=null)_youtubePreviewCard(m.text)!,if(m.artifactBytes!=null)_artifactCard(m),...m.confirmations.map((action)=>_confirmationCard(m,action)),...m.connectionRequests.map((request)=>_connectionCard(m,request))]),
    )));
  }
  bool _isImageGenerationRequest(String value)=>RegExp(r'\b(generate|create|make|draw|design|illustrate|render)\b',caseSensitive:false).hasMatch(value)&&RegExp(r'\b(image|picture|photo|illustration|artwork|wallpaper|logo|poster|thumbnail|visual)\b',caseSensitive:false).hasMatch(value);
  bool _isFileGenerationRequest(String value)=>RegExp(r'\b(create|make|generate|build|package|export|write)\b',caseSensitive:false).hasMatch(value)&&RegExp(r'\b(file|files|pdf|docx|word document|xlsx|excel|spreadsheet|csv|html file|json file|text file)\b',caseSensitive:false).hasMatch(value);
  Widget _artifactCard(ChatMessage message){
    final image=(message.artifactMime??'').startsWith('image/');
    return Container(margin:const EdgeInsets.only(top:10),padding:const EdgeInsets.all(10),decoration:BoxDecoration(color:const Color(0xFF17171B),borderRadius:BorderRadius.circular(14),border:Border.all(color:const Color(0xFF303038))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      if(image)ClipRRect(borderRadius:BorderRadius.circular(9),child:Image.memory(message.artifactBytes!,width:260,fit:BoxFit.contain)),
      if(!image)Row(children:[Icon((message.artifactMime??'').contains('pdf')?Icons.picture_as_pdf:Icons.insert_drive_file,color:const Color(0xFF60A5FA)),const SizedBox(width:9),Expanded(child:Text(message.artifactName??'MAX file',style:const TextStyle(fontWeight:FontWeight.w600)))]),
      const SizedBox(height:8),Row(children:[
        Expanded(child:OutlinedButton.icon(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ArtifactScreen(bytes:message.artifactBytes!,mime:message.artifactMime??'application/octet-stream',filename:message.artifactName??'max-file'))),icon:const Icon(Icons.visibility_outlined,size:16),label:const Text('Preview'))),
        const SizedBox(width:8),IconButton(onPressed:()=>Navigator.push(context,MaterialPageRoute(builder:(_)=>ArtifactScreen(bytes:message.artifactBytes!,mime:message.artifactMime??'application/octet-stream',filename:message.artifactName??'max-file'))),tooltip:'Save or share',icon:const Icon(Icons.download_rounded)),
      ]),
    ]));
  }
  Widget _animatedOrb(double size)=>AnimatedBuilder(animation:_orbController,builder:(context,child)=>Transform.rotate(angle:_orbController.value*6.283185307,child:Container(width:size,height:size,decoration:BoxDecoration(shape:BoxShape.circle,gradient:const RadialGradient(colors:[Color(0xFF60A5FA),Color(0xFF2563EB),Color(0xFF111827)]),boxShadow:[BoxShadow(color:const Color(0xFF3B82F6).withOpacity(.42),blurRadius:size,spreadRadius:size*.08)]),child:Icon(Icons.auto_awesome_rounded,size:size*.48,color:Colors.white))));
  String _elapsedLabel(){final minutes=(_taskElapsedSeconds~/60).toString().padLeft(2,'0');final seconds=(_taskElapsedSeconds%60).toString().padLeft(2,'0');return '$minutes:$seconds';}
  Widget _typingIndicator()=>Row(mainAxisSize:MainAxisSize.min,children:[_animatedOrb(28),const SizedBox(width:10),Text('MAX is working · ${_elapsedLabel()}',style:const TextStyle(color:Colors.white54,fontSize:12))]);
  Widget _nav(BuildContext c,IconData icon,String label,VoidCallback action)=>ListTile(dense:true,leading:Icon(icon,size:20,color:Colors.white70),title:Text(label,style:const TextStyle(fontSize:14)),onTap:action);
  void _workspace(BuildContext c,String section){final images=<Uint8List>[];for(final message in _messages){for(final file in message.attachments){final ext=(file.extension??'').toLowerCase();if(['jpg','jpeg','png','webp'].contains(ext)&&file.bytes!=null)images.add(file.bytes!);}if(message.artifactBytes!=null&&(message.artifactMime??'').startsWith('image/'))images.add(message.artifactBytes!);}Navigator.pop(c);Navigator.push(c,MaterialPageRoute(builder:(_)=>WorkspaceScreen(section:section,images:images)));}
}
