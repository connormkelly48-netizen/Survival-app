import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdfx/pdfx.dart';

const documentLimit = 50 * 1024 * 1024;
const textLimit = 1024 * 1024;

String safeDocumentName(String name) {
  final leaf=name.replaceAll('\\','/').split('/').last;
  final clean=leaf.replaceAll(RegExp(r'[\x00-\x1f\x7f]'),'').trim();
  if(clean.isEmpty || clean=='.' || clean=='..' || clean.length>150) throw const FormatException('Invalid file name.');
  final ext=clean.split('.').last.toLowerCase();
  if(!['pdf','txt','md'].contains(ext)) throw const FormatException('Choose a PDF, TXT or MD file.');
  return clean;
}
String displayDocumentName(File f) {
  final name=f.uri.pathSegments.last;
  final split=name.indexOf('__');
  return split<0?name:name.substring(split+2);
}
bool isPdf(String name)=>name.toLowerCase().endsWith('.pdf');

class DocumentLibrary extends StatefulWidget {
  const DocumentLibrary({super.key});
  @override State<DocumentLibrary> createState()=>_DocumentLibraryState();
}
class _DocumentLibraryState extends State<DocumentLibrary> {
  List<File> files=[];
  Directory? directory;
  bool busy=true;
  String query='',error='';
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    try {
      final root=await getApplicationDocumentsDirectory();
      final dir=Directory('${root.path}/ark_library');
      await dir.create(recursive:true);
      final entries=await dir.list(followLinks:false).where((e)=>e is File && !e.path.endsWith('.partial')).cast<File>().toList();
      entries.sort((a,b)=>displayDocumentName(a).toLowerCase().compareTo(displayDocumentName(b).toLowerCase()));
      if(mounted)setState((){directory=dir;files=entries;busy=false;error='';});
    } catch(e) {if(mounted)setState((){error='Could not open the library.';busy=false;});}
  }
  void message(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  Future<void> importFile() async {
    final dir=directory;
    if(dir==null||busy)return;
    setState(()=>busy=true);
    File? partial;
    try {
      final picked=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['pdf','txt','md'],withData:false);
      if(picked==null||!mounted)return;
      final file=picked.files.single;
      final name=safeDocumentName(file.name);
      final limit=isPdf(name)?documentLimit:textLimit;
      if(file.size>limit)throw FormatException('File too large. Limit: ${limit~/1024/1024} MB.');
      if(file.path==null)throw const FormatException('The selected file is not available locally.');
      final source=File(file.path!);
      final finalPath='${dir.path}/${DateTime.now().microsecondsSinceEpoch}__$name';
      partial=File('$finalPath.partial');
      // Validate size against the actual file, not just picker metadata.
      final count=await source.length();
      if(count>limit||count==0)throw const FormatException('File is empty or too large.');
      if(isPdf(name)) {
        final prefix=await source.openRead(0,count<1024?count:1024).expand((chunk)=>chunk).toList();
        if(!latin1.decode(prefix).contains('%PDF-'))throw const FormatException('This does not appear to be a PDF.');
      } else {
        utf8.decode(await source.readAsBytes()); // Validate before keeping a local copy.
      }
      await source.copy(partial.path);
      await partial.rename(finalPath);
      partial=null;
      message('Document saved for offline reading.');
      await load();
    } catch(e){message('Import failed: $e');} finally {if(partial!=null&&await partial.exists()){await partial.delete();}if(mounted)setState(()=>busy=false);}
  }
  Future<void> exportFile(File file) async {
    try {
      final name=displayDocumentName(file);
      final data=await file.readAsBytes();
      final path=await FilePicker.platform.saveFile(dialogTitle:'Export document',fileName:name,type:FileType.custom,allowedExtensions:[name.split('.').last.toLowerCase()],bytes:data);
      if(path!=null)message('Document exported.');
    }catch(e){message('Export failed: $e');}
  }
  Future<void> deleteFile(File f) async {
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Remove local copy?'),content:Text('${displayDocumentName(f)} will be removed from ARK. The original source file is not deleted.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Remove'))]));
    if(ok!=true||!mounted)return;
    try{await f.delete();await load();}catch(e){message('Could not remove file.');}
  }
  void open(File f){Navigator.push(context,MaterialPageRoute(builder:(_)=>isPdf(displayDocumentName(f))?PdfReader(file:f):TextReader(file:f)));}
  @override Widget build(BuildContext context){
    final filtered=files.where((f)=>displayDocumentName(f).toLowerCase().contains(query.toLowerCase())).toList();
    return Scaffold(body:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,8,16,12),child:TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),labelText:'Search documents'),onChanged:(v)=>setState(()=>query=v))),
      if(busy)const LinearProgressIndicator(),
      if(error.isNotEmpty)Padding(padding:const EdgeInsets.all(14),child:Column(children:[Text(error),TextButton(onPressed:load,child:const Text('Try again'))])),
      Expanded(child:filtered.isEmpty?Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[const Icon(Icons.menu_book_outlined,size:50),const SizedBox(height:12),Text(files.isEmpty?'Your offline library is empty':'No matching documents',style:Theme.of(context).textTheme.titleLarge,textAlign:TextAlign.center),const SizedBox(height:8),const Text('Import a PDF, UTF-8 text or Markdown file to read offline. Files are stored separately from your records backup.',textAlign:TextAlign.center)]))):ListView.separated(padding:const EdgeInsets.fromLTRB(16,0,16,100),itemCount:filtered.length,separatorBuilder:(_,__)=>const SizedBox(height:8),itemBuilder:(context,index){final file=filtered[index];final name=displayDocumentName(file);return Card(child:ListTile(leading:Icon(isPdf(name)?Icons.picture_as_pdf_outlined:Icons.description_outlined),title:Text(name,maxLines:2,overflow:TextOverflow.ellipsis),subtitle:Text(isPdf(name)?'PDF · local copy':'Text · local copy'),onTap:()=>open(file),trailing:PopupMenuButton<String>(onSelected:(v){if(v=='export'){exportFile(file);}else{deleteFile(file);}},itemBuilder:(_)=>const [PopupMenuItem(value:'export',child:Text('Export copy')),PopupMenuItem(value:'remove',child:Text('Remove from library'))])));})),
    ]),floatingActionButton:FloatingActionButton.extended(onPressed:busy||directory==null?null:importFile,icon:const Icon(Icons.add),label:const Text('Import file')));
  }
}

