import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ark_survival/knowledge_panel.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('knowledge searches and opens an article with attribution',(tester)async{
    final calls=<MethodCall>[];
    final messenger=TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(knowledgeChannel,(call)async{
      calls.add(call);
      switch(call.method){
        case 'packs':return [{'pack_id':'ark-start','title':'Emergency essentials','license':'MIT','count':1}];
        case 'categories':return [{'category':'Water'}];
        case 'search':return [{'id':1,'title':'Water safety','category':'Water','source':'Example authority','pack_id':'ark-start','saved':0,'preview':'Reference text'}];
        case 'article':return {'id':1,'title':'Water safety','category':'Water','body':'Reference text for offline reading.','source':'Example authority','url':'https://example.org','license':'MIT','author':'Example author','revision':'2026','saved':0};
        case 'bookmark':return 1;
        default:return null;
      }
    });
    addTearDown(()=>messenger.setMockMethodCallHandler(knowledgeChannel,null));
    await tester.pumpWidget(const MaterialApp(home:Scaffold(body:KnowledgePanel())));
    await tester.pumpAndSettle();
    expect(find.text('1 offline articles'),findsOneWidget);
    await tester.enterText(find.byType(TextField),'water');
    await tester.pump(const Duration(milliseconds:300));await tester.pumpAndSettle();
    expect(calls.any((c)=>c.method=='search'&&c.arguments['query']=='water'),isTrue);
    await tester.tap(find.text('Water safety'));await tester.pumpAndSettle();
    expect(find.text('Reference text for offline reading.'),findsOneWidget);
    expect(find.text('Source & licence'),findsOneWidget);
    await tester.tap(find.byTooltip('Bookmark'));await tester.pumpAndSettle();
    expect(calls.any((c)=>c.method=='bookmark'&&c.arguments['saved']==true),isTrue);
  });
}
