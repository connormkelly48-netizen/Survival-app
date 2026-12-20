import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ark_survival/ark_store.dart';
import 'package:ark_survival/calendar.dart';
import 'package:ark_survival/scientific.dart';
import 'package:ark_survival/documents.dart';
import 'package:ark_survival/clock_tools.dart';

void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(()=>SharedPreferences.setMockInitialValues({}));
  test('phase one backup migrates without losing notes',()async{
    final s=await ArkStore.open();
    final old={'version':1,'notes':[{'id':'one','title':'Example','body':'Text'}],'tasks':[],'supplies':[],'profile':{'name':'','medical':'','contact':''},'lowPower':false};
    await s.import(jsonEncode(old));
    expect(s.notes.single['title'],'Example');expect(s.events,isEmpty);
    s.events.add({'id':'event','title':'Appointment','start':'2027-01-03T10:30:00.000','note':'Offline'});
    await s.save();final reopened=await ArkStore.open();expect(reopened.events.single['title'],'Appointment');
    expect(jsonDecode(reopened.export())['version'],2);
  });
  test('invalid calendar event cannot replace records',()async{
    final s=await ArkStore.open();s.events.add({'id':'event','title':'Keep','start':'2027-01-03T10:30:00.000','note':''});
    final backup=jsonDecode(s.export()) as Map;backup['events'][0]['start']='bad';
    expect(()=>s.restore(jsonEncode(backup)),throwsFormatException);expect(s.events.single['title'],'Keep');
  });
  test('month cells start on Monday and include leap day',(){final days=monthCells(DateTime(2024,2));expect(days.length,42);expect(days.first.weekday,DateTime.monday);expect(days.contains(DateTime(2024,2,29)),true);});
  test('scientific calculator precedence, functions and percentage',(){
    expect(evaluateExpression('2+3×4'),14);expect(evaluateExpression('(2+3)^2'),25);expect(evaluateExpression('-2^2'),-4);expect(evaluateExpression('2^3^2'),512);expect(evaluateExpression('sin(30)'),closeTo(.5,1e-10));expect(evaluateExpression('sin(pi/2)',degrees:false),closeTo(1,1e-10));expect(evaluateExpression('200*15%'),30);expect(evaluateExpression('sqrt(81)+log(100)'),closeTo(11,1e-10));expect(()=>evaluateExpression('3/0'),throwsFormatException);expect(()=>evaluateExpression('sqrt(-1)'),throwsFormatException);expect(()=>evaluateExpression('2+'),throwsFormatException);
  });
  test('document file name sanitation and limits',(){expect(safeDocumentName('../manual.pdf'),'manual.pdf');expect(safeDocumentName('notes.MD'),'notes.MD');expect(()=>safeDocumentName('file.exe'),throwsFormatException);expect(isPdf('a.PDF'),true);});
  test('clock formatting',(){expect(clockFormat(const Duration(hours:1,minutes:2,seconds:3,milliseconds:400),tenths:true),'01:02:03.4');expect(clockFormat(const Duration(seconds:-1)),'00:00:00');});
}
