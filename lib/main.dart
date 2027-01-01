import 'dart:async';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';
import 'screens/chat_screen.dart';
import 'screens/max_shell.dart';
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
        theme:ThemeData(brightness:Brightness.dark,scaffoldBackgroundColor:const Color(0xFF09090B),
          visualDensity:compact?VisualDensity.compact:VisualDensity.standard,
          colorScheme:ColorScheme.fromSeed(seedColor:const Color(0xFF3B82F6),brightness:Brightness.dark,surface:const Color(0xFF111114)),
          useMaterial3:true,appBarTheme:const AppBarTheme(backgroundColor:Color(0xFF09090B),surfaceTintColor:Colors.transparent,elevation:0),
          inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:const Color(0xFF17171B),border:OutlineInputBorder(borderRadius:BorderRadius.circular(22),borderSide:BorderSide.none))),
        builder:(context,child)=>MediaQuery(data:MediaQuery.of(context).copyWith(disableAnimations:reduceMotion),child:child??const SizedBox.shrink()),
        home:const AuthGate(),
      ),
    ),
  );
}

class AuthGate extends StatefulWidget{const AuthGate({super.key});@override State<AuthGate> createState()=>_AuthGateState();}
class _AuthGateState extends State<AuthGate> with SingleTickerProviderStateMixin{
  bool _loading=true,_busy=false,_introFinished=false,_introStarted=false;int _introStage=0;String? _error;
  late final AnimationController _orbController;
  final AudioPlayer _introPlayer=AudioPlayer();
  late final VideoPlayerController _orbVideo;
  bool _orbVideoReady=false;
  Timer? _secondLineTimer;
  @override
  void initState() {
    super.initState();
    _orbController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    );
    _orbVideo = VideoPlayerController.asset('assets/max-orb.webm');
    _init();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncOrbMotion();
  }

  void _syncOrbMotion() {
    if (MaxAuthService.instance.isSignedIn ||
        MediaQuery.of(context).disableAnimations) {
      _orbController.stop();
    } else if (!_orbController.isAnimating) {
      _orbController.repeat();
    }
  }

  Future<void> _init() async {
    try {
      await MaxAuthService.instance.initialize();
      await MaxUiPreferences.load();
    } catch (error) {
      _error = error.toString();
    }
    if (!mounted) return;
    setState(() => _loading = false);
    _syncOrbMotion();
    if (!MaxAuthService.instance.isSignedIn) {
      unawaited(_loadOrb());
      await _playIntroduction();
    }
  }

  Future<void> _loadOrb() async {
    try {
      if (!_orbVideo.value.isInitialized) {
        await _orbVideo.initialize();
      }
      await _orbVideo.setLooping(true);
      await _orbVideo.setVolume(0);
      if (!mounted) return;
      setState(() => _orbVideoReady = true);
      if (MaxAuthService.instance.isSignedIn ||
          MediaQuery.of(context).disableAnimations) {
        if (_orbVideo.value.isPlaying) await _orbVideo.pause();
      } else if (!_orbVideo.value.isPlaying) {
        await _orbVideo.play();
      }
    } catch (error) {
      debugPrint('MAX Orb animation unavailable: $error');
    }
  }
  Future<void> _playIntroduction()async{
    if(_introStarted||!mounted)return;
    _introStarted=true;
    try{
      await _introPlayer.setAsset('assets/max-intro.mp3');
      if(!mounted)return;
      setState(()=>_introStage=1);
      _secondLineTimer=Timer(const Duration(milliseconds:1550),(){if(mounted)setState(()=>_introStage=2);});
      await _introPlayer.play();
      if(!mounted)return;
      setState(()=>_introFinished=true);
    }catch(e){
      if(!mounted)return;
      _secondLineTimer=Timer(const Duration(milliseconds:1450),(){if(mounted)setState(()=>_introStage=2);});
      await Future<void>.delayed(const Duration(seconds:4));
      if(mounted)setState(()=>_introFinished=true);
      debugPrint('MAX introduction audio failed: $e');
    }
  }
  Future<void> _signIn() async {
    setState(() => _busy = true);
    try {
      await MaxAuthService.instance.signIn();
      await MaxUiPreferences.load();
      _secondLineTimer?.cancel();
      await _introPlayer.stop();
      if (_orbVideo.value.isInitialized) await _orbVideo.pause();
      _orbController.stop();
      if (mounted) setState(() => _error = null);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    await MaxAuthService.instance.signOut();
    await MaxUiPreferences.load();
    if (!mounted) return;
    setState(() => _error = null);
    _syncOrbMotion();
    unawaited(_loadOrb());
    await _playIntroduction();
  }
  Widget _orb(){
    return SizedBox(
      width:184,
      height:184,
      child:Stack(
        alignment:Alignment.center,
        children:[
          AnimatedBuilder(
            animation:_orbController,
            builder:(context,child){
              return Transform.rotate(
                angle:_orbController.value*6.283185307,
                child:Container(
                  width:178,
                  height:178,
                  decoration:BoxDecoration(
                    shape:BoxShape.circle,
                    border:Border.all(color:const Color(0xFF60A5FA).withOpacity(.3),width:1.2),
                    gradient:SweepGradient(colors:[Colors.transparent,const Color(0xFF22D3EE).withOpacity(.48),Colors.transparent,const Color(0xFF8B5CF6).withOpacity(.42),Colors.transparent]),
                  ),
                ),
              );
            },
          ),
          Container(
            width:150,
            height:150,
            decoration:BoxDecoration(shape:BoxShape.circle,boxShadow:[BoxShadow(color:const Color(0xFF3B82F6).withOpacity(.28),blurRadius:40,spreadRadius:6)]),
            child:ClipOval(
              child:_orbVideoReady
                ? FittedBox(fit:BoxFit.cover,child:SizedBox(width:150,height:150,child:VideoPlayer(_orbVideo)))
                : Container(decoration:const BoxDecoration(shape:BoxShape.circle,gradient:RadialGradient(colors:[Color(0xFF60A5FA),Color(0xFF2563EB),Color(0xFF111827)])),child:const Icon(Icons.auto_awesome_rounded,size:39,color:Colors.white)),
            ),
          ),
        ],
      ),
    );
  }

  @override Widget build(BuildContext context){
    if(_loading)return const Scaffold(body:Center(child:CircularProgressIndicator()));
    if(MaxAuthService.instance.isSignedIn)return MaxShell(onSignOut:_signOut);
    return Scaffold(body:SafeArea(child:Center(child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:430),child:Padding(padding:const EdgeInsets.symmetric(horizontal:28,vertical:24),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[
      _orb(),
      const SizedBox(height:34),
      AnimatedSwitcher(duration:const Duration(milliseconds:420),transitionBuilder:(child,animation)=>FadeTransition(opacity:animation,child:SlideTransition(position:Tween<Offset>(begin:const Offset(0,.12),end:Offset.zero).animate(animation),child:child)),
        child:_introStage>=1?const Text("Hi, I'm MAX AI",key:ValueKey('max-greeting'),textAlign:TextAlign.center,style:TextStyle(fontSize:29,fontWeight:FontWeight.w700,letterSpacing:-.8)):const SizedBox(height:38,key:ValueKey('empty-greeting'))),
      const SizedBox(height:12),
      AnimatedSwitcher(duration:const Duration(milliseconds:420),transitionBuilder:(child,animation)=>FadeTransition(opacity:animation,child:SlideTransition(position:Tween<Offset>(begin:const Offset(0,.12),end:Offset.zero).animate(animation),child:child)),
        child:_introStage>=2?const Text('To continue, you need to sign in.',key:ValueKey('sign-in-copy'),textAlign:TextAlign.center,style:TextStyle(fontSize:15,color:Color(0xFFB8C0CF),height:1.5)):const SizedBox(height:24,key:ValueKey('empty-copy'))),
      const SizedBox(height:34),
      AnimatedOpacity(opacity:_introFinished?1:0,duration:const Duration(milliseconds:500),child:IgnorePointer(ignoring:!_introFinished,child:Column(children:[
        SizedBox(width:double.infinity,child:FilledButton(onPressed:_busy?null:()=>_signIn(),style:FilledButton.styleFrom(backgroundColor:Colors.white,foregroundColor:const Color(0xFF111318),padding:const EdgeInsets.symmetric(vertical:17),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14))),child:_busy?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Text('Sign In',style:TextStyle(fontWeight:FontWeight.w700,fontSize:15)))),
        const SizedBox(height:11),
        SizedBox(width:double.infinity,child:OutlinedButton(onPressed:_busy?null:_signIn,style:OutlinedButton.styleFrom(foregroundColor:Colors.white,side:const BorderSide(color:Color(0xFF41414A)),padding:const EdgeInsets.symmetric(vertical:17),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14))),child:const Text('Sign Up',style:TextStyle(fontWeight:FontWeight.w600,fontSize:15)))),
      ]))),
      if(_error!=null)Padding(padding:const EdgeInsets.only(top:18),child:Text(_error!,textAlign:TextAlign.center,style:const TextStyle(color:Color(0xFFFCA5A5),fontSize:12))),
    ]))))));
  }
  @override void dispose(){_secondLineTimer?.cancel();_orbController.dispose();_introPlayer.dispose();_orbVideo.dispose();super.dispose();}
}