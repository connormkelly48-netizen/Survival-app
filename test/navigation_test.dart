import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:ark_survival/navigation_model.dart';

void main(){
  test('distance, direction and coordinate guard',(){
    expect(distance(const NavPoint(0,0),const NavPoint(0,1)),closeTo(111195,2));
    expect(bearing(const NavPoint(0,0),const NavPoint(0,1)),90);
    expect(()=>NavPoint.decode([100,0]),throwsFormatException);
  });
  test('A-star respects directed connected edges',(){
    final graph=WalkingGraph.decode(jsonEncode({'format':'ark-walk-v1','nodes':[[0,0],[0,0.001],[0,0.002],[0.001,0]],'edges':[[0,1],[1,2]]}));
    expect(graph.plan(const NavPoint(0,0),const NavPoint(0,0.002)).length,3);
    expect(()=>graph.plan(const NavPoint(0,0.002),const NavPoint(0,0)),throwsFormatException);
  });
  test('waypoints and route survive serialization',(){
    final n=NavigationData(waypoints:[const Waypoint('Well','Water',NavPoint(53,-6))],route:[const NavPoint(53,-6),const NavPoint(53.01,-6)],routeMode:'Direct');
    final decoded=NavigationData.decode(n.encode());
    expect(decoded.waypoints.single.kind,'Water');
    expect(decoded.route.length,2);
    expect(decoded.geojson['features'],hasLength(2));
  });
  test('reads local HGT grid sample',()async{
    final d=await Directory.systemTemp.createTemp();addTearDown(()=>d.delete(recursive:true));
    final point=const NavPoint(53.5,-6.5);
    expect(hgtName(point),'N53W007.hgt');
    final file=File('${d.path}/${hgtName(point)}');
    final h=await file.open(mode:FileMode.write);
    await h.truncate(1201*1201*2);await h.setPosition((600*1201+600)*2);await h.writeFrom([0,123]);await h.close();
    expect(await terrainElevation(file,point),123);
  });
}
