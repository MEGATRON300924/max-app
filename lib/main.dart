import 'package:flutter/material.dart';
import 'screens/max_shell.dart';
import 'widgets/max_orb.dart';
import 'services/auth_service.dart';
import 'services/preferences_service.dart';

void main(){WidgetsFlutterBinding.ensureInitialized();runApp(const MaxAiApp());}

class MaxAiApp extends StatelessWidget{
  const MaxAiApp({super.key});
  @override Widget build(BuildContext context)=>ValueListenableBuilder<bool>(
    valueListenable:MaxUiPreferences.compact,
    builder:(context,compact,_)=>ValueListenableBuilder<bool>(
      valueListenable:MaxUiPreferences.reduceMotion,
      builder:(context,reduceMotion,_)=>MaterialApp(
        title:'Max AI',debugShowCheckedModeBanner:false,
        theme:ThemeData(fontFamily:'Inter',brightness:Brightness.dark,scaffoldBackgroundColor:const Color(0xFF000000),
          visualDensity:compact?VisualDensity.compact:VisualDensity.standard,
          colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF3B82F6),brightness:Brightness.dark,surface:const Color(0xFF0A0A0A)),
          useMaterial3:true,appBarTheme:const AppBarTheme(backgroundColor:Color(0xFF000000),surfaceTintColor:Colors.transparent,elevation:0),
          inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:const Color(0xFF0A0A0A),border:OutlineInputBorder(borderRadius:BorderRadius.circular(22),borderSide:BorderSide.none))),
        builder:(context,child)=>MediaQuery(data:MediaQuery.of(context).copyWith(disableAnimations:reduceMotion),child:child??const SizedBox.shrink()),
        home:const MaxRoot(),
      ),
    ),
  );
}


/// Opens straight into MAX (guest chat when signed out). There is no
/// sign-in wall: Log in / Sign up live under the composer.
class MaxRoot extends StatefulWidget{const MaxRoot({super.key});@override State<MaxRoot> createState()=>_MaxRootState();}
class _MaxRootState extends State<MaxRoot>{
  bool _ready=false;
  @override void initState(){super.initState();_init();}
  Future<void> _init()async{
    try{await MaxAuthService.instance.initialize();}catch(_){/* continue as guest */}
    try{await MaxUiPreferences.load();}catch(_){}
    if(mounted)setState(()=>_ready=true);
  }
  @override Widget build(BuildContext context){
    if(!_ready)return const Scaffold(backgroundColor:Colors.black,body:Center(child:MaxOrb(size:96)));
    return const MaxShell();
  }
}
