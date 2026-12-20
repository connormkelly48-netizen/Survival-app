import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'ark_store.dart';
import 'tools.dart';
import 'calendar.dart';
import 'documents.dart';
import 'scientific.dart';
import 'clock_tools.dart';
import 'world_map.dart';
import 'knowledge_panel.dart';
import 'ai_panel.dart';

const mint = Color(0xffa5dab8);
const ink = Color(0xff101713);
const panel = Color(0xff1d2b23);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try { runApp(ArkApp(store: await ArkStore.open())); }
  catch (_) { runApp(const MaterialApp(home: Scaffold(body: Center(child: Text('ARK could not open its local data. Try restarting. Do not clear app data if you need your saved records.'))))); }
}

class ArkApp extends StatelessWidget {
  const ArkApp({super.key, required this.store});
  final ArkStore store;
  @override Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) {
    final scheme = ColorScheme.fromSeed(seedColor: mint, brightness: Brightness.dark, surface: store.lowPower ? Colors.black : ink);
    return MaterialApp(debugShowCheckedModeBanner: false, title: 'ARK', theme: ThemeData(colorScheme: scheme, useMaterial3: true, scaffoldBackgroundColor: store.lowPower ? Colors.black : ink, cardTheme: CardThemeData(color: store.lowPower ? const Color(0xff161616) : panel, elevation: 0, margin: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))), inputDecorationTheme: InputDecorationTheme(filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)), navigationBarTheme: NavigationBarThemeData(backgroundColor: store.lowPower ? Colors.black : const Color(0xff17221b))), home: ArkHome(store: store));
  });
}

