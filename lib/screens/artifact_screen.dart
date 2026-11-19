import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cross_file/cross_file.dart';

class ArtifactScreen extends StatefulWidget {
  const ArtifactScreen({super.key,required this.bytes,required this.mime,required this.filename});
  final Uint8List bytes;
  final String mime,filename;
  @override State<ArtifactScreen> createState()=>_ArtifactScreenState();
}

class _ArtifactScreenState extends State<ArtifactScreen> {
  late final WebViewController _web;
  PdfControllerPinch? _pdf;
  String? _error;
  bool _sharing=false;

  @override void initState(){
    super.initState();
    if(widget.mime.toLowerCase().contains('pdf')){
      _pdf=PdfControllerPinch(document:PdfDocument.openData(widget.bytes));
    }else if(widget.mime.toLowerCase().contains('html')){
      _web=WebViewController()
        ..setJavaScriptMode(JavaScriptMode.disabled)
        ..setNavigationDelegate(NavigationDelegate(onNavigationRequest:(request)=>(request.url.startsWith('data:')||request.url=='about:blank')?NavigationDecision.navigate:NavigationDecision.prevent))
        ..loadHtmlString(utf8.decode(widget.bytes,allowMalformed:true));
    }
  }

  Future<void> _share()async{
    if(_sharing)return;setState(()=>_sharing=true);
    try{
      final directory=await getTemporaryDirectory();
      final safeName=widget.filename.replaceAll(RegExp(r'[^A-Za-z0-9._-]'),'_');
      final file=File('${directory.path}/$safeName');
      await file.writeAsBytes(widget.bytes,flush:true);
      await Share.shareXFiles([XFile(file.path)],text:widget.filename);
    }catch(e){if(mounted)setState(()=>_error='Could not prepare this file: $e');}
    finally{if(mounted)setState(()=>_sharing=false);}
  }

  @override void dispose(){_pdf?.dispose();super.dispose();}
  @override Widget build(BuildContext context){
    final mime=widget.mime.toLowerCase();
    Widget preview;
    if(mime.contains('pdf')&&_pdf!=null){
      preview=PdfViewPinch(controller:_pdf!);
    }else if(mime.contains('html')){
      preview=WebViewWidget(controller:_web);
    }else if(mime.startsWith('image/')){
      preview=Center(child:InteractiveViewer(child:Image.memory(widget.bytes,fit:BoxFit.contain)));
    }else if(mime.startsWith('text/')||mime.contains('json')||mime.contains('csv')||mime.contains('xml')){
      preview=SingleChildScrollView(padding:const EdgeInsets.all(16),child:SelectableText(utf8.decode(widget.bytes,allowMalformed:true),style:const TextStyle(fontFamily:'monospace',height:1.5)));
    }else{
      preview=Center(child:Padding(padding:const EdgeInsets.all(28),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.insert_drive_file_outlined,size:52,color:Color(0xFF60A5FA)),const SizedBox(height:14),const Text('Preview is not available for this file type.',textAlign:TextAlign.center,style:TextStyle(color:Colors.white70)),const SizedBox(height:8),Text(widget.filename,style:const TextStyle(color:Colors.white38,fontSize:12),textAlign:TextAlign.center),const SizedBox(height:14),FilledButton.icon(onPressed:_share,icon:const Icon(Icons.download),label:const Text('Share or save file'))])));
    }
    return Scaffold(
      appBar:AppBar(title:Text(widget.filename,overflow:TextOverflow.ellipsis),actions:[IconButton(onPressed:_sharing?null:_share,tooltip:'Share or save file',icon:_sharing?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.download_rounded))]),
      body:Column(children:[if(_error!=null)Padding(padding:const EdgeInsets.all(10),child:Text(_error!,style:const TextStyle(color:Color(0xFFFCA5A5)))),Expanded(child:preview)]),
    );
  }
}
