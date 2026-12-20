import 'package:flutter/material.dart';
import 'ark_store.dart';

DateTime dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);
bool sameDay(DateTime a, DateTime b) => dayOnly(a) == dayOnly(b);
DateTime monthStart(DateTime d) => DateTime(d.year, d.month);
List<DateTime> monthCells(DateTime date) {
  final first = monthStart(date);
  final start = DateTime(first.year, first.month, 2 - first.weekday);
  return List.generate(42, (i) => DateTime(start.year, start.month, start.day + i));
}
DateTime eventDate(Map<String, dynamic> e) => DateTime.parse(e['start'] as String);

class CalendarPanel extends StatefulWidget {
  const CalendarPanel({super.key, required this.store});
  final ArkStore store;
  @override
  State<CalendarPanel> createState() => _CalendarPanelState();
}

class _CalendarPanelState extends State<CalendarPanel> {
  late DateTime selected = dayOnly(DateTime.now());
  late DateTime month = monthStart(selected);
  ArkStore get store => widget.store;

  Future<void> edit([Map<String, dynamic>? existing]) async {
    final event = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => EventEditor(date: selected, existing: existing),
    );
    if (!mounted || event == null) return;
    final old = existing == null ? null : Map<String, dynamic>.from(existing);
    if (existing == null) {
      event['id'] = store.nextId;
      store.events.add(event);
    } else {
      existing.addAll(event);
    }
    try {
      await store.save();
      if (mounted) setState(() { selected = dayOnly(eventDate(event)); month = monthStart(selected); });
    } catch (e) {
      if (existing == null) { store.events.remove(event); } else { existing.addAll(old!); }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save event.')));
    }
  }

  Future<void> remove(Map<String,dynamic> event) async {
    final ok = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: const Text('Delete event?'), content: Text(event['title'] as String),
      actions: [TextButton(onPressed: () => Navigator.pop(c,false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(c,true), child: const Text('Delete'))],
    ));
    if (ok != true || !mounted) return;
    final index = store.events.indexOf(event);
    if (index < 0) return;
    store.events.removeAt(index);
    try { await store.save(); } catch (_) {
      store.events.insert(index,event);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not delete event.')));
    }
  }

  void shift(int offset) {
    final target = DateTime(month.year, month.month + offset);
    if (target.year < 1900 || target.year > 2200) return;
    setState(() { month = target; selected = target; });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: store, builder: (context, _) {
    final local = MaterialLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final days = monthCells(month);
    final dates = store.events.map(eventDate).map(dayOnly).toSet();
    final dayEvents = store.events.where((e) => sameDay(eventDate(e), selected)).toList()..sort((a,b) => eventDate(a).compareTo(eventDate(b)));
    final upcoming = store.events.where((e) => eventDate(e).isAfter(DateTime.now()) && !sameDay(eventDate(e), selected)).toList()..sort((a,b) => eventDate(a).compareTo(eventDate(b)));
    return Scaffold(
      body: ListView(padding: const EdgeInsets.fromLTRB(14,8,14,100), children: [
        Card(child: Padding(padding: const EdgeInsets.all(10), child: Column(children: [
          Row(children: [IconButton(tooltip:'Previous month',onPressed:()=>shift(-1),icon:const Icon(Icons.chevron_left)), Expanded(child:Text(local.formatMonthYear(month),textAlign:TextAlign.center,style:Theme.of(context).textTheme.titleLarge)), IconButton(tooltip:'Next month',onPressed:()=>shift(1),icon:const Icon(Icons.chevron_right))]),
          Row(children: ['M','T','W','T','F','S','S'].map((label)=>Expanded(child:Center(child:Text(label,style:Theme.of(context).textTheme.labelSmall)))).toList()),
          const SizedBox(height:8),
          GridView.count(crossAxisCount:7,shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),children:days.map((d){
            final active=sameDay(d,selected), today=sameDay(d,DateTime.now()), inMonth=d.month==month.month;
            return Semantics(label:local.formatFullDate(d),selected:active,button:true,child:InkWell(borderRadius:BorderRadius.circular(12),onTap:d.year<1900||d.year>2200?null:()=>setState((){selected=d;month=monthStart(d);}),child:Container(decoration:BoxDecoration(color:active?scheme.primary:null,borderRadius:BorderRadius.circular(12),border:today?Border.all(color:scheme.primary):null),child:Column(mainAxisAlignment:MainAxisAlignment.center,children:[Text('${d.day}',style:TextStyle(color:active?scheme.onPrimary:inMonth?scheme.onSurface:scheme.onSurfaceVariant,fontWeight:active?FontWeight.bold:null)),if(dates.contains(d)) Container(width:5,height:5,decoration:BoxDecoration(color:active?scheme.onPrimary:scheme.primary,shape:BoxShape.circle))]))));
          }).toList()),
          TextButton(onPressed:()=>setState((){selected=dayOnly(DateTime.now());month=monthStart(selected);}),child:const Text('Today')),
        ]))),
        const SizedBox(height:20), Text(local.formatFullDate(selected),style:Theme.of(context).textTheme.titleLarge),const SizedBox(height:8),
        if(dayEvents.isEmpty) const Padding(padding:EdgeInsets.symmetric(vertical:12),child:Text('No events on this day.')),
        for(final e in dayEvents) eventTile(e,local, false),
        const SizedBox(height:22),Text('Upcoming events',style:Theme.of(context).textTheme.titleLarge),const SizedBox(height:8),
        if(upcoming.isEmpty)const Text('No upcoming events.'),
        for(final e in upcoming.take(10)) eventTile(e,local,true),
        const SizedBox(height:14), const Text('Events are stored locally. Background alarms and notifications are not yet supported.'),
      ]),floatingActionButton:FloatingActionButton.extended(onPressed:()=>edit(),icon:const Icon(Icons.add),label:const Text('Add event')),
    );
  });
  Widget eventTile(Map<String,dynamic> e,MaterialLocalizations local,bool date) {
    final start=eventDate(e);final note=e['note'] as String;
    final time=local.formatTimeOfDay(TimeOfDay.fromDateTime(start));
    return Padding(padding:const EdgeInsets.only(bottom:8),child:Card(child:ListTile(leading:const Icon(Icons.event_outlined),title:Text(e['title'] as String),subtitle:Text('${date?'${local.formatShortDate(start)} · ':''}$time${note.isEmpty?'':'\n$note'}',maxLines:3,overflow:TextOverflow.ellipsis),onTap:()=>edit(e),trailing:IconButton(tooltip:'Delete event',onPressed:()=>remove(e),icon:const Icon(Icons.delete_outline)))));
  }
}

