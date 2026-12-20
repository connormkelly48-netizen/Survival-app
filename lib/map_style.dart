import 'dart:convert';
import 'dart:io';
import 'map_pack.dart';
import 'navigation_model.dart';

// Local-only style. Vector geometry is rendered at the current display resolution.
String worldStyle(Directory data,{File? pack,MapPackInfo? info,NavigationData? navigation}) {
  String local(String file)=>File('${data.path}/$file').uri.toString();
  final sources=<String,dynamic>{
    'countries':{'type':'geojson','data':local('countries.geojson'),'maxzoom':12},
    'cities':{'type':'geojson','data':local('cities.geojson'),'maxzoom':12},
    'lakes':{'type':'geojson','data':local('lakes.geojson'),'maxzoom':12},
  };
  final layers=<Map<String,dynamic>>[
    {'id':'ocean','type':'background','paint':{'background-color':'#142c3d'}},
    {'id':'countries-fill','type':'fill','source':'countries','paint':{'fill-color':'#34493e'}},
    {'id':'countries-border','type':'line','source':'countries','paint':{'line-color':'#758c7e','line-width':0.65}},
    {'id':'lakes','type':'fill','source':'lakes','paint':{'fill-color':'#244c68'}},
  ];
  if(pack!=null&&info!=null) {
    sources['detail']={'type':'vector','url':'pmtiles://${pack.uri}','attribution':'© OpenStreetMap contributors · Protomaps (ODbL)'};
    void layer(String name,String sourceLayer,String type,Map<String,dynamic> paint,{Map<String,dynamic>? layout,num? minzoom,dynamic filter}){
      if(!info.layers.contains(sourceLayer))return;
      layers.add({'id':name,'source':'detail','source-layer':sourceLayer,'type':type,'paint':paint,if(layout!=null)'layout':layout,if(minzoom!=null)'minzoom':minzoom,if(filter!=null)'filter':filter});
    }
    layer('earth-detail','earth','fill',{'fill-color':'#34493e'});
    layer('landcover','landcover','fill',{'fill-color':['match',['get','kind'],'forest','#264336','grassland','#43573e','farmland','#50573e','urban_area','#4a4b46','#364940'],'fill-opacity':0.8});
    layer('landuse','landuse','fill',{'fill-color':['match',['get','kind'],'forest','#284c38','park','#355b42','grass','#476044','industrial','#544d48','residential','#484a44','#384d3f'],'fill-opacity':0.7},minzoom:8);
    layer('water','water','fill',{'fill-color':'#244c68'},filter:['==',['geometry-type'],'Polygon']);
    layer('water-lines','water','line',{'line-color':'#326681','line-width':1.2},filter:['==',['geometry-type'],'LineString']);
    layer('boundaries','boundaries','line',{'line-color':'#87988d','line-width':0.8,'line-dasharray':[3,2]});
    layer('building-fill','buildings','fill',{'fill-color':'#728177','fill-outline-color':'#46584d'},minzoom:13);
    layer('road-outline','roads','line',{'line-color':'#1c2922','line-width':['interpolate',['linear'],['zoom'],5,0.6,10,2,15,7,20,20]},layout:{'line-cap':'round','line-join':'round'});
    layer('road-lines','roads','line',{'line-color':['match',['get','kind'],'highway','#deb980','major_road','#d4c6a9','minor_road','#a3aaa1','path','#8c9d87','rail','#827a86','#929e91'],'line-width':['interpolate',['linear'],['zoom'],5,0.3,10,1,15,4,20,15]},layout:{'line-cap':'round','line-join':'round'});
    layer('road-names','roads','symbol',{'text-color':'#efeee7','text-halo-color':'#27302a','text-halo-width':1.2},minzoom:12,layout:{'symbol-placement':'line','text-field':['coalesce',['get','name:en'],['get','name'],''],'text-font':['Noto Sans Regular'],'text-size':11,'text-max-angle':40});
    layer('place-names','places','symbol',{'text-color':'#ffffff','text-halo-color':'#20352b','text-halo-width':1.4},minzoom:4,layout:{'text-field':['coalesce',['get','name:en'],['get','name'],''],'text-font':['Noto Sans Regular'],'text-size':['interpolate',['linear'],['zoom'],4,11,14,15],'text-padding':3});
    layer('poi-names','pois','symbol',{'text-color':'#bfddc5','text-halo-color':'#20352b','text-halo-width':1.2},minzoom:14,layout:{'text-field':['coalesce',['get','name:en'],['get','name'],''],'text-font':['Noto Sans Regular'],'text-size':11});
  }
  layers.addAll([
    {'id':'country-labels','type':'symbol','source':'countries','maxzoom':5.5,'layout':{'text-field':['get','name'],'text-font':['Noto Sans Regular'],'text-size':['interpolate',['linear'],['zoom'],1,10,5,14],'text-max-width':8},'paint':{'text-color':'#e0e9db','text-halo-color':'#213f33','text-halo-width':1.5}},
    {'id':'cities-dot','type':'circle','source':'cities','minzoom':3.5,'maxzoom':11,'filter':['<=',['get','rank'],5],'paint':{'circle-radius':2,'circle-color':'#dce4d0','circle-stroke-color':'#293f34','circle-stroke-width':0.5}},
    {'id':'city-labels','type':'symbol','source':'cities','minzoom':3.5,'maxzoom':11,'filter':['<=',['get','rank'],5],'layout':{'text-field':['get','name'],'text-font':['Noto Sans Regular'],'text-size':11,'text-offset':[0,0.7],'text-anchor':'top'},'paint':{'text-color':'#dfe9df','text-halo-color':'#213b2d','text-halo-width':1.2}},
    {'id':'city-labels-local','type':'symbol','source':'cities','minzoom':6,'maxzoom':12,'filter':['>',['get','rank'],5],'layout':{'text-field':['get','name'],'text-font':['Noto Sans Regular'],'text-size':11},'paint':{'text-color':'#dfe9df','text-halo-color':'#213b2d','text-halo-width':1.2}},
  ]);
  if(navigation!=null){
    sources['navigation']={'type':'geojson','data':navigation.geojson};
    layers.addAll([
      {'id':'planned-route','type':'line','source':'navigation','filter':['==',['geometry-type'],'LineString'],'paint':{'line-color':'#ffd37a','line-width':4,if(navigation.routeMode.startsWith('Direct'))'line-dasharray':[2,2]}},
      {'id':'waypoints','type':'circle','source':'navigation','filter':['==',['geometry-type'],'Point'],'paint':{'circle-radius':6,'circle-color':'#9ce4ad','circle-stroke-width':2,'circle-stroke-color':'#142c3d'}},
      {'id':'waypoint-names','type':'symbol','source':'navigation','filter':['==',['geometry-type'],'Point'],'layout':{'text-font':['Noto Sans Regular'],'text-field':['get','name'],'text-offset':[0,1.1],'text-anchor':'top','text-size':12},'paint':{'text-color':'#f9f9e9','text-halo-color':'#1c2922','text-halo-width':1.5}}
    ]);
  }
  final glyphBase=Directory('${data.path}/fonts').uri.toString();
  return jsonEncode({'version':8,'name':'ARK offline world','glyphs':'$glyphBase{fontstack}/{range}.pbf','sources':sources,'layers':layers});
}
