import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'tools.dart';

// A bounded recursive-descent arithmetic parser; no evaluation of executable code.
double evaluateExpression(String source,{bool degrees=true}) {
  if(source.trim().isEmpty||source.length>256)throw const FormatException('Enter an expression of up to 256 characters.');
  final parser=_Parser(source.replaceAll('×','*').replaceAll('÷','/').replaceAll('−','-').replaceAll('π','pi').replaceAll(RegExp(r'\s+'),''),degrees);
  final result=parser.expression();
  if(parser.index!=parser.input.length)throw const FormatException('Unexpected character.');
  if(!result.isFinite)throw const FormatException('Undefined or out of range.');
  return result;
}
class _Parser {
  _Parser(this.input,this.degrees);
  final String input;final bool degrees;int index=0;
  bool take(String token){if(input.startsWith(token,index)){index+=token.length;return true;}return false;}
  double expression(){var x=term();while(true){if(take('+')){x+=term();}else if(take('-')){x-=term();}else{return x;}}}
  double term(){var x=unary();while(true){if(take('*')){x*=unary();}else if(take('/')){final y=unary();if(y==0)throw const FormatException('Cannot divide by zero.');x/=y;}else{return x;}}}
  double unary(){if(take('+'))return unary();if(take('-'))return -unary();return power();}
  double power(){var x=primary();while(take('%')){x/=100;}if(take('^'))x=math.pow(x,unary()).toDouble();return x;}
  double primary(){
    if(take('(')){final x=expression();if(!take(')'))throw const FormatException('Missing closing parenthesis.');return x;}
    final number=RegExp(r'(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?').matchAsPrefix(input,index);
    if(number!=null){index=number.end;return double.parse(number.group(0)!);}
    final name=RegExp(r'[a-zA-Z]+').matchAsPrefix(input,index);
    if(name==null)throw const FormatException('Expected a number or function.');
    index=name.end;final id=name.group(0)!.toLowerCase();
    if(id=='pi')return math.pi;if(id=='e')return math.e;
    if(!take('('))throw const FormatException('A function needs parentheses.');
    final x=expression();if(!take(')'))throw const FormatException('Missing closing parenthesis.');
    final angle=degrees?x*math.pi/180:x;
    return switch(id){
      'sqrt'=>math.sqrt(x),'abs'=>x.abs(),'sin'=>math.sin(angle),'cos'=>math.cos(angle),
      'tan'=>math.cos(angle).abs()<1e-12?double.nan:math.tan(angle),
      'ln'=>math.log(x),'log'=>math.log(x)/math.ln10,'exp'=>math.exp(x),
      _=>throw const FormatException('Unknown function.'),
    };
  }
}

class ScientificCalculator extends StatefulWidget {
  const ScientificCalculator({super.key});
  @override State<ScientificCalculator> createState()=>_ScientificCalculatorState();
}
class _ScientificCalculatorState extends State<ScientificCalculator> {
  final expression=TextEditingController();
  final focus=FocusNode();
  String result='0';bool degrees=true;bool invalid=false;
  final history=<MapEntry<String,String>>[];
  @override void dispose(){expression.dispose();focus.dispose();super.dispose();}
  void clear(){expression.clear();setState((){result='0';invalid=false;});}
  void insert(String value){
    final text=expression.text;final selection=expression.selection;
    final start=selection.isValid?selection.start:text.length,end=selection.isValid?selection.end:text.length;
    if(start<0||end>text.length)return;
    final newText=text.replaceRange(start,end,value);if(newText.length>256)return;
    expression.value=TextEditingValue(text:newText,selection:TextSelection.collapsed(offset:start+value.length));
  }
  void backspace(){final text=expression.text;final sel=expression.selection;final end=sel.isValid?sel.end:text.length;final start=sel.isValid?sel.start:text.length;if(start<0||end>text.length||end==0)return;final from=start==end?start-1:start;expression.value=TextEditingValue(text:text.replaceRange(from,end,''),selection:TextSelection.collapsed(offset:from));}
  void solve(){try{final answer=formatNumber(evaluateExpression(expression.text,degrees:degrees));setState((){result=answer;invalid=false;history.insert(0,MapEntry(expression.text,answer));if(history.length>20)history.removeLast();});}on FormatException catch(e){setState((){result=e.message.toString();invalid=true;});}catch(_){setState((){result='Invalid expression.';invalid=true;});}}
  void key(String label){switch(label){case 'AC':clear();break;case '⌫':backspace();break;case '=':solve();break;case 'Ans':if(!invalid)insert(result);break;case 'sin':case 'cos':case 'tan':case 'sqrt':case 'ln':case 'log':insert('$label(');break;default:insert(label);}}
  @override Widget build(BuildContext context){final scheme=Theme.of(context).colorScheme;final keys=['AC','⌫','(',')','sin','cos','tan','sqrt','ln','log','π','e','7','8','9','÷','4','5','6','×','1','2','3','−','0','.','^','+','%','Ans','='];return ListView(padding:const EdgeInsets.fromLTRB(16,10,16,24),children:[
    Row(children:[const Spacer(),SegmentedButton<bool>(segments:const [ButtonSegment(value:true,label:Text('DEG')),ButtonSegment(value:false,label:Text('RAD'))],selected:{degrees},onSelectionChanged:(v)=>setState(()=>degrees=v.first))]),const SizedBox(height:12),
    Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[TextField(controller:expression,focusNode:focus,maxLength:256,decoration:const InputDecoration(hintText:'0',counterText:'',border:InputBorder.none),style:const TextStyle(fontSize:24),textAlign:TextAlign.right,onSubmitted:(_)=>solve()),const SizedBox(height:8),Row(children:[Expanded(child:Text(result,textAlign:TextAlign.right,style:TextStyle(fontSize:invalid?18:32,fontWeight:FontWeight.w700,color:invalid?scheme.error:scheme.primary))),IconButton(tooltip:'Copy result',onPressed:invalid?null:()async{await Clipboard.setData(ClipboardData(text:result));if(context.mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Result copied.')));},icon:const Icon(Icons.copy_outlined))])]))),
    const SizedBox(height:12),GridView.builder(shrinkWrap:true,physics:const NeverScrollableScrollPhysics(),itemCount:keys.length,gridDelegate:const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount:4,mainAxisSpacing:7,crossAxisSpacing:7,childAspectRatio:1.75),itemBuilder:(c,i){final label=keys[i];return label=='='?FilledButton(onPressed:()=>key(label),child:Text(label)):FilledButton.tonal(onPressed:()=>key(label),style:FilledButton.styleFrom(padding:EdgeInsets.zero),child:Text(label,style:const TextStyle(fontSize:17)));}),
    const SizedBox(height:16),Text('History',style:Theme.of(context).textTheme.titleLarge),if(history.isEmpty)const Text('No calculations yet.'),for(final e in history)ListTile(contentPadding:EdgeInsets.zero,title:Text(e.key),trailing:Text(e.value),onTap:(){expression.text=e.key;expression.selection=TextSelection.collapsed(offset:expression.text.length);setState(()=>result=e.value);}),
    const Text('Enter explicit multiplication (2 × π). Percent divides by 100. Trigonometry uses the selected angle mode.'),
  ]);}
}
