import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:ark_survival/map_pack.dart';
import 'package:ark_survival/map_style.dart';

void main() {
  test('bundled world style is local and uses vector geometry', () {
    final style=jsonDecode(worldStyle(Directory('/tmp/world'))) as Map;
    expect(style['version'],8);
    expect(style['glyphs'],startsWith('file:///'));
    final sources=style['sources'] as Map;
    expect(sources.keys,containsAll(['countries','cities','lakes']));
    for(final source in sources.values){
      expect(source['type'],'geojson');
      expect(source['data'],startsWith('file:///'));
    }
  });
  test('checks PMTiles header and uses local vector tile URL', () async {
    final dir=await Directory.systemTemp.createTemp();
    addTearDown(()=>dir.delete(recursive:true));
    final file=File('${dir.path}/test.pmtiles');
    final meta=utf8.encode(jsonEncode({'vector_layers':[for(final id in ['earth','water','roads']){'id':id}]}));
    final header=Uint8List(127);
    header.setRange(0,7,ascii.encode('PMTiles'));
    header[7]=3;header[97]=1;header[99]=1;header[100]=0;header[101]=15;
    final view=ByteData.sublistView(header);
    view.setUint64(24,127,Endian.little);view.setUint64(32,meta.length,Endian.little);
    await file.writeAsBytes([...header,...meta]);
    final info=await inspectMapPack(file);
    expect(info.maxZoom,15);
    final style=jsonDecode(worldStyle(dir,pack:file,info:info)) as Map;
    expect(style['sources']['detail']['url'],startsWith('pmtiles://file:///'));
    expect((style['layers'] as List).any((layer)=>layer['id']=='road-lines'),isTrue);
    header[99]=2;
    await file.writeAsBytes([...header,...meta]);
    await expectLater(inspectMapPack(file),throwsFormatException);
  });
}