class ArkHome extends StatefulWidget {
  const ArkHome({super.key, required this.store});
  final ArkStore store;
  @override State<ArkHome> createState() => _ArkHomeState();
}
class _ArkHomeState extends State<ArkHome> {
  ArkStore get s => widget.store;
  int tab = 0;
  void open(String title, Widget child) => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: Text(title)), body: SafeArea(child: child))));
  Widget heading(String title, {String? subtitle}) => Padding(padding: const EdgeInsets.only(top: 18, bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)), if (subtitle != null) Text(subtitle, style: Theme.of(context).textTheme.bodySmall)]));
  Widget tile(IconData icon, String title, String subtitle, VoidCallback action) => Card(child: InkWell(borderRadius: BorderRadius.circular(20), onTap: action, child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Icon(icon, color: mint, size: 29), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)), Text(subtitle, style: Theme.of(context).textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis)])]))));
  Widget tileGrid(List<Widget> children) => GridView.count(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisCount: MediaQuery.sizeOf(context).width > 650 ? 3 : 2, mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 1.3, children: children);
  Widget notesTile() => tile(Icons.edit_note_rounded, 'Notes', '${s.notes.length} saved', () => open('Notes', Records(store:s, kind:'notes')));
  Widget tasksTile() => tile(Icons.checklist_rounded, 'Checklists', '${s.completedTasks} of ${s.tasks.length} complete', () => open('Checklists', Records(store:s, kind:'tasks')));
  Widget suppliesTile() => tile(Icons.inventory_2_outlined, 'Supplies', '${s.supplies.length} items', () => open('Supplies', Records(store:s, kind:'supplies')));
  Widget profileTile() => tile(Icons.contact_emergency_outlined, 'Emergency profile', 'Contacts and medical notes', () => open('Emergency profile', Profile(store:s)));
  Widget calcTile() => tile(Icons.calculate_outlined, 'Calculator', 'Scientific & everyday', () => open('Calculator', const ScientificCalculator()));
  Widget convertTile() => tile(Icons.swap_horiz_rounded, 'Converter', 'Units and temperature', () => open('Unit converter', const ConverterPanel()));
  Widget calendarTile() => tile(Icons.calendar_month_outlined, 'Calendar', '${s.events.length} events', () => open('Calendar', CalendarPanel(store:s)));
  Widget libraryTile() => tile(Icons.menu_book_outlined, 'Documents', 'PDF, text and Markdown', () => open('Documents', const DocumentLibrary()));
  Widget clockTile() => tile(Icons.timer_outlined, 'Clock', 'Timer and stopwatch', () => open('Clock tools', const ClockTools()));
  Widget aiTile() => tile(Icons.smart_toy_outlined, 'Offline AI', 'Ask your knowledge library', () => open('ARK assistant', AiPanel(lowPower:s.lowPower)));
  Widget knowledgeTile() => tile(Icons.local_library_outlined, 'Knowledge', 'Offline reference library', () => open('Knowledge library', const KnowledgePanel()));
  Widget mapTile() => tile(Icons.public_rounded, 'World map', 'Offline vector maps', () => open('World map', const WorldMapPanel()));
  Widget home() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    const Text('Ready for the everyday.', style: TextStyle(fontSize: 26,fontWeight: FontWeight.w800,letterSpacing: -.7)),
    const SizedBox(height: 7), const Text('Your essential tools, without a connection.'), const SizedBox(height: 20),
    Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Row(children: [Icon(Icons.wifi_off, color:mint), SizedBox(width:10), Text('Offline by design', style: TextStyle(fontWeight: FontWeight.w700,fontSize: 17))]), const SizedBox(height:8), const Text('No connection needed for the tools in this version.'), const SizedBox(height:16), Row(children: [Expanded(child: metric('${s.notes.length}', 'Notes')), Expanded(child: metric('${s.completedTasks}/${s.tasks.length}', 'Checklist')), Expanded(child: metric('${s.supplies.length}', 'Supplies'))])]))),
    heading('Your toolkit'), tileGrid([notesTile(), tasksTile(), suppliesTile(), profileTile(), calcTile(), convertTile(), calendarTile(), libraryTile(), clockTile(), mapTile(), knowledgeTile(), aiTile()]),
  ]);
  Widget metric(String value,String label) => Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(value,style:const TextStyle(fontSize:23,fontWeight:FontWeight.w700,color:mint)),Text(label,style:Theme.of(context).textTheme.bodySmall)]);
  Widget settings() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [heading('Preferences'), Card(child: SwitchListTile(title:const Text('Low-power appearance'), subtitle:const Text('Black interface; does not change system battery settings.'), value:s.lowPower,onChanged:(v) async {s.lowPower=v; await s.save();})),heading('Local backups'), Card(child:Column(children:[ListTile(leading:const Icon(Icons.file_upload_outlined), title:const Text('Export JSON backup'),subtitle:const Text('Records only; export documents separately. Not encrypted.'),onTap:() => backup(false)), const Divider(height:1),ListTile(leading:const Icon(Icons.file_download_outlined),title:const Text('Restore JSON backup'),subtitle:const Text('Replaces your current local records.'),onTap:() => backup(true))])),heading('About ARK'),const Text('Version 0.5.1 • MIT licensed\nYour information stays on this device unless you export it. This prototype is not a substitute for emergency services.'),]);
  Future<void> backup(bool importing) async {
    try {
      if (!importing) {
        final path=await FilePicker.platform.saveFile(dialogTitle:'Save ARK backup',fileName:'ark-backup.json', type:FileType.custom,allowedExtensions:['json'],bytes:Uint8List.fromList(utf8.encode(s.export())));
        if (path!=null && mounted) notify('Backup exported.');
      } else {
        final result=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['json'],withData:true);
        if(result==null || !mounted) return;
        final file=result.files.single;
        if(file.bytes==null || file.size>10*1024*1024) throw const FormatException('Choose a JSON backup under 10 MB.');
        final raw=utf8.decode(file.bytes!);
        final confirm=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Replace your data?'),content:const Text('This restores notes, checklists, supplies, calendar, profile and preferences from the backup. Export current data first if you need it.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Restore'))]));
        if(confirm==true) {await s.import(raw); if(mounted) notify('Backup restored.');}
      }
    } catch (e) {if(mounted) notify('Backup operation failed: $e');}
  }
  void notify(String message)=>ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(message)));
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:s,builder:(context,_)=>Scaffold(appBar:AppBar(title:const Row(children:[Icon(Icons.shield_outlined,color:mint), SizedBox(width:8), Text('ARK',style:TextStyle(fontWeight:FontWeight.w900,letterSpacing:3))]), actions:[Padding(padding:const EdgeInsets.only(right:18),child:Text(s.lowPower?'LOW POWER':'LOCAL',style:const TextStyle(color:mint,fontWeight:FontWeight.w600,fontSize:12)))]),body:SafeArea(child:SingleChildScrollView(padding:const EdgeInsets.fromLTRB(18,8,18,24),child: switch(tab){0=>home(),1=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[heading('Everyday tools'),tileGrid([notesTile(),tasksTile(),calcTile(),convertTile(),calendarTile(),libraryTile(),clockTile(),mapTile()])]),2=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[heading('Preparedness'),tileGrid([suppliesTile(),profileTile(),knowledgeTile(),aiTile()])]),_=>settings()})),bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:(v)=>setState(()=>tab=v),destinations:const [NavigationDestination(icon:Icon(Icons.home_outlined),label:'Home'),NavigationDestination(icon:Icon(Icons.widgets_outlined),label:'Tools'),NavigationDestination(icon:Icon(Icons.shield_outlined),label:'Prepare'),NavigationDestination(icon:Icon(Icons.settings_outlined),label:'Settings')])));
}

