import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

class NavPoint {
  const NavPoint(this.lat,this.lon);
  final double lat,lon;
  factory NavPoint.decode(dynamic x) {
    if(x is! List||x.length!=2||x[0] is! num||x[1] is! num) throw const FormatException('Invalid coordinates.');
    final lat=(x[0] as num).toDouble(),lon=(x[1] as num).toDouble();
    if(!lat.isFinite||!lon.isFinite||lat.abs()>90||lon.abs()>180)throw const FormatException('Coordinates out of range.');
    return NavPoint(lat,lon);
  }
  List<double> get json=>[lat,lon];
  List<double> get geo=>[lon,lat];
}
double distance(NavPoint a,NavPoint b){
  const r=math.pi/180;
  final dlat=(b.lat-a.lat)*r,dlon=(b.lon-a.lon)*r;
  final h=math.pow(math.sin(dlat/2),2)+math.cos(a.lat*r)*math.cos(b.lat*r)*math.pow(math.sin(dlon/2),2);
  return 12742000*math.asin(math.sqrt(h.clamp(0,1)));
}
double bearing(NavPoint a,NavPoint b){
  const r=math.pi/180;
  final d=(b.lon-a.lon)*r;
  return (math.atan2(math.sin(d)*math.cos(b.lat*r),math.cos(a.lat*r)*math.sin(b.lat*r)-math.sin(a.lat*r)*math.cos(b.lat*r)*math.cos(d))/r+360)%360;
}
class Waypoint {
  const Waypoint(this.name,this.kind,this.point);
  final String name,kind;final NavPoint point;
  Map<String,dynamic> get json=>{'name':name,'kind':kind,'point':point.json};
  factory Waypoint.decode(Map x)=>Waypoint(x['name'] as String,x['kind'] as String,NavPoint.decode(x['point']));
}
class NavigationData {
  NavigationData({List<Waypoint>? waypoints,List<NavPoint>? route,this.routeMode=''}):waypoints=waypoints??[],route=route??[];
  final List<Waypoint> waypoints;
  List<NavPoint> route;
  String routeMode;
  String encode()=>jsonEncode({'waypoints':waypoints.map((w)=>w.json).toList(),'route':route.map((p)=>p.json).toList(),'mode':routeMode});
  factory NavigationData.decode(String s){final m=jsonDecode(s) as Map;return NavigationData(waypoints:(m['waypoints'] as List).map((w)=>Waypoint.decode(w as Map)).toList(),route:(m['route'] as List).map(NavPoint.decode).toList(),routeMode:m['mode'] as String? ?? '');}
  Map<String,dynamic> get geojson=>{'type':'FeatureCollection','features':[
    for(final w in waypoints){'type':'Feature','properties':{'name':w.name,'kind':w.kind},'geometry':{'type':'Point','coordinates':w.point.geo}},
    if(route.length>=2){'type':'Feature','properties':{'name':routeMode},'geometry':{'type':'LineString','coordinates':route.map((p)=>p.geo).toList()}}
  ]};
  double get routeDistance{double total=0;for(int i=1;i<route.length;i++){total+=distance(route[i-1],route[i]);}return total;}
}
class WalkingGraph {
  WalkingGraph(this.nodes,this.edges);
  final List<NavPoint> nodes;
  final List<List<int>> edges;
  factory WalkingGraph.decode(String raw){
    final m=jsonDecode(raw);
    if(m is! Map||m['format']!='ark-walk-v1'||m['nodes'] is! List||m['edges'] is! List)throw const FormatException('Choose an ARK walking graph.');
    final n=(m['nodes'] as List).map(NavPoint.decode).toList();
    if(n.isEmpty||n.length>300000)throw const FormatException('Graph must contain 1–300,000 nodes.');
    final e=List.generate(n.length,(_)=><int>[]);
    for(final edge in m['edges'] as List){
      if(edge is! List||edge.length!=2||edge[0] is! int||edge[1] is! int)throw const FormatException('Invalid graph edge.');
      final a=edge[0] as int,b=edge[1] as int;
      if(a<0||b<0||a>=n.length||b>=n.length||a==b)throw const FormatException('Invalid graph index.');
      e[a].add(b);
    }
    return WalkingGraph(n,e);
  }
  int nearest(NavPoint p){int best=-1;double d=500;for(int i=0;i<nodes.length;i++){final x=distance(p,nodes[i]);if(x<d){best=i;d=x;}}if(best<0)throw const FormatException('Point is more than 500 m from this routing network.');return best;}
  List<NavPoint> plan(NavPoint a,NavPoint b){
    final start=nearest(a),end=nearest(b);
    final scores=List<double>.filled(nodes.length,double.infinity),previous=List<int>.filled(nodes.length,-1);
    final queue=MinHeap();scores[start]=0;queue.push(start,distance(nodes[start],nodes[end]));
    while(queue.items.isNotEmpty){
      final entry=queue.pop(),u=entry.$1;
      if(entry.$2>scores[u]+distance(nodes[u],nodes[end])+0.00001)continue;
      if(u==end){final path=<NavPoint>[];for(int i=end;i>=0;i=previous[i]){path.add(nodes[i]);if(i==start)break;}return path.reversed.toList();}
      for(final v in edges[u]){final next=scores[u]+distance(nodes[u],nodes[v]);if(next<scores[v]){scores[v]=next;previous[v]=u;queue.push(v,next+distance(nodes[v],nodes[end]));}}
    }
    throw const FormatException('No connected walking route in this graph.');
  }
}
class MinHeap {
  final items=<(int,double)>[];
  void push(int n,double s){items.add((n,s));int i=items.length-1;while(i>0){final p=(i-1)~/2;if(items[p].$2<=s)break;items[i]=items[p];i=p;}items[i]=(n,s);}
  (int,double) pop(){final top=items.first,last=items.removeLast();if(items.isEmpty)return top;int i=0;while(i*2+1<items.length){int c=i*2+1;if(c+1<items.length&&items[c+1].$2<items[c].$2)c++;if(items[c].$2>=last.$2)break;items[i]=items[c];i=c;}items[i]=last;return top;}
}
String hgtName(NavPoint p){final lat=p.lat.floor(),lon=p.lon.floor();return '${lat<0?'S':'N'}${lat.abs().toString().padLeft(2,'0')}${lon<0?'W':'E'}${lon.abs().toString().padLeft(3,'0')}.hgt';}
Future<int?> terrainElevation(File file,NavPoint point)async{
  if(!await file.exists())return null;
  final length=await file.length(),n=math.sqrt(length/2).round();
  if((n!=1201&&n!=3601)||n*n*2!=length)throw const FormatException('Unsupported HGT grid.');
  final row=((1-(point.lat-point.lat.floor()))*(n-1)).round(),col=((point.lon-point.lon.floor())*(n-1)).round();
  final handle=await file.open();try{await handle.setPosition((row*n+col)*2);final b=await handle.read(2);final value=ByteData.sublistView(b).getInt16(0,Endian.big);return value==-32768?null:value;}finally{await handle.close();}
}
