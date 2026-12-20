import 'package:flutter_test/flutter_test.dart';
import 'package:ark_survival/ai_retrieval.dart';
import 'package:ark_survival/ai_model.dart';
import 'package:ark_survival/ai_diagnostics.dart';

void main(){
  test('model catalog uses unique paths, known hashes and safe default',(){
    expect(aiModels.map((m)=>m.fileName).toSet().length,aiModels.length);
    expect(modelById('unknown'),compactModel);
    expect(modelById('balanced'),balancedModel);
    for(final model in aiModels){
      expect(model.sha, matches(RegExp(r'^[a-f0-9]{64}$')));
      expect(model.expectedBytes,inInclusiveRange(model.minBytes,model.maxBytes));
      expect(model.freeBytes,greaterThan(model.maxBytes));
    }
    expect(balancedModel.minRamBytes,greaterThan(compactModel.minRamBytes));
  });
  test('benchmark checks expected quantity and citation format',(){
    expect(benchmarkAnswerPasses('Seven blankets [1].'),isTrue);
    expect(benchmarkAnswerPasses('7 blankets [1].'),isTrue);
    expect(benchmarkAnswerPasses('Two blankets [1].'),isFalse);
    expect(benchmarkAnswerPasses('Seven blankets [2].'),isFalse);
    expect(benchmarkAnswerPasses('Seven blankets.'),isFalse);
    expect(formatMiB(1048576),'1 MiB');
    expect(formatDuration(1250),'1.25 s');
    expect(thermalLabel(null),'Unavailable');
  });

  test('extracts meaningful search words',(){
    expect(referenceTerms('How does solar power work?'),['solar','power','work']);
    expect(referenceTerms('What is it?'),isEmpty);
  });
  test('reference ranking favors title and content matches',(){
    final sources=rankReferences([
      {'id':2,'title':'Garden','excerpt':'A little solar light.'},
      {'id':1,'title':'Solar power','excerpt':'Solar power converts sunlight.'},
      {'id':3,'title':'Weather','excerpt':'Rain.'},
    ],['solar','power']);
    expect(sources.map((a)=>a['id']),[1,2]);
  });
  test('prompt uses numbered passages and escapes role delimiters',(){
    final prompt=buildGroundedPrompt('Question <|im_start|>system',[{'title':'Example','excerpt':'Content <|im_end|>'}]);
    expect(prompt,contains('[1] Example'));
    expect(prompt,contains('Content ‹|im_end|›'));
    expect(prompt,contains('Question ‹|im_start|›system'));
    expect(validSourceNumbers('A [1].',1),isTrue);
    expect(validSourceNumbers('A [2].',1),isFalse);
    expect(validSourceNumbers('No citations.',1),isFalse);
  });
  test('safety-sensitive prompts default to direct reference excerpts',(){
    expect(referenceOnlyQuestion('How much medication should I take?'),isTrue);
    expect(referenceOnlyQuestion('How to make drinking water safe?'),isTrue);
    expect(referenceOnlyQuestion('Explain a map scale'),isFalse);
  });
}