class Records extends StatelessWidget {
  const Records({super.key, required this.store,required this.kind});
  final ArkStore store; final String kind;
  List<Map<String,dynamic>> get items => switch(kind){'notes'=>store.notes,'tasks'=>store.tasks,_=>store.supplies};
  String get singular=>switch(kind){'notes'=>'note','tasks'=>'task',_=>'supply'};
  Future<void> edit(BuildContext context,[Map<String,dynamic>? old]) async {
    final result=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>RecordEditor(kind:kind,existing:old));
    if(result==null||!context.mounted)return;
    if(old==null){items.add({'id':store.nextId,...result});}else{old.addAll(result);}
    try{await store.save();}catch(e){if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Save failed: $e')));}
  }
  Future<void> delete(BuildContext context,Map<String,dynamic> item) async {
    final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text('Delete $singular?'),content:const Text('This removes the item from this device.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Delete'))]));
    if(ok==true){items.remove(item); await store.save();}
  }
  @override Widget build(BuildContext context)=>ListenableBuilder(listenable:store,builder:(context,_)=>Scaffold(body:items.isEmpty?Center(child:Padding(padding:const EdgeInsets.all(28),child:Column(mainAxisSize:MainAxisSize.min,children:[Icon(kind=='notes'?Icons.edit_note:kind=='tasks'?Icons.checklist:Icons.inventory_2_outlined,color:mint,size:48),const SizedBox(height:12),Text('No ${kind=='supplies'?'supplies':kind} yet',style:Theme.of(context).textTheme.titleLarge),const SizedBox(height:8),Text('Add your first $singular to get started.')]))):ListView.separated(padding:const EdgeInsets.fromLTRB(16,12,16,96),itemCount:items.length,separatorBuilder:(_,__)=>const SizedBox(height:8),itemBuilder:(context,index){final item=items[index];return Card(child:ListTile(leading:kind=='tasks'?Checkbox(value:item['done']==true,onChanged:(v)async{item['done']=v??false;await store.save();}):Icon(kind=='notes'?Icons.description_outlined:Icons.inventory_2_outlined,color:mint),title:Text((kind=='supplies'?item['name']:item['title']) as String,style:kind=='tasks'&&item['done']==true?const TextStyle(decoration:TextDecoration.lineThrough):null),subtitle:kind=='tasks'?null:Text(kind=='notes'?item['body'] as String:'${item['quantity']} ${item['unit']}${(item['expiry'] as String).isEmpty?'':' · expires ${item['expiry']}'}',maxLines:2,overflow:TextOverflow.ellipsis),onTap:()=>edit(context,item),trailing:IconButton(tooltip:'Delete $singular',onPressed:()=>delete(context,item),icon:const Icon(Icons.delete_outline))));}),floatingActionButton:FloatingActionButton.extended(onPressed:()=>edit(context),icon:const Icon(Icons.add),label:Text('Add $singular'))));
}

