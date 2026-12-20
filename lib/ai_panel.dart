import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'ai_model.dart';
import 'ai_retrieval.dart';
import 'knowledge_panel.dart';

const aiChannel=MethodChannel('ark/ai');
class AiReply {
  const AiReply(this.question,this.answer,this.sources,this.generated);
  final String question,answer;
  final List<Map<String,dynamic>> sources;
  final bool generated;
}
class AiPanel extends StatefulWidget {
  const AiPanel({super.key,required this.lowPower});
  final bool lowPower;
  @override State<AiPanel> createState()=>_AiPanelState();
}
class _AiPanelState extends State<AiPanel> with WidgetsBindingObserver {
  final question=TextEditingController();
  final scroll=ScrollController();
  final replies=<AiReply>[];
  File? model;
  HttpClient? client;
  bool ready=false,engine=false,loading=true,installing=false,thinking=false,cancelled=false,referenceMode=false;
  String status='';
  int bytes=0,total=0;
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);referenceMode=widget.lowPower;prepare();}
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);cancelled=true;client?.close(force:true);if(thinking)unawaited(aiChannel.invokeMethod('cancel').catchError((_)=>null));question.dispose();scroll.dispose();super.dispose();}
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.paused||state==AppLifecycleState.detached){if(thinking||installing)cancel();}
  }
  Future<void> prepare()async{
    try{
      await ensureStarterInstalled();
      final file=await localModel();
      final installed=await modelPresent(file);
      final info=await aiChannel.invokeMapMethod<String,dynamic>('status')??{};
      if(mounted)setState((){model=file;ready=installed;engine=info['available']==true;});
    }catch(e){if(mounted)setState(()=>status='Setup issue: $e');}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> checkSpace()async{
    final info=await aiChannel.invokeMapMethod<String,dynamic>('status');
    if((info?['freeBytes'] as num? ?? 0)<650000000)throw const FileSystemException('At least 650 MB of free space is needed (more if importing a cached copy).');
  }
  Future<void> install({required bool download})async{
    if(installing||thinking||model==null)return;
    if(download){
      final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Download local AI model?'),content:const Text('Qwen2.5 0.5B Q4_K_M is about 491 MB. Use Wi-Fi if possible. It will be stored on this device and verified by SHA-256. No prompts are sent to the model host.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Download'))]));
      if(yes!=true||!mounted)return;
    }
    setState((){installing=true;cancelled=false;bytes=0;total=0;status='Preparing model…';});
    final partial=File('${model!.path}.partial');
    IOSink? sink;
    try{
      await checkSpace();
      if(await partial.exists())await partial.delete();
      if(download){
        client=HttpClient()..connectionTimeout=const Duration(seconds:25);
        final req=await client!.getUrl(Uri.parse(aiModelUrl));req.maxRedirects=5;
        final response=await req.close().timeout(const Duration(seconds:60));
        if(response.statusCode!=200||response.contentLength>aiMaxBytes||response.redirects.any((r)=>r.location.hasScheme&&r.location.scheme!='https'))throw const FormatException('Model host returned an unexpected response.');
        total=response.contentLength>0?response.contentLength:491000000;
        sink=partial.openWrite();
        await for(final chunk in response.timeout(const Duration(seconds:60))){
          if(cancelled)throw const FormatException('Download cancelled.');
          bytes+=chunk.length;
          if(bytes>aiMaxBytes)throw const FormatException('Download exceeds the model limit.');
          sink.add(chunk);
          if(mounted)setState(()=>status='Downloading model… ${(bytes/1000000).toStringAsFixed(0)} MB');
        }
        await sink.flush();await sink.close();sink=null;
      }else{
        final picked=await FilePicker.platform.pickFiles(type:FileType.any,withData:false);
        if(picked==null||cancelled)return;
        final f=picked.files.single;
        if(f.path==null||!f.name.toLowerCase().endsWith('.gguf')||f.size>aiMaxBytes)throw const FormatException('Choose the exact Qwen2.5 0.5B Q4_K_M GGUF.');
        total=f.size;
        sink=partial.openWrite();
        await for(final chunk in File(f.path!).openRead()){
          if(cancelled)throw const FormatException('Import cancelled.');
          bytes+=chunk.length;if(bytes>aiMaxBytes)throw const FormatException('Model exceeds size limit.');
          sink.add(chunk);
          if(mounted)setState(()=>status='Copying model… ${(bytes/1000000).toStringAsFixed(0)} MB');
        }
        await sink.flush();await sink.close();sink=null;
      }
      if(cancelled)return;
      if(mounted)setState(()=>status='Verifying model checksum…');
      await verifyModel(partial);
      if(cancelled)return;
      await partial.rename(model!.path);
      if(mounted)setState((){ready=true;status='Model verified and installed. Available offline.';});
    }catch(e){if(mounted)setState(()=>status=cancelled?'Model install cancelled.':'Model install failed: $e');}
    finally{
      if(sink!=null)await sink.close();
      client?.close(force:true);client=null;
      if(await partial.exists())await partial.delete();
      if(mounted)setState((){installing=false;if(cancelled)status='Model install cancelled.';});
    }
  }
  Future<void> cancel()async{
    cancelled=true;client?.close(force:true);
    if(thinking){try{await aiChannel.invokeMethod('cancel');}catch(_){}}
    if(mounted)setState(()=>status='Stopping…');
  }
  Future<void> remove()async{
    if(model==null||thinking||installing)return;
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Remove AI model?'),content:const Text('Frees about 491 MB. The reference library still works. You can reinstall later.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Remove'))]));
    if(yes!=true||!mounted)return;
    try{if(await model!.exists())await model!.delete();if(mounted)setState((){ready=false;status='Model removed.';});}catch(e){if(mounted)setState(()=>status='Could not remove model: $e');}
  }
  void bottom(){WidgetsBinding.instance.addPostFrameCallback((_){if(scroll.hasClients)unawaited(scroll.animateTo(scroll.position.maxScrollExtent,duration:const Duration(milliseconds:220),curve:Curves.easeOut));});}
  Future<void> ask([String? suggestion])async{
    if(thinking||installing||loading)return;
    final ask=(suggestion??question.text).trim();
    if(ask.isEmpty||ask.length>650){setState(()=>status='Enter a question up to 650 characters.');return;}
    question.clear();
    setState((){thinking=true;cancelled=false;status='Searching installed references…';});
    final terms=referenceTerms(ask);
    List<Map<String,dynamic>> sources=[];
    String answer='';bool generated=false;
    try{
      if(terms.isNotEmpty()){
        final candidates=await knowledgeRows('retrieve',{'query':terms.join(' ')});
        sources=rankReferences(candidates,terms);
      }
      if(cancelled||!mounted)return;
      if(sources.isEmpty){answer='I could not find matching evidence in the installed knowledge packs. Try more specific keywords or install additional reference material.';}
      else if(referenceOnlyQuestion(ask)){answer='For safety-sensitive questions, ARK shows the original matching reference excerpts instead of generating instructions. Read the sources and seek qualified, current local guidance where possible.';}
      else if(referenceMode||!ready||!engine){answer='Reference search results. The passages below are retrieved from your installed packs; no AI text was generated.';}
      else{
        setState(()=>status='Generating on this device…');
        final result=await aiChannel.invokeMethod<String>('generate',{'prompt':buildGroundedPrompt(ask,sources),'tokens':widget.lowPower?96:224,'threads':widget.lowPower?1:2});
        if(cancelled||!mounted)return;
        if(result==null||result.trim().isEmpty||!validSourceNumbers(result,sources.length)){answer='The local model did not return a usable source-linked answer. Read the matching excerpts below.';}
        else{answer=result.trim();generated=true;}
      }
    }catch(e){answer='Local assistant could not complete the request: $e. Matching references, if any, are shown below.';}
    finally{
      if(mounted){setState((){thinking=false;status=cancelled?'Request cancelled.':'';if(!cancelled&&answer.isNotEmpty)replies.add(AiReply(ask,answer,sources,generated));});bottom();}
    }
  }
  Future<void> readSource(int id)async{
    try{final a=await knowledgeChannel.invokeMapMethod<String,dynamic>('article',{'id':id});if(a!=null&&mounted)await Navigator.push(context,MaterialPageRoute(builder:(_)=>KnowledgeReader(article:a)));}
    catch(e){if(mounted)setState(()=>status='Source unavailable: $e');}
  }
  @override Widget build(BuildContext context){
    if(loading)return const Center(child:CircularProgressIndicator());
    final disabled=thinking||installing;
    return Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(12,6,12,4),child:Card(child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[const Icon(Icons.smart_toy_outlined),const SizedBox(width:8),Expanded(child:Text(ready&&engine?'Local AI ready':'Reference-only mode',style:Theme.of(context).textTheme.titleMedium)),IconButton(tooltip:'Clear session',onPressed:disabled?null:()=>setState(()=>replies.clear()),icon:const Icon(Icons.delete_sweep_outlined))]),
        Text(ready?aiModelName:'Install Qwen2.5 (491 MB) for local generation. Search works without it.'),
        if(!engine)const Text('Native AI engine unavailable; reference search is still usable.'),
        if(!ready)Wrap(spacing:8,children:[FilledButton.tonal(onPressed:disabled||!engine?null:()=>install(download:true),child:const Text('Download model')),OutlinedButton(onPressed:disabled||!engine?null:()=>install(download:false),child:const Text('Import GGUF'))])else
          Row(children:[Expanded(child:SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Reference only'),value:referenceMode,onChanged:disabled?null:(v)=>setState(()=>referenceMode=v))),IconButton(tooltip:'Remove model',onPressed:disabled?null:remove,icon:const Icon(Icons.delete_outline))]),
        if(installing)LinearProgressIndicator(value:total>0?(bytes/total).clamp(0,1).toDouble():null),
        if(status.isNotEmpty)Padding(padding:const EdgeInsets.only(top:4),child:Text(status)),
      ])))),
      Expanded(child:ListView(controller:scroll,padding:const EdgeInsets.all(12),children:[
        if(replies.isEmpty)...[
          Text('Ask your offline reference library',style:Theme.of(context).textTheme.headlineSmall),
          const Text('Questions stay on this device. The model can make mistakes; check the cited excerpts. Chat history is session-only.'),
          const SizedBox(height:8),
          Wrap(spacing:6,children:[for(final s in ['How does solar power work?','How do I read a map scale?','How can I prepare for a power cut?'])ActionChip(label:Text(s),onPressed:disabled?null:()=>ask(s))]),
        ],
        for(final r in replies)...[
          Align(alignment:Alignment.centerRight,child:Card(color:Theme.of(context).colorScheme.primaryContainer,child:Padding(padding:const EdgeInsets.all(12),child:Text(r.question)))),
          Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(r.generated?'Local AI • unverified summary':'Offline reference results',style:Theme.of(context).textTheme.labelLarge),
            const SizedBox(height:6),SelectableText(r.answer),
            if(r.generated)const Padding(padding:EdgeInsets.only(top:8),child:Text('Check the supplied passages. A citation number does not prove a claim is supported.')),
            if(r.sources.isNotEmpty)...[
              const Divider(),Text('Retrieved sources',style:Theme.of(context).textTheme.titleSmall),
              for(int i=0;i<r.sources.length;i++)ExpansionTile(title:Text('[${i+1}] ${r.sources[i]['title']}'),subtitle:Text('${r.sources[i]['source']}'),children:[Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                SelectableText(r.sources[i]['excerpt'] as String),
                Text('${r.sources[i]['revision']} · ${r.sources[i]['license']}',style:Theme.of(context).textTheme.bodySmall),
                TextButton(onPressed:()=>readSource(r.sources[i]['id'] as int),child:const Text('Read full offline article')),
              ]))]),
            ],
          ]))),const SizedBox(height:8),
        ],
        if(thinking)const LinearProgressIndicator(),
      ])),
      SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(10),child:Row(children:[
        Expanded(child:TextField(controller:question,maxLength:650,minLines:1,maxLines:3,enabled:!disabled,decoration:const InputDecoration(hintText:'Ask ARK…',counterText:''),onSubmitted:(_)=>ask())),
        const SizedBox(width:8),
        if(disabled)IconButton.filled(tooltip:'Stop',onPressed:cancel,icon:const Icon(Icons.stop))else IconButton.filled(tooltip:'Ask',onPressed:ask,icon:const Icon(Icons.send)),
      ]))),
    ]);
  }
}
