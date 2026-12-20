import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:path_provider/path_provider.dart';
import 'map_pack.dart';
import 'map_style.dart';
import 'navigation_model.dart';
import 'navigation_panel.dart';

class WorldMapPanel extends StatefulWidget {
  const WorldMapPanel({super.key});
  @override State<WorldMapPanel> createState()=>_WorldMapPanelState();
}
class _WorldMapPanelState extends State<WorldMapPanel> {
  Directory? data,packDir,navDir;
  NavigationData navigation=NavigationData();
  File? pack;MapPackInfo? info;
  bool initialLoading=true,importing=false;
  String? error,style;
  MapLibreMapController? controller;
  CameraPosition camera=const CameraPosition(target:LatLng(15,0),zoom:1.0);
  int styleVersion=0;
  final cities=<Map<String,dynamic>>[];
  @override void initState(){super.initState();prepare();}
  Future<void> prepare() async {
    try {
      final storage=await getApplicationDocumentsDirectory();
      final mapDir=Directory('${storage.path}/world-v1');await mapDir.create(recursive:true);
      final downloads=Directory('${storage.path}/map-packs');await downloads.create(recursive:true);
      final nav=Directory('${storage.path}/navigation');await nav.create(recursive:true);
      final saved=File('${nav.path}/navigation.json');
      if(await saved.exists()){try{navigation=NavigationData.decode(await saved.readAsString());}catch(_){/* Keep map available. */}}
      final manifest=await AssetManifest.loadFromAssetBundle(rootBundle);
      final assets=manifest.listAssets().where((name)=>name.startsWith('assets/maps/')&&!name.endsWith('/')).toList();
      if(!assets.contains('assets/maps/countries.geojson'))throw StateError('Bundled world vectors are missing.');
      // Make the asset files visible to the native map renderer, including glyphs.
      for(final name in assets){
        final file=File('${mapDir.path}/${name.substring('assets/maps/'.length)}');
        if(await file.exists()&&await file.length()>0)continue;
        await file.parent.create(recursive:true);
        final bytes=await rootBundle.load(name);
        final temp=File('${file.path}.partial');
        await temp.writeAsBytes(bytes.buffer.asUint8List(bytes.offsetInBytes,bytes.lengthInBytes),flush:true);
        await temp.rename(file.path);
      }
      final c=jsonDecode(await File('${mapDir.path}/cities.geojson').readAsString()) as Map;
      cities.clear();
      for(final f in c['features'] as List){
        final properties=f['properties'] as Map, g=f['geometry'] as Map?;
        if(g==null||g['type']!='Point'||properties['name'] is! String)continue;
        final xy=g['coordinates'] as List;
        if(xy.length<2||xy[0] is! num||xy[1] is! num)continue;
        cities.add({'title':properties['name'],'lat':(xy[1] as num).toDouble(),'lon':(xy[0] as num).toDouble(),'rank':properties['rank']??9});
      }
      cities.sort((a,b)=>(a['rank'] as num).compareTo(b['rank'] as num));
      final imported=File('${downloads.path}/active.pmtiles');
      File? restored;MapPackInfo? restoredInfo;String? warning;
      if(await imported.exists()) {try{restoredInfo=await inspectMapPack(imported);restored=imported;}catch(_){warning='Saved detail archive could not be opened. The bundled world overview is still available.';}}
      if(!mounted)return;
      setState((){data=mapDir;packDir=downloads;navDir=nav;pack=restored;info=restoredInfo;style=worldStyle(mapDir,pack:restored,info:restoredInfo,navigation:navigation);initialLoading=false;error=warning;});
    }catch(e){if(mounted)setState((){error='Could not prepare offline map: $e';initialLoading=false;});}
  }
  void reloadStyle(){if(data==null)return;controller=null;style=worldStyle(data!,pack:pack,info:info,navigation:navigation);styleVersion++;}
  void message(String text){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text)));}
  Future<void> importPack() async {
    if(importing||packDir==null)return;
    if(pack!=null){final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Replace map archive?'),content:const Text('The currently imported copy will be replaced only after the new archive has been checked and copied. Keep your original archive separately.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Choose replacement'))]));if(yes!=true||!mounted)return;}
    setState(()=>importing=true);
    File? partial;
    try{
      final result=await FilePicker.platform.pickFiles(type:FileType.any,withData:false);
      if(result==null||!mounted)return;
      final picked=result.files.single;
      if(!picked.name.toLowerCase().endsWith('.pmtiles')||picked.path==null)throw const FormatException('Choose a local .pmtiles file.');
      final file=File(picked.path!);final checked=await inspectMapPack(file);
      final dest=File('${packDir!.path}/active.pmtiles');
      partial=File('${packDir!.path}/new.partial');
      if(await partial.exists())await partial.delete();
      // Moving a picker-created cache copy avoids duplicating huge archives. Never move a source outside the app cache.
      final cache=await getTemporaryDirectory();
      final cachedPath=await file.resolveSymbolicLinks(),cachePath=await cache.resolveSymbolicLinks();
      if(cachedPath.startsWith('$cachePath${Platform.pathSeparator}')){try{await file.rename(partial.path);}on FileSystemException{await file.copy(partial.path);}}else{await file.copy(partial.path);}
      if(await partial.length()!=picked.size&&picked.size>0)throw const FormatException('Incomplete archive copy.');
      await inspectMapPack(partial);
      if(!mounted)return;
      await partial.rename(dest.path); // POSIX atomic replacement; the old archive is retained until this succeeds.
      partial=null;
      if(!mounted)return;
      setState((){pack=dest;info=checked;error=null;reloadStyle();});
      message('Vector map archive ready offline.');
    }catch(e){message('Map import failed: $e');}finally{if(partial!=null&&await partial.exists()){try{await partial.delete();}catch(_){}}if(mounted)setState(()=>importing=false);}
  }
  Future<void> removePack() async {
    final old=pack;if(old==null||importing)return;
    final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Remove detailed map?'),content:const Text('This deletes the imported local copy. The bundled world overview remains.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Remove'))]));
    if(yes!=true||!mounted)return;
    try{await old.delete();if(mounted)setState((){pack=null;info=null;reloadStyle();});}catch(_){message('Could not remove the archive.');}
  }
  Future<void> showSearch() async {
    final city=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>PlaceFinder(cities:cities));
    if(city==null||!mounted)return;
    final target=LatLng((city['lat'] as num).toDouble(),(city['lon'] as num).toDouble());
    await controller?.animateCamera(CameraUpdate.newLatLngZoom(target,info==null?7:12));
  }
  Future<void> openNavigation() async {
    if(navDir==null)return;
    final current=controller?.cameraPosition??camera;
    final point=await Navigator.push<NavPoint>(context,MaterialPageRoute(builder:(_)=>NavigationPanel(data:navigation,directory:navDir!,center:NavPoint(current.target.latitude,current.target.longitude))));
    if(!mounted)return;
    if(point!=null)camera=CameraPosition(target:LatLng(point.lat,point.lon),zoom:info==null?9:15);
    setState(reloadStyle);
  }
  void reset()=>controller?.animateCamera(CameraUpdate.newCameraPosition(const CameraPosition(target:LatLng(15,0),zoom:1.0)));
  Future<void> archiveDetails() async {
    if(!mounted)return;
    await showDialog<void>(context:context,builder:(c)=>AlertDialog(title:const Text('Offline map data'),content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('A worldwide Natural Earth 1:10m vector overview is bundled. It stays sharp when enlarged, but does not contain every street. Import an OpenStreetMap-derived Protomaps v4 vector archive for additional detail.'),const SizedBox(height:12),
      if(info!=null)Text('Imported archive: zoom ${info!.minZoom}–${info!.maxZoom}. Beyond the source zoom, vectors remain crisp but no additional geometry exists. Coverage depends on the archive.'),
      const SizedBox(height:12),const Text('Full planet archives require substantial storage. Download an archive before losing internet access, then import it from local storage. A regional extract is smaller.'),const SizedBox(height:12),const SelectableText('https://docs.protomaps.com/basemaps/downloads'),const SizedBox(height:8),const Text('Map data: Natural Earth (public domain); optional Protomaps / © OpenStreetMap contributors (ODbL). Noto Sans glyphs: SIL Open Font License.'),
    ])),actions:[TextButton(onPressed:()=>Navigator.pop(c),child:const Text('Close'))]));
  }
  @override Widget build(BuildContext context){
    if(initialLoading)return const Center(child:Column(mainAxisSize:MainAxisSize.min,children:[CircularProgressIndicator(),SizedBox(height:12),Text('Preparing offline world map…')]));
    if(style==null)return Center(child:Padding(padding:const EdgeInsets.all(20),child:Column(mainAxisSize:MainAxisSize.min,children:[Text(error??'World map unavailable.'),TextButton(onPressed:(){setState(()=>initialLoading=true);prepare();},child:const Text('Retry'))])));
    return Column(children:[
      Material(color:Theme.of(context).colorScheme.surface,child:Padding(padding:const EdgeInsets.symmetric(horizontal:10,vertical:6),child:Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(info==null?'World overview':'Detailed vector archive',style:Theme.of(context).textTheme.titleSmall),Text(info==null?'Built in · offline':'Local · source zoom ${info!.minZoom}–${info!.maxZoom}',style:Theme.of(context).textTheme.bodySmall)])),IconButton(tooltip:'GPS, compass and routes',onPressed:openNavigation,icon:const Icon(Icons.explore)),IconButton(tooltip:'Find city',onPressed:showSearch,icon:const Icon(Icons.search)),PopupMenuButton<String>(tooltip:'Map files',onSelected:(v){if(v=='import'){importPack();}else if(v=='remove'){removePack();}else{archiveDetails();}},itemBuilder:(_)=>[PopupMenuItem(value:'import',enabled:!importing,child:Text(pack==null?'Import detailed PMTiles':'Replace map archive')),if(pack!=null)const PopupMenuItem(value:'remove',child:Text('Remove imported map')),const PopupMenuItem(value:'about',child:Text('Download & licensing info'))])]))),
      if(importing)const LinearProgressIndicator(),if(error!=null)Padding(padding:const EdgeInsets.all(8),child:Text(error!,style:Theme.of(context).textTheme.bodySmall)),
      Expanded(child:Stack(children:[Positioned.fill(child:MapLibreMap(key:ValueKey(styleVersion),styleString:style!,initialCameraPosition:camera,onMapCreated:(c)=>controller=c,trackCameraPosition:true,onCameraIdle:(){final p=controller?.cameraPosition;if(p!=null)camera=p;},minMaxZoomPreference:const MinMaxZoomPreference(0,22),tiltGesturesEnabled:false,compassEnabled:true,myLocationEnabled:false)),Positioned(right:12,bottom:22,child:Column(children:[FloatingActionButton.small(heroTag:'map-in',tooltip:'Zoom in',onPressed:()=>controller?.animateCamera(CameraUpdate.zoomIn()),child:const Icon(Icons.add)),const SizedBox(height:8),FloatingActionButton.small(heroTag:'map-out',tooltip:'Zoom out',onPressed:()=>controller?.animateCamera(CameraUpdate.zoomOut()),child:const Icon(Icons.remove)),const SizedBox(height:8),FloatingActionButton.small(heroTag:'map-world',tooltip:'World view',onPressed:reset,child:const Icon(Icons.public))]))])),
      Material(color:Theme.of(context).colorScheme.surface,child:Padding(padding:const EdgeInsets.fromLTRB(12,6,12,8),child:Text(pack==null?'Natural Earth · vector overview · not street-level navigation':'Natural Earth · Protomaps · © OpenStreetMap contributors (ODbL)',style:Theme.of(context).textTheme.bodySmall))),
    ]);
  }
}
class PlaceFinder extends StatefulWidget {
  const PlaceFinder({super.key,required this.cities});final List<Map<String,dynamic>> cities;
  @override State<PlaceFinder> createState()=>_PlaceFinderState();
}
class _PlaceFinderState extends State<PlaceFinder>{String query='';@override Widget build(BuildContext context){final results=widget.cities.where((c)=>(c['title'] as String).toLowerCase().contains(query.trim().toLowerCase())).take(40).toList();return AlertDialog(title:const Text('Find a city'),content:SizedBox(width:360,height:340,child:Column(children:[TextField(autofocus:true,decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'City name'),onChanged:(v)=>setState(()=>query=v)),const SizedBox(height:8),Expanded(child:results.isEmpty?const Center(child:Text('No city found in the overview index.')):ListView.builder(itemCount:results.length,itemBuilder:(c,i){final city=results[i];return ListTile(title:Text(city['title'] as String),subtitle:Text('${(city['lat'] as double).toStringAsFixed(2)}, ${(city['lon'] as double).toStringAsFixed(2)}'),onTap:()=>Navigator.pop(context,city));}))])),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel'))]);}}
