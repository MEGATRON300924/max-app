import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/max_api.dart';
import '../services/auth_service.dart';

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key,required this.section,this.images=const []});
  final String section;
  final List<Uint8List> images;
  @override State<WorkspaceScreen> createState()=>_WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  final _api=MaxApi();
  bool _loading=true;
  String? _error;
  List<Map<String,dynamic>> _items=[];
  List<Map<String,dynamic>> _homes=[];
  final Map<String,List<Map<String,dynamic>>> _members={};
  static const _providers=[
    {'id':'github','name':'GitHub','description':'Repositories and development workflows','path':'github'},
    {'id':'google/calendar','name':'Google Calendar','description':'Calendar and events','path':'google/calendar'},
    {'id':'youtube_music','name':'YouTube Music','description':'Music and playlists','path':'google/youtube-music'},
    {'id':'discord','name':'Discord','description':'Communities and messages','path':'discord'},
    {'id':'microsoft','name':'Microsoft','description':'Microsoft 365 services','path':'microsoft'},
    {'id':'spotify','name':'Spotify','description':'Music and listening activity','path':'spotify'},
    {'id':'x','name':'X','description':'Posts and account activity','path':'x'},
    {'id':'instagram','name':'Instagram','description':'Instagram account connection','path':'instagram'},
    {'id':'tiktok','name':'TikTok','description':'TikTok account connection','path':'tiktok'},
  ];

  @override void initState(){super.initState();_load();}
  Future<void> _load() async {
    try {
      if(widget.section=='memory') _items=await _api.memories();
      if(widget.section=='tools') _items=await _api.connectedAccounts();
      if(widget.section=='home'){
        final data=await _api.homeRequest('/api/v1/homes');
        final raw=data is List?data:(data['homes']??data['data']?['homes']??[]);
        _homes=raw is List?raw.whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList():[];
        for(final home in _homes){
          final id=(home['id']??home['homeId']??'').toString();
          if(id.isEmpty)continue;
          try{
            final members=await _api.homeRequest('/api/v1/homes/$id/members');
            final rawMembers=members is List?members:(members['members']??members['data']?['members']??[]);
            _members[id]=rawMembers is List?rawMembers.whereType<Map>().map((e)=>Map<String,dynamic>.from(e)).toList():[];
          }catch(_){_members[id]=[];}
        }
      }
    } catch(e){_error=e.toString();}
    if(mounted)setState(()=>_loading=false);
  }

  String _providerId(Map<String,dynamic> account)=>((account['provider']??account['providerId']??account['service']??account['name']??'').toString().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'),''));
  Future<void> _connect(Map<String,String> provider) async {
    try{
      final result=await _api.startConnectorConnect(provider['path']!);
      final url=(result['authorizationUrl']??result['url']??result['data']?['authorizationUrl'])?.toString()??'';
      if(!url.startsWith('https://'))throw Exception('MAX Auth did not return a valid connection URL.');
      await launchUrl(Uri.parse(url),mode:LaunchMode.externalApplication);
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }
  Future<void> _disconnect(Map<String,dynamic> account) async {
    final id=(account['id']??'').toString();if(id.isEmpty)return;
    final confirmed=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Disconnect service?'),content:Text('Remove ${account['provider']??account['name']??'this service'} from your MAX Account?'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Disconnect'))]));
    if(confirmed!=true)return;
    try{await _api.disconnectConnector(id);if(mounted){setState(()=>_loading=true);await _load();}}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }

  void _refresh(){setState(()=>_loading=true);_error=null;_load();}
  @override void dispose(){_api.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final title=switch(widget.section){'tools'=>'Tools & Connectors','home'=>'MAX Home','memory'=>'Memory','beta-tools'=>'Beta Tester Tools',_=>'Images'};
    return Scaffold(appBar:AppBar(title:Text(title),actions:[IconButton(onPressed:_refresh,tooltip:'Refresh',icon:const Icon(Icons.refresh))]),body:_loading?const Center(child:CircularProgressIndicator()):_error!=null
      ?Center(child:Padding(padding:const EdgeInsets.all(24),child:Text(_error!,textAlign:TextAlign.center)))
      :widget.section=='home'?_homeView()
      :widget.section=='tools'?_toolsView()
      :widget.section=='images'?_imageView()
      :widget.section=='beta-tools'?_betaView()
      :_memoryView());
  }

  Widget _toolsView(){
    return ListView(padding:const EdgeInsets.all(16),children:[
      const Text('Connect services to your MAX Account. Connection status is read directly from MAX Auth.',style:TextStyle(color:Colors.white54,height:1.45)),
      const SizedBox(height:14),
      ..._providers.map((provider){
        final key=provider['id']!.replaceAll(RegExp(r'[^a-z0-9]'),'');
        final linked=_items.where((a)=>_providerId(a)==key).toList();
        final isConnected=linked.isNotEmpty;
        return Container(margin:const EdgeInsets.only(bottom:9),padding:const EdgeInsets.all(14),decoration:BoxDecoration(color:const Color(0xFF151519),borderRadius:BorderRadius.circular(16),border:Border.all(color:const Color(0xFF2B2B32))),child:Row(children:[
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(provider['name']!,style:const TextStyle(fontWeight:FontWeight.w600)),const SizedBox(height:3),Text(provider['description']!,style:const TextStyle(color:Colors.white54,fontSize:12))])),
          const SizedBox(width:8),
          Column(crossAxisAlignment:CrossAxisAlignment.end,children:[
            Text(isConnected?'Connected':'Not connected',style:TextStyle(fontSize:11,color:isConnected?const Color(0xFF86EFAC):Colors.white38)),
            const SizedBox(height:7),
            OutlinedButton(onPressed:()=>isConnected?_disconnect(linked.first):_connect(provider),child:Text(isConnected?'Disconnect':'Connect')),
          ]),
        ]));
      }),
    ]);
  }

  Widget _imageView()=>widget.images.isEmpty?const Center(child:Text('No images in this conversation yet.',style:TextStyle(color:Colors.white54)))
    :GridView.builder(padding:const EdgeInsets.all(14),gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:2,crossAxisSpacing:10,mainAxisSpacing:10),itemCount:widget.images.length,itemBuilder:(c,i)=>ClipRRect(borderRadius:BorderRadius.circular(14),child:Image.memory(widget.images[i],fit:BoxFit.cover)));

  Widget _memoryView()=>_items.isEmpty?const Center(child:Text('No saved memories were returned by MAX.',style:TextStyle(color:Colors.white54)))
    :ListView.separated(padding:const EdgeInsets.all(16),itemCount:_items.length,separatorBuilder:(_,__)=>const Divider(color:Color(0xFF29292F)),itemBuilder:(c,i){
      final item=_items[i];final value=item['content']??item['value']??item['name']??'MAX memory';
      final type=item['type']??item['category']??'Memory';
      return ListTile(leading:const Icon(Icons.memory,color:Color(0xFF60A5FA)),title:Text(value.toString()),subtitle:Text(type.toString(),style:const TextStyle(color:Colors.white38)),trailing:IconButton(icon:const Icon(Icons.delete_outline,color:Colors.white54),onPressed:()=>_forgetMemory(item)));
    });

  Future<void> _forgetMemory(Map<String,dynamic> item)async{
    final id=(item['id']??'').toString();if(id.isEmpty)return;
    final confirmed=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Forget this memory?'),content:Text((item['content']??'This saved memory').toString()),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Forget'))]));
    if(confirmed!=true)return;
    try{await _api.deleteMemory(id);if(mounted){setState(()=>_loading=true);await _load();}}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
  }

  Widget _betaView(){
    if(MaxAuthService.instance.user?.betaTesterApproved!=true)return const Center(child:Padding(padding:EdgeInsets.all(24),child:Text('Beta Tester Tools are available only after your MAX beta tester application has been approved.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white54))));
    return Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Icon(Icons.science_outlined,size:48,color:Color(0xFF60A5FA)),const SizedBox(height:14),
      const Text('You have beta access',style:TextStyle(fontSize:20,fontWeight:FontWeight.w700)),
      const SizedBox(height:8),const Text('Experimental previews will appear here when they are assigned to your MAX Account.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white54,height:1.5)),
    ])));
  }

  Widget _homeView(){
    if(_homes.isEmpty)return Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
      const Icon(Icons.home_outlined,size:52,color:Color(0xFF60A5FA)),const SizedBox(height:14),
      const Text('No MAX Home found',style:TextStyle(fontSize:19,fontWeight:FontWeight.w600)),
      const SizedBox(height:8),const Text('Create a home in MAX Home to see your household and family members here.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white54,height:1.45)),
      const SizedBox(height:16),FilledButton(onPressed:()=>launchUrl(Uri.parse('https://home.max-ai.name.ng'),mode:LaunchMode.externalApplication),child:const Text('Open MAX Home')),
    ])));
    return ListView(padding:const EdgeInsets.all(16),children:_homes.map((home){
      final id=(home['id']??home['homeId']??'').toString();
      final members=_members[id]??[];
      return Container(margin:const EdgeInsets.only(bottom:14),padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:const Color(0xFF151519),borderRadius:BorderRadius.circular(18),border:Border.all(color:const Color(0xFF2B2B32))),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[const Icon(Icons.home_rounded,color:Color(0xFF60A5FA),size:26),const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text((home['name']??home['homeName']??'MAX Home').toString(),style:const TextStyle(fontSize:17,fontWeight:FontWeight.w700)),Text((home['address']??home['location']??'Your household').toString(),style:const TextStyle(color:Colors.white54,fontSize:12))]))]),
        const SizedBox(height:18),const Text('FAMILY MEMBERS',style:TextStyle(fontSize:10,letterSpacing:1.1,color:Colors.white38,fontWeight:FontWeight.w700)),
        const SizedBox(height:8),
        if(members.isEmpty)const Text('No family members were returned.',style:TextStyle(color:Colors.white54,fontSize:12))
        else ...members.map((m)=>ListTile(contentPadding:EdgeInsets.zero,dense:true,leading:const CircleAvatar(radius:15,child:Icon(Icons.person,size:16)),title:Text((m['displayName']??m['name']??m['username']??'Family member').toString()),subtitle:Text((m['role']??m['relationship']??'Member').toString(),style:const TextStyle(color:Colors.white38,fontSize:11)))),
        const SizedBox(height:8),OutlinedButton.icon(onPressed:()=>launchUrl(Uri.parse('https://home.max-ai.name.ng'),mode:LaunchMode.externalApplication),icon:const Icon(Icons.open_in_new,size:16),label:const Text('Open MAX Home')),
      ]));
    }).toList());
  }
}
