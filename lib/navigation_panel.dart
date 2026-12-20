import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'navigation_model.dart';

List<NavPoint> computeWalk(List<dynamic> args)=>WalkingGraph.decode(args[0] as String).plan(NavPoint.decode(args[1]),NavPoint.decode(args[2]));

class NavigationPanel extends StatefulWidget {
  const NavigationPanel({super.key,required this.data,required this.directory,required this.center});
  final NavigationData data;final Directory directory;final NavPoint center;
  @override State<NavigationPanel> createState()=>_NavigationPanelState();
}
class _NavigationPanelState extends State<NavigationPanel> {
  static const channel=MethodChannel('ark/navigation');
  Map<dynamic,dynamic> status={};Timer? timer;bool sensors=false,busy=false;
  String message='';int? terrain;int? selected;
  NavPoint? get gps=>status['lat'] is num&&status['lon'] is num&&status['gpsEnabled']==true&&status['permission']==true?NavPoint((status['lat'] as num).toDouble(),(status['lon'] as num).toDouble()):null;
  bool get recent=>gps!=null&&status['time'] is int&&DateTime.now().millisecondsSinceEpoch-(status['time'] as int)<30000;
  File get graph=>File('${widget.directory.path}/walking.graph.json');
  Future<void> save()async{await File('${widget.directory.path}/navigation.json').writeAsString(widget.data.encode(),flush:true);}
  void say(String s){if(mounted)setState(()=>message=s);}
  Future<void> start()async{try{await channel.invokeMethod('start');if(!mounted){await channel.invokeMethod('stop');return;}setState(()=>sensors=true);timer?.cancel();timer=Timer.periodic(const Duration(seconds:1),(_)=>poll());await poll();}catch(e){say('Sensors unavailable: $e');}}
  Future<void> poll()async{try{final result=await channel.invokeMapMethod('status');if(mounted&&result!=null)setState(()=>status=result);}catch(e){say('Sensor read failed: $e');}}
  Future<void> stop()async{timer?.cancel();await channel.invokeMethod('stop');if(mounted)setState((){sensors=false;status={};});}
  @override void dispose(){timer?.cancel();if(sensors)unawaited(channel.invokeMethod('stop').catchError((_)=>null));super.dispose();}
  Future<void> add(NavPoint point)async{
    final name=TextEditingController();String kind='General';
    final w=await showDialog<Waypoint>(context:context,builder:(c)=>StatefulBuilder(builder:(c,update)=>AlertDialog(title:const Text('Save waypoint'),content:Column(mainAxisSize:MainAxisSize.min,children:[TextField(controller:name,maxLength:80,decoration:const InputDecoration(labelText:'Name')),DropdownButton<String>(value:kind,items:['General','Water','Shelter','Medical','Supplies','Meeting point'].map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:(v)=>update(()=>kind=v!))]),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,Waypoint(name.text.trim().isEmpty?kind:name.text.trim(),kind,point)),child:const Text('Save'))])));
    name.dispose();if(w==null||!mounted)return;setState(()=>widget.data.waypoints.add(w));await save();
  }
  Future<void> importGraph()async{
    try{final result=await FilePicker.platform.pickFiles(type:FileType.any,withData:false);if(result==null)return;final p=result.files.single;if(p.path==null||p.size>25*1024*1024)throw const FormatException('Choose a local ARK graph up to 25 MB.');
      setState(()=>busy=true);final raw=await File(p.path!).readAsString();await compute(_validateGraph,raw);final tmp=File('${graph.path}.partial');await tmp.writeAsString(raw,flush:true);await tmp.rename(graph.path);say('Walking graph imported.');}
    catch(e){say('Graph import failed: $e');}finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> plan(NavPoint from,Waypoint target,bool road)async{
    setState(()=>busy=true);
    try{final route=road?await compute(computeWalk,[await graph.readAsString(),from.json,target.point.json]):[from,target.point];
      if(!mounted)return;
      setState((){widget.data.route=route;widget.data.routeMode=road?'Walking network route (snapped endpoints)':'Direct bearing — not a walkable route';message=road?'Network route calculated. Check access and conditions.':'Direct line only. It may cross unsafe or inaccessible terrain.';});await save();
    }catch(e){say('Route unavailable: $e');}finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> importHgt()async{
    try{final result=await FilePicker.platform.pickFiles(type:FileType.any,withData:false);if(result==null)return;final p=result.files.single;final name=p.name.toUpperCase().replaceFirst('.HGT','.hgt');if(p.path==null||!RegExp(r'^[NS][0-9]{2}[EW][0-9]{3}\.hgt$').hasMatch(name)||!(p.size==1201*1201*2||p.size==3601*3601*2))throw const FormatException('Choose an uncompressed 1° SRTM .hgt tile.');await File(p.path!).copy('${widget.directory.path}/$name');say('Elevation tile imported.');}catch(e){say('Elevation import failed: $e');}
  }
  Future<void> elevation(NavPoint p)async{try{final v=await terrainElevation(File('${widget.directory.path}/${hgtName(p)}'),p);if(mounted)setState((){terrain=v;message=v==null?'No terrain sample. Import ${hgtName(p)}.':'Terrain sample: $v m (approximate).';});}catch(e){say('Elevation unavailable: $e');}}
  @override Widget build(BuildContext context){
    final p=gps,heading=status['heading'] as num?,to=selected!=null&&selected!<widget.data.waypoints.length?widget.data.waypoints[selected!]:null;
    return Scaffold(appBar:AppBar(title:const Text('Offline navigation')),body:ListView(padding:const EdgeInsets.all(16),children:[
      Text('GPS & compass',style:Theme.of(context).textTheme.titleLarge),
      Text(sensors?(status['permission']!=true?'Precise location permission required':status['gpsEnabled']!=true?'GPS disabled — turn on device location':recent?'Current satellite fix':'Waiting for a recent satellite fix'):'Sensors off — saves battery.'),
      if(p!=null)Text('${p.lat.toStringAsFixed(5)}, ${p.lon.toStringAsFixed(5)} • ±${status['accuracy']} m${recent?'':' (stale)'}'),
      if(status['altitude'] is num)Text('GPS altitude: ${(status['altitude'] as num).round()} m (ellipsoid; approximate)'),
      if(heading!=null)Row(children:[Transform.rotate(angle:-heading.toDouble()*3.14159265359/180,child:const Icon(Icons.navigation,size:48)),Text('${heading.round()}° magnetic north • hold phone flat')]),
      if(sensors&&heading==null)const Text('Compass waiting for sensor data or unavailable.'),
      FilledButton.tonal(onPressed:sensors?stop:start,child:Text(sensors?'Stop GPS & compass':'Enable GPS & compass')),
      if(recent)OutlinedButton(onPressed:()=>Navigator.pop(context,p),child:const Text('Centre map on GPS')),
      const Divider(),Text('Waypoints',style:Theme.of(context).textTheme.titleLarge),
      Wrap(spacing:8,children:[OutlinedButton(onPressed:()=>add(widget.center),child:const Text('Save map centre')),OutlinedButton(onPressed:recent?()=>add(p!):null,child:const Text('Save GPS'))]),
      for(int i=0;i<widget.data.waypoints.length;i++)ListTile(title:Text(widget.data.waypoints[i].name),subtitle:Text(widget.data.waypoints[i].kind),selected:selected==i,onTap:()=>setState(()=>selected=i),trailing:Row(mainAxisSize:MainAxisSize.min,children:[IconButton(tooltip:'Show on map',icon:const Icon(Icons.place),onPressed:()=>Navigator.pop(context,widget.data.waypoints[i].point)),IconButton(tooltip:'Delete waypoint',icon:const Icon(Icons.delete_outline),onPressed:()async{setState((){widget.data.waypoints.removeAt(i);selected=null;});await save();})])),
      if(to!=null)...[Text('Destination: ${to.name}'),Text('Direct distance from GPS or centre: ${(distance(recent?p!:widget.center,to.point)/1000).toStringAsFixed(2)} km • bearing ${bearing(recent?p!:widget.center,to.point).round()}° true'),OutlinedButton(onPressed:busy?null:()=>plan(recent?p!:widget.center,to,false),child:const Text('Plot direct bearing')),FilledButton(onPressed:busy?null:()=>plan(recent?p!:widget.center,to,true),child:const Text('Plan walking network route'))],
      const Divider(),Text('Route planning',style:Theme.of(context).textTheme.titleLarge),
      Text(widget.data.route.isEmpty?'No planned route':'${widget.data.routeMode}: ${(widget.data.routeDistance/1000).toStringAsFixed(2)} km'),
      OutlinedButton(onPressed:busy?null:importGraph,child:const Text('Import offline walking graph')),
      if(widget.data.route.isNotEmpty)...[OutlinedButton(onPressed:()=>Navigator.pop(context,widget.data.route.first),child:const Text('Show route on map')),TextButton(onPressed:()async{setState(()=>widget.data.route=[]);await save();},child:const Text('Clear route'))],
      const Text('Road/path routing requires a regional ARK walking graph; instructions in repository. Direct bearings do not account for obstacles.'),
      const Divider(),Text('Terrain elevation',style:Theme.of(context).textTheme.titleLarge),
      Text(terrain==null?'Import a local SRTM HGT tile to sample the terrain.':'Last sample: $terrain m'),
      OutlinedButton(onPressed:importHgt,child:const Text('Import elevation tile')),
      OutlinedButton(onPressed:()=>elevation(widget.center),child:const Text('Elevation at map centre')),
      if(recent)OutlinedButton(onPressed:()=>elevation(p!),child:const Text('Elevation at GPS')),
      if(busy)const LinearProgressIndicator(),
      if(message.isNotEmpty)Text(message),
    ]));
  }
}
int _validateGraph(String raw)=>WalkingGraph.decode(raw).nodes.length;
