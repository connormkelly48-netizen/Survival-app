import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class MapPackInfo {
  const MapPackInfo({required this.minZoom,required this.maxZoom,required this.layers,required this.bounds});
  final int minZoom,maxZoom;
  final Set<String> layers;
  final List<double> bounds;
  bool get compatible => layers.contains('earth') && layers.contains('water') && layers.contains('roads');
}

// PMTiles v3: header is 127 bytes. Read metadata only; never load the full archive in memory.
Future<MapPackInfo> inspectMapPack(File file) async {
  final handle=await file.open();
  try {
    final length=await handle.length();
    final head=await handle.read(127);
    if(head.length!=127||ascii.decode(head.sublist(0,7),allowInvalid:true)!='PMTiles'||head[7]!=3)throw const FormatException('Choose a PMTiles version 3 archive.');
    if(head[99]!=1)throw const FormatException('Choose an MVT vector archive, not a raster or satellite map.');
    final data=ByteData.sublistView(head);
    final offset=data.getUint64(24,Endian.little),size=data.getUint64(32,Endian.little);
    if(offset<127||size<=0||size>4*1024*1024||offset+size>length||head[100]>head[101]||head[101]>30)throw const FormatException('Invalid map archive metadata.');
    await handle.setPosition(offset);final raw=await handle.read(size);
    if(raw.length!=size)throw const FormatException('Incomplete map archive.');
    final compression=head[97];
    if(compression!=1&&compression!=2)throw const FormatException('Unsupported metadata compression.');
    final bytes=compression==2?gzip.decode(raw):raw;
    if(bytes.length>8*1024*1024)throw const FormatException('Metadata too large.');
    final decoded=jsonDecode(utf8.decode(bytes));
    if(decoded is! Map||decoded['vector_layers'] is! List)throw const FormatException('Missing vector layer metadata.');
    final layerList=decoded['vector_layers'] as List;
    final layers=<String>{for(final layer in layerList)if(layer is Map&&layer['id'] is String)layer['id'] as String};
    final bounds=<double>[for(final pos in [102,106,110,114]) data.getInt32(pos,Endian.little)/1e7];
    final info=MapPackInfo(minZoom:head[100],maxZoom:head[101],layers:layers,bounds:bounds);
    if(!info.compatible)throw const FormatException('This archive does not use the Protomaps basemap layer schema.');
    return info;
  }finally{await handle.close();}
}
