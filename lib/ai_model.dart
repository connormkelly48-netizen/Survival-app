import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

class AiModelSpec {
  const AiModelSpec({required this.id,required this.name,required this.label,required this.fileName,required this.url,required this.sha,required this.expectedBytes,required this.minBytes,required this.maxBytes,required this.freeBytes,required this.minRamBytes});
  final String id,name,label,fileName,url,sha;
  final int expectedBytes,minBytes,maxBytes,freeBytes,minRamBytes;
}
const compactModel=AiModelSpec(id:'compact',name:'Qwen2.5 0.5B Instruct (Q4_K_M)',label:'Compact · 491 MB',fileName:'model.gguf',url:'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf',sha:'74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db',expectedBytes:491000000,minBytes:400000000,maxBytes:600000000,freeBytes:650000000,minRamBytes:900*1024*1024);
const balancedModel=AiModelSpec(id:'balanced',name:'Qwen2.5 1.5B Instruct (Q4_K_M)',label:'Balanced · 1.12 GB',fileName:'model-1.5b.gguf',url:'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf',sha:'6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e',expectedBytes:1120000000,minBytes:1000000000,maxBytes:1350000000,freeBytes:1450000000,minRamBytes:2200*1024*1024);
const aiModels=[compactModel,balancedModel];
AiModelSpec modelById(String? id)=>aiModels.firstWhere((m)=>m.id==id,orElse:()=>compactModel);

Future<File> localModel([AiModelSpec spec=compactModel])async{
  final root=await getApplicationDocumentsDirectory();
  final directory=Directory('${root.path}/ark-ai');
  await directory.create(recursive:true);
  return File('${directory.path}/${spec.fileName}');
}
Future<bool> modelPresent(File file,[AiModelSpec spec=compactModel])async{
  if(!await file.exists())return false;
  final length=await file.length();
  if(length<spec.minBytes||length>spec.maxBytes)return false;
  final handle=await file.open();
  try{return String.fromCharCodes(await handle.read(4))=='GGUF';}finally{await handle.close();}
}
Future<void> verifyModel(File file,[AiModelSpec spec=compactModel])async{
  if(!await modelPresent(file,spec))throw const FormatException('Choose the exact selected GGUF model.');
  final checksum=await sha256.bind(file.openRead()).first;
  if(checksum.toString()!=spec.sha)throw const FormatException('Model SHA-256 does not match the official supported file. It was not installed.');
}
