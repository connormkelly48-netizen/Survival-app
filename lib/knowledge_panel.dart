import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

const knowledgeChannel=MethodChannel('ark/knowledge');
const maxKnowledgeBytes=64*1024*1024;
const packCatalogue=[
  ('ark-food','Food & growing','Vegetable growing, crop planning, soil and storage.','food.arkpack'),
  ('ark-power','Energy & equipment','Solar, batteries, energy budgeting and equipment records.','power.arkpack'),
  ('ark-learning','Navigation & learning','Coordinates, map scale, metric units and reference skills.','learning.arkpack'),
];
const packBase='https://raw.githubusercontent.com/connormkelly48-netizen/Survival-app/main/knowledge/';

Future<List<Map<String,dynamic>>> knowledgeRows(String method,[Map<String,dynamic>? args])async{
  final raw=await knowledgeChannel.invokeListMethod<dynamic>(method,args)??[];
  return raw.map((r)=>Map<String,dynamic>.from(r as Map)).toList();
}
Future<void> ensureStarterInstalled() async {
  final packs=await knowledgeRows('packs');
  if(packs.any((p)=>p['pack_id']=='ark-start'))return;
  final asset=await rootBundle.load('assets/knowledge/starter.arkpack');
  final temp=await getTemporaryDirectory();
  final file=File('${temp.path}/ark-starter.arkpack');
  try{
    await file.writeAsBytes(asset.buffer.asUint8List(asset.offsetInBytes,asset.lengthInBytes),flush:true);
    await knowledgeChannel.invokeMethod('import',{'path':file.path,'expectedId':'ark-start'});
  }finally{if(await file.exists())await file.delete();}
}
class KnowledgePanel extends StatefulWidget {
  const KnowledgePanel({super.key});
  @override State<KnowledgePanel> createState()=>_KnowledgePanelState();
}
class _KnowledgePanelState extends State<KnowledgePanel> {
  final search=TextEditingController();
  List<Map<String,dynamic>> packs=[],articles=[],categories=[];
  String category='',pack='',message='';
  bool saved=false,busy=false,loading=true,hasMore=false,searching=false;
  int request=0;
  Timer? debounce;
  @override void initState(){super.initState();prepare();}
  @override void dispose(){debounce?.cancel();search.dispose();super.dispose();}
  Future<void> prepare() async{
    try{
      await ensureStarterInstalled();
      await refresh();
    }catch(e){if(mounted)setState(()=>message='Could not open library: $e');}
    finally{if(mounted)setState(()=>loading=false);}
  }
  Future<void> refresh()async{
    final p=await knowledgeRows('packs'),c=await knowledgeRows('categories');
    if(!mounted)return;
    setState((){packs=p;categories=c;if(!p.any((x)=>x['pack_id']==pack))pack='';if(!c.any((x)=>x['category']==category))category='';});
    await query();
  }
  Future<void> query({bool more=false})async{
    if(!mounted)return;
    final token=++request;
    final offset=more?articles.length:0;
    setState(()=>searching=true);
    try{
      final rows=await knowledgeRows('search',{'query':search.text,'category':category,'pack':pack,'saved':saved,'offset':offset});
      if(!mounted||token!=request)return;
      setState((){articles=more?[...articles,...rows]:rows;hasMore=rows.length==50;});
    }catch(e){if(mounted&&token==request)setState(()=>message='Search failed: $e');}
    finally{if(mounted&&token==request)setState(()=>searching=false);}
  }
  void changed(String _){debounce?.cancel();debounce=Timer(const Duration(milliseconds:250),()=>query());}
  Future<void> runAction(Future<void> Function() action)async{
    if(busy)return;
    setState((){busy=true;message='';});
    try{await action();if(mounted)await refresh();}
    catch(e){if(mounted)setState(()=>message='Operation failed: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> importFile()async{
    await runAction(()async{
      final picked=await FilePicker.platform.pickFiles(type:FileType.any,withData:false);
      if(picked==null||!mounted)return;
      final f=picked.files.single;
      if(f.path==null||!f.name.toLowerCase().endsWith('.arkpack')||f.size>maxKnowledgeBytes)throw const FormatException('Choose an .arkpack file up to 64 MiB.');
      final count=await knowledgeChannel.invokeMethod<int>('import',{'path':f.path});
      if(mounted)setState(()=>message='Imported $count articles. Pack is now available offline.');
    });
  }
  Future<void> download((String,String,String,String) item)async{
    await runAction(()async{
      final temp=await getTemporaryDirectory(),file=File('${temp.path}/${item.$4}.partial');
      final client=HttpClient()..connectionTimeout=const Duration(seconds:20);
      IOSink? sink;
      try{
        final req=await client.getUrl(Uri.parse('$packBase${item.$4}'));
        req.followRedirects=false;
        final response=await req.close().timeout(const Duration(seconds:40));
        if(response.statusCode!=200||response.contentLength>maxKnowledgeBytes)throw const FormatException('Pack download unavailable or too large.');
        sink=file.openWrite();
        int received=0;
        await for(final bytes in response.timeout(const Duration(seconds:40))){
          received+=bytes.length;
          if(received>maxKnowledgeBytes)throw const FormatException('Pack exceeds size limit.');
          sink.add(bytes);
        }
        await sink.flush();await sink.close();sink=null;
        if(!mounted)return;
        final count=await knowledgeChannel.invokeMethod<int>('import',{'path':file.path,'expectedId':item.$1});
        if(mounted)setState(()=>message='Downloaded $count articles. Available offline.');
      }finally{if(sink!=null)await sink.close();client.close(force:true);if(await file.exists())await file.delete();}
    });
  }
  Future<void> remove(Map<String,dynamic> p)async{
    final confirm=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text('Remove ${p['title']}?'),content:const Text('Its offline articles and their bookmarks will be removed. You can reinstall the pack later.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Remove'))]));
    if(confirm!=true||!mounted)return;
    await runAction(()async{await knowledgeChannel.invokeMethod('remove',{'pack':p['pack_id']});if(mounted)setState(()=>message='Pack removed.');});
  }
  Future<void> catalogue(String site)async{
    try{await knowledgeChannel.invokeMethod('openCatalogue',{'site':site});}
    catch(e){if(mounted)setState(()=>message='Cannot open catalogue: $e');}
  }
  Future<void> openArticle(int id)async{
    try{
      final raw=await knowledgeChannel.invokeMapMethod<String,dynamic>('article',{'id':id});
      if(raw==null||!mounted)return;
      await Navigator.push(context,MaterialPageRoute(builder:(_)=>KnowledgeReader(article:raw)));
      if(mounted)await query();
    }catch(e){if(mounted)setState(()=>message='Could not open article: $e');}
  }
  @override Widget build(BuildContext context){
    if(loading)return const Center(child:CircularProgressIndicator());
    return Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(12,8,12,4),child:Row(children:[
        Expanded(child:TextField(controller:search,onChanged:changed,onSubmitted:(_)=>query(),decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search titles and article text'))),
        IconButton(tooltip:saved?'Show all articles':'Show bookmarks',isSelected:saved,onPressed:(){setState(()=>saved=!saved);query();},icon:const Icon(Icons.bookmark_border),selectedIcon:const Icon(Icons.bookmark)),
      ])),
      Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:Row(children:[
        Expanded(child:DropdownButton<String>(isExpanded:true,value:category,items:[const DropdownMenuItem(value:'',child:Text('All topics')),for(final c in categories)DropdownMenuItem(value:c['category'] as String,child:Text(c['category'] as String,overflow:TextOverflow.ellipsis))],onChanged:(v){setState(()=>category=v??'');query();})),
        const SizedBox(width:8),
        Expanded(child:DropdownButton<String>(isExpanded:true,value:pack,items:[const DropdownMenuItem(value:'',child:Text('All packs')),for(final p in packs)DropdownMenuItem(value:p['pack_id'] as String,child:Text(p['title'] as String,overflow:TextOverflow.ellipsis))],onChanged:(v){setState(()=>pack=v??'');query();})),
      ])),
      if(busy||searching)const LinearProgressIndicator(),
      if(message.isNotEmpty)Padding(padding:const EdgeInsets.all(8),child:Text(message)),
      Expanded(child:ListView(padding:const EdgeInsets.fromLTRB(12,4,12,12),children:[
        if(search.text.isEmpty&&!saved&&pack.isEmpty&&category.isEmpty)...[
          Card(child:ListTile(leading:const Icon(Icons.library_books),title:Text('${packs.fold<int>(0,(n,p)=>n+(p['count'] as int))} offline articles'),subtitle:const Text('Manage downloads, imported packs and sources.'),trailing:const Icon(Icons.chevron_right),onTap:()=>showPacks())),
          const SizedBox(height:8),
        ],
        if(articles.isEmpty&&!searching)Center(child:Padding(padding:const EdgeInsets.all(24),child:Text(saved?'No matching bookmarks.':'No matching articles. Import a pack or try another search.'))),
        for(final a in articles)Card(child:ListTile(title:Text(a['title'] as String),subtitle:Text('${a['category']} · ${a['source']}\n${a['preview']}',maxLines:3,overflow:TextOverflow.ellipsis),trailing:Icon(a['saved']==1?Icons.bookmark:Icons.chevron_right),onTap:()=>openArticle(a['id'] as int))),
        if(hasMore)TextButton(onPressed:searching?null:()=>query(more:true),child:const Text('Load more')),
      ])),
      SafeArea(top:false,child:Padding(padding:const EdgeInsets.all(8),child:Row(children:[
        Expanded(child:OutlinedButton.icon(onPressed:busy?null:importFile,icon:const Icon(Icons.file_upload_outlined),label:const Text('Import pack'))),
        const SizedBox(width:8),
        Expanded(child:FilledButton.tonalIcon(onPressed:busy?null:showPacks,icon:const Icon(Icons.library_add_outlined),label:const Text('Packs'))),
      ]))),
    ]);
  }
  Future<void> showPacks()async{
    if(busy)return;
    await showModalBottomSheet<void>(context:context,isScrollControlled:true,builder:(c)=>SafeArea(child:FractionallySizedBox(heightFactor:.82,child:ListView(padding:const EdgeInsets.all(16),children:[
      Text('Installed packs',style:Theme.of(c).textTheme.titleLarge),
      for(final p in packs)ListTile(leading:const Icon(Icons.offline_pin_outlined),title:Text(p['title'] as String),subtitle:Text('${p['count']} articles · ${p['license']}'),trailing:p['pack_id']=='ark-start'?null:IconButton(tooltip:'Remove pack',icon:const Icon(Icons.delete_outline),onPressed:(){Navigator.pop(c);remove(p);})),
      const Divider(),Text('Download ARK packs',style:Theme.of(c).textTheme.titleLarge),
      const Text('Internet is needed only for a download. Imported articles are available without a connection.'),
      for(final item in packCatalogue)ListTile(title:Text(item.$2),subtitle:Text(item.$3),trailing:packs.any((p)=>p['pack_id']==item.$1)?const Icon(Icons.check_circle_outline):IconButton(tooltip:'Download ${item.$2}',icon:const Icon(Icons.download),onPressed:(){Navigator.pop(c);download(item);})),
      const Divider(),Text('More open reference material',style:Theme.of(c).textTheme.titleLarge),
      const Text('External catalogues require internet. ZIM archives need a separate compatible reader, such as Kiwix. ARK imports its own text pack format; instructions are in GitHub.'),
      for(final item in [('kiwix','Kiwix / offline Wikipedia'),('gutenberg','Project Gutenberg books'),('wikimedia','Wikimedia text dumps'),('github','ARK pack downloads & format')])ListTile(title:Text(item.$2),trailing:const Icon(Icons.open_in_new),onTap:()=>catalogue(item.$1)),
      const SizedBox(height:10),
    ]))));
  }
}
class KnowledgeReader extends StatefulWidget {
  const KnowledgeReader({super.key,required this.article});
  final Map<String,dynamic> article;
  @override State<KnowledgeReader> createState()=>_KnowledgeReaderState();
}
class _KnowledgeReaderState extends State<KnowledgeReader>{
  late bool saved=widget.article['saved']==1;
  double size=17;
  Future<void> bookmark()async{
    try{await knowledgeChannel.invokeMethod('bookmark',{'id':widget.article['id'],'saved':!saved});if(mounted)setState(()=>saved=!saved);}
    catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Bookmark failed: $e')));}
  }
  @override Widget build(BuildContext context){
    final a=widget.article;
    return Scaffold(appBar:AppBar(title:const Text('Reference'),actions:[IconButton(tooltip:'Bookmark',onPressed:bookmark,icon:Icon(saved?Icons.bookmark:Icons.bookmark_border))]),
      body:ListView(padding:const EdgeInsets.all(18),children:[
        Text(a['category'] as String,style:Theme.of(context).textTheme.labelLarge),
        Text(a['title'] as String,style:Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height:10),
        Row(children:[const Icon(Icons.text_fields),Expanded(child:Slider(value:size,min:14,max:26,divisions:6,label:size.round().toString(),onChanged:(v)=>setState(()=>size=v)))]),
        if(a['category']=='Health'||a['category']=='Water'||a['category']=='Preparedness')const Text('Reference only. Follow current local authority guidance and seek qualified help in emergencies.',style:TextStyle(fontWeight:FontWeight.w600)),
        const SizedBox(height:8),
        SelectableText(a['body'] as String,style:TextStyle(fontSize:size,height:1.55)),
        const Divider(),Text('Source & licence',style:Theme.of(context).textTheme.titleMedium),
        SelectableText('${a['source']}\n${a['author']}\n${a['revision']}\n${a['license']}\n${a['url']}'),
        OutlinedButton.icon(onPressed:()async{await Clipboard.setData(ClipboardData(text:a['url'] as String));if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Source URL copied.')));},icon:const Icon(Icons.copy),label:const Text('Copy source link')),
      ]));
  }
}
