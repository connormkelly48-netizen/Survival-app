import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

const aiModelName='Qwen2.5 0.5B Instruct (Q4_K_M)';
const aiModelUrl='https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf';
const aiModelSha='74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db';
const aiMaxBytes=600000000;

Future<File> localModel()async{
  final root=await getApplicationDocumentsDirectory();
  final directory=Directory('${root.path}/ark-ai');
  await directory.create(recursive:true);
  return File('${directory.path}/model.gguf');
}
Future<bool> modelPresent(File file)async{
  if(!await file.exists())return false;
  final length=await file.length();
  if(length<400000000||length>aiMaxBytes)return false;
  final handle=await file.open();
  try{return String.fromCharCodes(await handle.read(4))=='GGUF';}finally{await handle.close();}
}
Future<void> verifyModel(File file)async{
  if(!await modelPresent(file))throw const FormatException('Choose the exact supported GGUF model.');
  final checksum=await sha256.bind(file.openRead()).first;
  if(checksum.toString()!=aiModelSha)throw const FormatException('Model SHA-256 does not match the official supported file. It was not installed.');
}
