import 'dart:async';
import 'package:flutter/material.dart';

String clockFormat(Duration duration,{bool tenths=false}) {
  final ms=duration.inMilliseconds.clamp(0, 359999999).toInt();
  final hours=ms~/3600000,minutes=(ms~/60000)%60,seconds=(ms~/1000)%60;
  String pad(int n)=>n.toString().padLeft(2,'0');
  return '${pad(hours)}:${pad(minutes)}:${pad(seconds)}${tenths?'.${(ms~/100)%10}':''}';
}
class ClockTools extends StatefulWidget {const ClockTools({super.key});@override State<ClockTools> createState()=>_ClockToolsState();}
class _ClockToolsState extends State<ClockTools> {
  final stopwatch=Stopwatch(),countdown=Stopwatch();
  Timer? pulse;
  int minutes=5,seconds=0;
  Duration target=const Duration(minutes:5);
  bool timerMode=true,finished=false;
  List<Duration> laps=[];
  Duration get remaining {final value=target-countdown.elapsed;return value.isNegative?Duration.zero:value;}
  @override void initState(){super.initState();pulse=Timer.periodic(const Duration(milliseconds:200),(_){if(!mounted)return;if(countdown.isRunning&&remaining==Duration.zero){countdown.stop();setState(()=>finished=true);ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Timer complete.')));}else if(countdown.isRunning||stopwatch.isRunning){setState((){});}});}
  @override void dispose(){pulse?.cancel();stopwatch.stop();countdown.stop();super.dispose();}
  void adjust(int m,int s){setState((){minutes=m;seconds=s;target=Duration(minutes:m,seconds:s);countdown.reset();finished=false;});}
  @override Widget build(BuildContext context){final running=timerMode?countdown.isRunning:stopwatch.isRunning;return ListView(padding:const EdgeInsets.all(18),children:[
    SegmentedButton<bool>(segments:const [ButtonSegment(value:true,label:Text('Timer')),ButtonSegment(value:false,label:Text('Stopwatch'))],selected:{timerMode},onSelectionChanged:(v)=>setState(()=>timerMode=v.first)),const SizedBox(height:18),
    Card(child:Padding(padding:const EdgeInsets.symmetric(vertical:30,horizontal:14),child:Column(children:[Text(timerMode?clockFormat(remaining):clockFormat(stopwatch.elapsed,tenths:true),style:Theme.of(context).textTheme.headlineLarge?.copyWith(fontFeatures:const []),textAlign:TextAlign.center),if(timerMode&&finished)const Text('Time is up')]))),const SizedBox(height:18),
    if(timerMode&&!running&&countdown.elapsed==Duration.zero)Row(children:[Expanded(child:DropdownButtonFormField<int>(value:minutes,decoration:const InputDecoration(labelText:'Minutes'),items:List.generate(121,(n)=>DropdownMenuItem(value:n,child:Text('$n'))),onChanged:(v)=>adjust(v!,seconds))),const SizedBox(width:12),Expanded(child:DropdownButtonFormField<int>(value:seconds,decoration:const InputDecoration(labelText:'Seconds'),items:List.generate(60,(n)=>DropdownMenuItem(value:n,child:Text('$n'))),onChanged:(v)=>adjust(minutes,v!)))]),const SizedBox(height:14),
    Row(children:[Expanded(child:FilledButton(onPressed:timerMode&&target==Duration.zero?null:()=>setState((){if(timerMode){if(countdown.isRunning){countdown.stop();}else{if(finished){countdown.reset();finished=false;}countdown.start();}}else{if(stopwatch.isRunning){stopwatch.stop();}else{stopwatch.start();}}}),child:Text(running?'Pause':'Start'))),const SizedBox(width:10),OutlinedButton(onPressed:()=>setState((){if(timerMode){countdown.stop();countdown.reset();finished=false;}else{stopwatch.stop();stopwatch.reset();laps.clear();}}),child:const Text('Reset'))]),
    if(!timerMode)...[const SizedBox(height:12),OutlinedButton(onPressed:stopwatch.isRunning?()=>setState(()=>laps.add(stopwatch.elapsed)):null,child:const Text('Lap')),for(var i=laps.length-1;i>=0;i--)ListTile(title:Text('Lap ${i+1}'),trailing:Text(clockFormat(laps[i]-(i==0?Duration.zero:laps[i-1]),tenths:true)))],
    const SizedBox(height:18),const Text('Timer and stopwatch work while this screen is open. They do not schedule system alarms or persist after the app closes.'),
  ]);}
}