class PdfReader extends StatefulWidget {
  const PdfReader({super.key,required this.file});final File file;
  @override State<PdfReader> createState()=>_PdfReaderState();
}
class _PdfReaderState extends State<PdfReader> {
  late final PdfControllerPinch controller;
  int page=1,total=0;bool failed=false;
  @override void initState(){super.initState();controller=PdfControllerPinch(document:PdfDocument.openFile(widget.file.path));}
  @override void dispose(){controller.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(displayDocumentName(widget.file),maxLines:1,overflow:TextOverflow.ellipsis)),body:Column(children:[Expanded(child:failed?const Center(child:Padding(padding:EdgeInsets.all(20),child:Text('Cannot open this PDF. It may be damaged or password-protected.'))):PdfViewPinch(controller:controller,onDocumentLoaded:(d){if(mounted)setState(()=>total=d.pagesCount);},onPageChanged:(p){if(mounted)setState(()=>page=p);},onDocumentError:(_){if(mounted)setState(()=>failed=true);})),if(total>0&&!failed)SafeArea(top:false,child:Row(mainAxisAlignment:MainAxisAlignment.center,children:[IconButton(tooltip:'Previous page',onPressed:page<=1?null:()=>controller.previousPage(duration:const Duration(milliseconds:180),curve:Curves.easeOut),icon:const Icon(Icons.chevron_left)),Text('$page / $total'),IconButton(tooltip:'Next page',onPressed:page>=total?null:()=>controller.nextPage(duration:const Duration(milliseconds:180),curve:Curves.easeOut),icon:const Icon(Icons.chevron_right))]))]));
}
class TextReader extends StatefulWidget {
  const TextReader({super.key,required this.file});final File file;
  @override State<TextReader> createState()=>_TextReaderState();
}
class _TextReaderState extends State<TextReader> {
  late final Future<String> contents=widget.file.readAsString();
  double font=16;
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:Text(displayDocumentName(widget.file),maxLines:1,overflow:TextOverflow.ellipsis),actions:[IconButton(tooltip:'Smaller text',onPressed:font<=12?null:()=>setState(()=>font-=2),icon:const Icon(Icons.text_decrease)),IconButton(tooltip:'Larger text',onPressed:font>=30?null:()=>setState(()=>font+=2),icon:const Icon(Icons.text_increase))]),body:FutureBuilder<String>(future:contents,builder:(c,s){if(s.hasError)return const Center(child:Text('Unable to read this text file.'));if(!s.hasData)return const Center(child:CircularProgressIndicator());return SingleChildScrollView(padding:const EdgeInsets.all(18),child:SelectableText(s.data!,style:TextStyle(fontSize:font,height:1.55)));}));
}
