import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'ai_model.dart';
import 'ai_retrieval.dart';
import 'knowledge_panel.dart';

const diagnosticsChannel=MethodChannel('ark/ai');
const benchmarkQuestion='How many blankets are in the Atlas crate?';
const benchmarkSources=<Map<String,dynamic>>[{'id':1,'title':'Fictional inventory example','excerpt':'The fictional Atlas crate contains seven blankets and two mugs.'}];

bool benchmarkAnswerPasses(String answer)=>RegExp(r'\b(seven|7)\b',caseSensitive:false).hasMatch(answer)&&validSourceNumbers(answer,1);
String formatMiB(num? bytes)=>bytes==null?'Unavailable':'${(bytes/1048576).toStringAsFixed(0)} MiB';
String formatDuration(num? ms)=>ms==null?'Unavailable':'${(ms/1000).toStringAsFixed(2)} s';
String formatValue(num? n,String unit,[int decimals=1])=>n==null?'Unavailable':'${n.toStringAsFixed(decimals)}$unit';
String thermalLabel(int? status)=>switch(status){0=>'None',1=>'Light',2=>'Moderate',3=>'Severe',4=>'Critical',5=>'Emergency',6=>'Shutdown',_=>'Unavailable'};

class AiDiagnostics extends StatefulWidget {
  const AiDiagnostics({super.key,required this.spec,required this.installed,required this.lowPower});
  final AiModelSpec spec; final bool installed,lowPower;
  @override State<AiDiagnostics> createState()=>_AiDiagnosticsState();
}
class _AiDiagnosticsState extends State<AiDiagnostics> with WidgetsBindingObserver {
  Map<String,dynamic> device={},report={};
  bool busy=false,cancelled=false;
  String status='',retrieval='';
  int? lookupMs;
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);refresh();}
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);if(busy)unawaited(diagnosticsChannel.invokeMethod('cancel').catchError((_)=>null));super.dispose();}
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(busy&&(state==AppLifecycleState.paused||state==AppLifecycleState.detached))cancel();}
  Future<void> refresh()async{
    try{final r=await diagnosticsChannel.invokeMapMethod<String,dynamic>('status')??{};if(mounted)setState(()=>device=r);}
    catch(e){if(mounted)setState(()=>status='Device diagnostics unavailable: $e');}
  }
  Future<void> runLookup()async{
    if(busy)return;
    setState((){busy=true;cancelled=false;status='Checking local library…';});
    final timer=Stopwatch()..start();
    try{
      await ensureStarterInstalled();
      final rows=rankReferences(await knowledgeRows('retrieve',{'query':'drinking water'}),['drinking','water']);
      final found=rows.any((a)=>a['title']=='Safe drinking water during an outage');
      if(mounted&&!cancelled)setState((){retrieval=found?'PASS — starter reference found':'CHECK — expected starter reference not found';lookupMs=timer.elapsedMilliseconds;status='';});
    }catch(e){if(mounted)setState(()=>status='Lookup failed: $e');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> runBenchmark()async{
    if(busy||!widget.installed||device['available']!=true)return;
    setState((){busy=true;cancelled=false;report={};status='Running a fixed local test…';});
    try{
      final r=await diagnosticsChannel.invokeMapMethod<String,dynamic>('generate',{'prompt':buildGroundedPrompt(benchmarkQuestion,benchmarkSources),'model':widget.spec.id,'tokens':64,'threads':widget.lowPower?1:2,'benchmark':true})??{};
      if(mounted&&!cancelled)setState((){report=r;status='Benchmark completed.';});
    }catch(e){if(mounted)setState(()=>status=cancelled?'Benchmark cancelled.':'Benchmark failed: $e');}
    finally{if(mounted){setState(()=>busy=false);await refresh();}}
  }
  Future<void> cancel()async{cancelled=true;try{await diagnosticsChannel.invokeMethod('cancel');}catch(_){}if(mounted)setState(()=>status='Stopping…');}
  List<(String,String)> get reportRows{
    final before=Map<String,dynamic>.from(report['before'] as Map? ?? {});
    final after=Map<String,dynamic>.from(report['after'] as Map? ?? {});
    final tokens=report['outputTokens'] as num?,ms=report['decodeMs'] as num?;
    final chargeBefore=before['chargeMicroAh'] as num?,chargeAfter=after['chargeMicroAh'] as num?;
    return [
      ('Total wall time',formatDuration(report['elapsedMs'] as num?)),
      ('Load & setup',formatDuration(report['loadMs'] as num?)),
      ('Prompt evaluation',formatDuration(report['prefillMs'] as num?)),
      ('Generation',formatDuration(ms)),
      ('Input / output tokens','${report['inputTokens']??'—'} / ${tokens??'—'}'),
      ('Generation rate',tokens!=null&&ms!=null&&ms>0?'${(tokens*1000/ms).toStringAsFixed(1)} tokens/s':'Unavailable'),
      ('Sampled process memory peak',formatMiB((report['sampledPeakPssKb'] as num?)==null?null:(report['sampledPeakPssKb'] as num)*1024)),
      ('Battery before / after','${formatValue(before['batteryPercent'] as num?,'%')} / ${formatValue(after['batteryPercent'] as num?,'%')}'),
      ('Battery temperature before / after','${formatValue(before['batteryTemperatureC'] as num?,' °C')} / ${formatValue(after['batteryTemperatureC'] as num?,' °C')}'),
      ('Charge-counter change',chargeBefore!=null&&chargeAfter!=null&&before['charging']!=true&&after['charging']!=true?'${((chargeBefore-chargeAfter)/1000).toStringAsFixed(2)} mAh (whole device)':'Unavailable / plugged in'),
      ('Thermal state after',thermalLabel(after['thermalStatus'] as int?)),
      ('CPU threads','${report['threads']??'—'}'),
    ];
  }
  Future<void> copyReport()async{
    final lines=['ARK local diagnostics',widget.spec.name,'Reference lookup: $retrieval',if(lookupMs!=null)'Lookup: $lookupMs ms',if(report.isNotEmpty)...reportRows.map((r)=>'${r.$1}: ${r.$2}'),if(report.isNotEmpty)'Fixed test answer: ${report['answer']}'];
    await Clipboard.setData(ClipboardData(text:lines.join('\n')));
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Diagnostics copied. No chat history included.')));
  }
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('AI diagnostics'),actions:[IconButton(tooltip:'Refresh device readings',onPressed:busy?null:refresh,icon:const Icon(Icons.refresh))]),body:ListView(padding:const EdgeInsets.all(14),children:[
    Text(widget.spec.name,style:Theme.of(context).textTheme.titleLarge),
    const Text('Tests run locally. To verify offline operation, enable airplane mode and turn Wi-Fi off yourself, after installing the model.'),
    const SizedBox(height:12),
    Card(child:Column(children:[
      ListTile(title:const Text('Native engine'),trailing:Text(device['available']==true?'Available':'Not available')),
      ListTile(title:const Text('Installed RAM'),trailing:Text(formatMiB(device['ramBytes'] as num?))),
      ListTile(title:const Text('Available RAM'),trailing:Text(formatMiB(device['availableRamBytes'] as num?))),
      ListTile(title:const Text('Free storage'),trailing:Text(formatMiB(device['freeBytes'] as num?))),
      ListTile(title:const Text('Battery'),trailing:Text(formatValue(device['batteryPercent'] as num?,'%'))),
      ListTile(title:const Text('Battery temperature'),trailing:Text(formatValue(device['batteryTemperatureC'] as num?,' °C'))),
      ListTile(title:const Text('Thermal state'),trailing:Text(thermalLabel(device['thermalStatus'] as int?))),
    ])),
    const SizedBox(height:10),
    OutlinedButton(onPressed:busy?null:runLookup,child:const Text('Test offline reference search')),
    if(retrieval.isNotEmpty)Text('$retrieval · $lookupMs ms'),
    FilledButton(onPressed:busy||!widget.installed||device['available']!=true?null:runBenchmark,child:const Text('Run local AI benchmark')),
    if(!widget.installed)const Text('Install the selected model first to test generation. Reference lookup needs no model.'),
    if(busy)...[const LinearProgressIndicator(),TextButton(onPressed:cancel,child:const Text('Cancel'))],
    if(status.isNotEmpty)Text(status),
    if(report.isNotEmpty)...[
      const SizedBox(height:12),Text('Fixed answer check',style:Theme.of(context).textTheme.titleLarge),
      Text(benchmarkAnswerPasses((report['answer']??'').toString())?'PASS — expected quantity and valid citation detected':'CHECK — expected quantity or citation not detected'),
      SelectableText((report['answer']??'').toString()),
      const Text('Checks one fictional fact and citation format only; does not establish general accuracy.'),
      const SizedBox(height:10),
      for(final r in reportRows)ListTile(dense:true,title:Text(r.$1),subtitle:Text(r.$2)),
      const Text('Memory peak is sampled once per second and can miss short spikes. Battery readings cover the whole phone, may be noisy, and do not isolate AI use.'),
    ],
    if(report.isNotEmpty||retrieval.isNotEmpty)OutlinedButton.icon(onPressed:busy?null:copyReport,icon:const Icon(Icons.copy),label:const Text('Copy diagnostics')),
  ]));
}