class RecordEditor extends StatefulWidget {
  const RecordEditor({super.key,required this.kind,this.existing});
  final String kind; final Map<String,dynamic>? existing;
  @override State<RecordEditor> createState()=>_RecordEditorState();
}
class _RecordEditorState extends State<RecordEditor> {
  final form=GlobalKey<FormState>();
  late final TextEditingController title,body,quantity,unit,expiry;
  @override void initState(){super.initState();final e=widget.existing??{};title=TextEditingController(text:(e['title']??e['name']??'').toString());body=TextEditingController(text:(e['body']??'').toString());quantity=TextEditingController(text:(e['quantity']??'1').toString());unit=TextEditingController(text:(e['unit']??'items').toString());expiry=TextEditingController(text:(e['expiry']??'').toString());}
  @override void dispose(){for(final c in [title,body,quantity,unit,expiry]){c.dispose();}super.dispose();}
  @override Widget build(BuildContext context)=>AlertDialog(title:Text(widget.existing==null?'Add item':'Edit item'),content:SingleChildScrollView(child:Form(key:form,child:Column(mainAxisSize:MainAxisSize.min,children:[TextFormField(controller:title,autofocus:true,decoration:InputDecoration(labelText:widget.kind=='supplies'?'Item name':'Title'),validator:(v)=>v==null||v.trim().isEmpty?'Required':null),if(widget.kind=='notes')... [const SizedBox(height:12),TextFormField(controller:body,decoration:const InputDecoration(labelText:'Note'),minLines:3,maxLines:8)],if(widget.kind=='supplies')...[const SizedBox(height:12),TextFormField(controller:quantity,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Quantity'),validator:(v){final n=double.tryParse(v??'');return n==null||!n.isFinite||n<0?'Enter a valid nonnegative quantity':null;}),const SizedBox(height:12),TextFormField(controller:unit,decoration:const InputDecoration(labelText:'Unit (e.g. litres, tins)')),const SizedBox(height:12),TextFormField(controller:expiry,readOnly:true,decoration:InputDecoration(labelText:'Expiry (optional)',suffixIcon:IconButton(icon:const Icon(Icons.clear),onPressed:()=>expiry.clear())),onTap:()async{final now=DateTime.now();final min=DateTime(1900),max=DateTime(2200);final chosen=DateTime.tryParse(expiry.text)??now;final d=await showDatePicker(context:context,initialDate:chosen.isBefore(min)||chosen.isAfter(max)?now:chosen,firstDate:min,lastDate:max);if(d!=null&&mounted)expiry.text=d.toIso8601String().substring(0,10);})]]))),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),FilledButton(onPressed:(){if(!form.currentState!.validate())return;final Map<String,dynamic> result=switch(widget.kind){'notes'=>{'title':title.text.trim(),'body':body.text},'tasks'=>{'title':title.text.trim(),'done':widget.existing?['done']??false},_=>{'name':title.text.trim(),'quantity':double.parse(quantity.text),'unit':unit.text.trim(),'expiry':expiry.text}};Navigator.pop(context,result);},child:const Text('Save'))]);
}

class Profile extends StatefulWidget {const Profile({super.key,required this.store});final ArkStore store;@override State<Profile> createState()=>_ProfileState();}
class _ProfileState extends State<Profile> {
  late final Map<String,TextEditingController> fields;
  @override void initState(){super.initState();fields={for(final e in widget.store.profile.entries)e.key:TextEditingController(text:e.value)};}
  @override void dispose(){for(final c in fields.values){c.dispose();}super.dispose();}
  @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(18),children:[const Text('Store details you may need during an emergency. This prototype does not encrypt these fields. Only add information you are comfortable keeping locally.'),const SizedBox(height:20),for(final e in {'name':'Name','contact':'Emergency contact and phone number','medical':'Medical information / allergies'}.entries)...[TextField(controller:fields[e.key],decoration:InputDecoration(labelText:e.value),maxLines:e.key=='medical'?5:1),const SizedBox(height:14)],FilledButton(onPressed:()async{widget.store.profile={for(final e in fields.entries)e.key:e.value.text};await widget.store.save();if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Profile saved locally.')));},child:const Text('Save profile'))]);
}

class CalculatorPanel extends StatefulWidget {const CalculatorPanel({super.key});@override State<CalculatorPanel> createState()=>_CalculatorPanelState();}
class _CalculatorPanelState extends State<CalculatorPanel> {
  final a=TextEditingController(),b=TextEditingController();String op='+', result='—';
  @override void dispose(){a.dispose();b.dispose();super.dispose();}
  void run(){try{final x=double.parse(a.text),y=double.parse(b.text);setState(()=>result=formatNumber(calculate(x,y,op)));}catch(_){setState(()=>result='Enter valid numbers; cannot divide by zero.');}}
  @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(18),children:[Card(child:Padding(padding:const EdgeInsets.all(24),child:Text(result,style:const TextStyle(fontSize:30,fontWeight:FontWeight.bold,color:mint)))),const SizedBox(height:16),TextField(controller:a,keyboardType:const TextInputType.numberWithOptions(decimal:true,signed:true),decoration:const InputDecoration(labelText:'First number')),const SizedBox(height:12),SegmentedButton<String>(segments:const [ButtonSegment(value:'+',label:Text('+')),ButtonSegment(value:'−',label:Text('−')),ButtonSegment(value:'×',label:Text('×')),ButtonSegment(value:'÷',label:Text('÷'))],selected:{op},onSelectionChanged:(v)=>setState(()=>op=v.first)),const SizedBox(height:12),TextField(controller:b,keyboardType:const TextInputType.numberWithOptions(decimal:true,signed:true),decoration:const InputDecoration(labelText:'Second number'),onSubmitted:(_)=>run()),const SizedBox(height:14),FilledButton(onPressed:run,child:const Text('Calculate'))]);
}

class ConverterPanel extends StatefulWidget {const ConverterPanel({super.key});@override State<ConverterPanel> createState()=>_ConverterPanelState();}
class _ConverterPanelState extends State<ConverterPanel> {
  final value=TextEditingController(text:'1');String category='Distance',from='km',to='mi';
  @override void dispose(){value.dispose();super.dispose();}
  String get result {try{return '${formatNumber(convert(double.parse(value.text),category,from,to))} $to';}catch(_){return 'Enter a valid value';}}
  Widget dropdown(String label,String current,Iterable<String> values,ValueChanged<String?> changed)=>DropdownButtonFormField<String>(value:current,decoration:InputDecoration(labelText:label),items:values.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:changed);
  @override Widget build(BuildContext context)=>ListView(padding:const EdgeInsets.all(18),children:[Card(child:Padding(padding:const EdgeInsets.all(24),child:Text(result,style:const TextStyle(fontSize:30,fontWeight:FontWeight.bold,color:mint)))),const SizedBox(height:18),dropdown('Category',category,units.keys,(v)=>setState((){category=v!;from=units[v]!.keys.first;to=units[v]!.keys.elementAt(1);})),const SizedBox(height:12),TextField(controller:value,decoration:const InputDecoration(labelText:'Value'),keyboardType:const TextInputType.numberWithOptions(decimal:true,signed:true),onChanged:(_)=>setState((){})),const SizedBox(height:12),dropdown('From',from,units[category]!.keys,(v)=>setState(()=>from=v!)),const SizedBox(height:12),dropdown('To',to,units[category]!.keys,(v)=>setState(()=>to=v!))]);
}