class EventEditor extends StatefulWidget {
  const EventEditor({super.key,required this.date,this.existing});
  final DateTime date;
  final Map<String,dynamic>? existing;
  @override State<EventEditor> createState()=>_EventEditorState();
}
class _EventEditorState extends State<EventEditor> {
  late final title=TextEditingController(text:widget.existing?['title'] as String? ?? '');
  late final note=TextEditingController(text:widget.existing?['note'] as String? ?? '');
  late DateTime date=widget.existing==null?widget.date:eventDate(widget.existing!);
  late TimeOfDay time=widget.existing==null?TimeOfDay.now():TimeOfDay.fromDateTime(date);
  final form=GlobalKey<FormState>();
  @override void dispose(){title.dispose();note.dispose();super.dispose();}
  @override Widget build(BuildContext context)=>AlertDialog(title:Text(widget.existing==null?'New event':'Edit event'),content:SingleChildScrollView(child:Form(key:form,child:Column(mainAxisSize:MainAxisSize.min,children:[
    TextFormField(controller:title,autofocus:true,decoration:const InputDecoration(labelText:'Event title'),validator:(v)=>v==null||v.trim().isEmpty?'Enter a title':null),
    ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.calendar_today),title:Text(MaterialLocalizations.of(context).formatFullDate(date)),onTap:()async{final d=await showDatePicker(context:context,initialDate:date,firstDate:DateTime(1900),lastDate:DateTime(2200,12,31));if(d!=null&&mounted)setState(()=>date=d);}),
    ListTile(contentPadding:EdgeInsets.zero,leading:const Icon(Icons.schedule),title:Text(time.format(context)),onTap:()async{final t=await showTimePicker(context:context,initialTime:time);if(t!=null&&mounted)setState(()=>time=t);}),
    TextField(controller:note,decoration:const InputDecoration(labelText:'Details (optional)'),minLines:2,maxLines:4),
  ]))),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),FilledButton(onPressed:(){if(form.currentState!.validate())Navigator.pop(context,{'title':title.text.trim(),'note':note.text,'start':DateTime(date.year,date.month,date.day,time.hour,time.minute).toIso8601String()});},child:const Text('Save'))]);
}
