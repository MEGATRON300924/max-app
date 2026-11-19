import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/preferences_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override State<SettingsScreen> createState()=>_SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _responses=false,_input=true,_history=true,_beta=false,_reduceMotion=false,_loading=true;
  String _voice='voice2',_language='auto',_density='comfortable';

  @override void initState(){super.initState();_load();}
  Future<void> _load()async{
    _responses=await MaxPreferences.getBool('voiceResponses',fallback:false);
    _input=await MaxPreferences.getBool('voiceInput',fallback:true);
    _history=await MaxPreferences.getBool('conversationHistory',fallback:true);
    _beta=await MaxPreferences.getBool('betaFeatures',fallback:false);
    _reduceMotion=await MaxPreferences.getBool('reduceMotion',fallback:false);
    _voice=await MaxPreferences.getString('voiceName',fallback:'voice2');
    _language=await MaxPreferences.getString('voiceLanguage',fallback:'auto');
    _density=await MaxPreferences.getString('density',fallback:'comfortable');
    await MaxUiPreferences.load();
    if(mounted)setState(()=>_loading=false);
  }
  Future<void> _save(String key,Object value)async{
    if(key=='density'&&value is String){await MaxUiPreferences.setDensity(value);return;}
    if(key=='reduceMotion'&&value is bool){await MaxUiPreferences.setReduceMotion(value);return;}
    await MaxPreferences.set(key,value);
  }
  Widget _section(String title,String subtitle,List<Widget> children)=>Container(
    margin:const EdgeInsets.only(bottom:16),padding:const EdgeInsets.all(16),
    decoration:BoxDecoration(color:const Color(0xFF141418),borderRadius:BorderRadius.circular(18),border:Border.all(color:const Color(0xFF29292F))),
    child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(title,style:const TextStyle(fontSize:15,fontWeight:FontWeight.w700)),
      const SizedBox(height:4),Text(subtitle,style:const TextStyle(color:Colors.white54,fontSize:12,height:1.4)),
      const SizedBox(height:10),...children,
    ]),
  );

  @override Widget build(BuildContext context){
    final user=MaxAuthService.instance.user;
    return Scaffold(appBar:AppBar(title:const Text('Settings')),body:_loading?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(16),children:[
      _section('Account','Your MAX identity is managed by MAX Auth.',[
        ListTile(contentPadding:EdgeInsets.zero,leading:const CircleAvatar(backgroundColor:Color(0xFF2563EB),child:Icon(Icons.person_outline)),title:Text(user?.name??'MAX Account'),subtitle:Text(user?.email??'Signed in with MAX Auth',style:const TextStyle(color:Colors.white54)),),
      ]),
      _section('Personalisation','Choose how MAX keeps context between your conversations.',[
        SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Conversation history'),subtitle:const Text('Save chats to your MAX Account'),value:_history,onChanged:(v){setState(()=>_history=v);_save('conversationHistory',v);}),
        if(user?.betaTesterApproved==true)SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Show beta features'),subtitle:const Text('Show experimental workspace tools'),value:_beta,onChanged:(v){setState(()=>_beta=v);_save('betaFeatures',v);}),
      ]),
      _section('Appearance','MAX Chat uses its dark interface on Android.',[
        const ListTile(contentPadding:EdgeInsets.zero,title:Text('Theme'),subtitle:Text('Dark',style:TextStyle(color:Colors.white54)),trailing:Icon(Icons.dark_mode_outlined,color:Colors.white54)),
        DropdownButtonFormField<String>(value:_density,decoration:const InputDecoration(labelText:'Layout density'),items:const [DropdownMenuItem(value:'comfortable',child:Text('Comfortable')),DropdownMenuItem(value:'compact',child:Text('Compact'))],onChanged:(v){if(v==null)return;setState(()=>_density=v);_save('density',v);}),
        SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Reduce motion'),subtitle:const Text('Preference for fewer interface animations'),value:_reduceMotion,onChanged:(v){setState(()=>_reduceMotion=v);_save('reduceMotion',v);}),
      ]),
      _section('Voice','Configure how MAX listens and responds.',[
        SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Speak MAX responses'),subtitle:const Text('Automatically play completed responses with ElevenLabs'),value:_responses,onChanged:(v){setState(()=>_responses=v);_save('voiceResponses',v);}),
        SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Voice input'),subtitle:const Text('Allow speech-to-text input from your microphone'),value:_input,onChanged:(v){setState(()=>_input=v);_save('voiceInput',v);}),
        const SizedBox(height:6),const Text('MAX voice',style:TextStyle(color:Colors.white60,fontSize:12,fontWeight:FontWeight.w600)),
        RadioListTile<String>(contentPadding:EdgeInsets.zero,title:const Text('Voice 1'),value:'voice1',groupValue:_voice,onChanged:(v){if(v==null)return;setState(()=>_voice=v);_save('voiceName',v);}),
        RadioListTile<String>(contentPadding:EdgeInsets.zero,title:const Text('Voice 2'),value:'voice2',groupValue:_voice,onChanged:(v){if(v==null)return;setState(()=>_voice=v);_save('voiceName',v);}),
        DropdownButtonFormField<String>(value:_language,decoration:const InputDecoration(labelText:'Voice input language'),items:const [DropdownMenuItem(value:'auto',child:Text('Automatic')),DropdownMenuItem(value:'en-US',child:Text('English (US)')),DropdownMenuItem(value:'en-GB',child:Text('English (UK)'))],onChanged:(v){if(v==null)return;setState(()=>_language=v);_save('voiceLanguage',v);}),
      ]),
      _section('Notifications','Push notification delivery is not enabled in this Android build yet.',[
        const ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.notifications_none,color:Colors.white54),title:Text('Notification delivery'),subtitle:Text('Notification preferences will be available when MAX push notifications are connected.',style:TextStyle(color:Colors.white54,fontSize:12))),
      ]),
      const Padding(padding:EdgeInsets.symmetric(vertical:8),child:Text('Your MAX Account, connected services and saved memories remain managed by their existing MAX services.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white30,fontSize:11,height:1.4))),
    ]));
  }
}
