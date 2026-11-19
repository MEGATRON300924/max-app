import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:pdfx/pdfx.dart';

class PreparedMaxAttachments {
  const PreparedMaxAttachments({required this.images,required this.fileContext,required this.names});
  final List<Map<String,String>> images;
  final String fileContext;
  final List<String> names;
}

class MaxAttachmentService {
  static Future<List<PlatformFile>> pick() async {
    final result=await FilePicker.platform.pickFiles(
      type:FileType.custom,allowMultiple:true,withData:true,
      allowedExtensions:['png','jpg','jpeg','webp','pdf','txt','md','csv','json','html','htm','js','css','xml'],
    );
    return result?.files??<PlatformFile>[];
  }

  static Uint8List _compress(Uint8List bytes,String name) {
    final decoded=img.decodeImage(bytes);
    if(decoded==null)throw Exception('MAX could not read $name as an image.');
    final resized=(decoded.width>1600||decoded.height>1600)
      ?img.copyResize(decoded,width:decoded.width>=decoded.height?1600:null,height:decoded.height>decoded.width?1600:null)
      :decoded;
    var output=Uint8List.fromList(img.encodeJpg(resized,quality:78));
    if(output.length>850000)output=Uint8List.fromList(img.encodeJpg(resized,quality:58));
    if(output.length>900000)throw Exception('$name is too large after compression. Please choose a smaller image.');
    return output;
  }

  static String _imageData(Uint8List bytes,String name)=>'data:image/jpeg;base64,${base64Encode(_compress(bytes,name))}';

  static Future<PreparedMaxAttachments> prepare(List<PlatformFile> files) async {
    final images=<Map<String,String>>[];
    final text=<String>[];
    final names=<String>[];
    for(final file in files){
      final bytes=file.bytes;
      if(bytes==null)throw Exception('Could not read ${file.name}. Please attach it again.');
      if(bytes.length>10*1024*1024)throw Exception('${file.name} is larger than 10 MB.');
      names.add(file.name);
      final ext=(file.extension??file.name.split('.').last).toLowerCase();
      if(['jpg','jpeg','png','webp'].contains(ext)){
        if(images.length>=3)throw Exception('MAX can analyse up to 3 image pages per message.');
        images.add({'name':file.name,'dataUrl':_imageData(bytes,file.name)});
      }else if(ext=='pdf'){
        final document=await PdfDocument.openData(bytes);
        try{
          final pages=document.pagesCount<3?document.pagesCount:3;
          for(var pageNumber=1;pageNumber<=pages;pageNumber++){
            if(images.length>=3)break;
            final page=await document.getPage(pageNumber);
            try{
              final rendered=await page.render(width:1600,height:2200,format:PdfPageImageFormat.png);
              if(rendered!=null)images.add({'name':'${file.name} — page $pageNumber','dataUrl':_imageData(rendered.bytes,file.name)});
            }finally{await page.close();}
          }
        }finally{await document.close();}
        if(images.isEmpty)throw Exception('MAX could not render the pages in ${file.name}.');
      }else if(['txt','md','csv','json','html','htm','js','css','xml'].contains(ext)){
        final decoded=utf8.decode(bytes,allowMalformed:true);
        text.add('### ${file.name}\n${decoded.substring(0,decoded.length>12000?12000:decoded.length)}');
      }else{
        throw Exception('MAX cannot read ${file.name} yet.');
      }
    }
    final context=text.join('\n\n');
    return PreparedMaxAttachments(images:images,fileContext:context.substring(0,context.length>30000?30000:context.length),names:names);
  }
}
