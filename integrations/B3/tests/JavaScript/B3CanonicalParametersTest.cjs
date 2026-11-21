'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const vm=require('node:vm');
const path=require('node:path');
const source=fs.readFileSync(path.resolve(__dirname,'../../public/js/cat-day/cat-day-ui.js'),'utf8');
function harness(shortage=0){
 const context={plan:{id:1},item:{id:40},groups:[{id:50,details:[{id:60,ChieuDaiCanCat:100,done:0,selectable:!shortage}]}],available_actions:['CUT_PARTIAL_REEL']};
 const state={scan:{source:{source_type:'CUON_LE',raw_qr:'LE-001',ton_cuon_le_id:70,partial:{SoDau:0,SoCuoi:330}},parameters:{start:0,end:330,direction:1,length:330},reservation_shortage:shortage,selected_context:context,source_version:'revision',operation_token:'token'}};
 const nodes={'b3-save-action':{},'b3-tab-content':{}};
 const box={window:{B3State:state,B3Api:{}},document:{addEventListener(){},querySelector(s){return nodes[s.slice(1)]||null;},querySelectorAll(){return[];}},setTimeout,clearTimeout};
 vm.runInNewContext(source.replace(/\}\)\(\);\s*$/,'globalThis.run={chooseContext,renderCut};})();'),box);
 box.run.chooseContext(context);
 return {box,state,nodes,context};
}
test('scan uses server canonical fields and starts a session without marker confirmation',()=>{
 const {state}=harness();assert.equal(state.endValue,'330');assert.equal(state.direction,1);
 assert.equal(state.cutSession.currentStart,0);assert.equal(state.cutSession.currentEnd,330);
 assert.equal(state.cutSession.remainingLength,330);assert.equal(state.cutSession.active,true);
 assert.doesNotMatch(source,/id="b3-end-value-input"|id="b3-direction-select"|function showCutSettingsDialog/);
 assert.doesNotMatch(source,/payload\.end_value\s*=|payload\.direction\s*=/);
});
test('shortage is visible and the cut session is blocked before Save',()=>{
 const {state,box,nodes,context}=harness(10);
 assert.equal(state.cutSession.blocked,true);
 box.run.renderCut(nodes['b3-tab-content'],context,state.scan.source);
 assert.equal(nodes['b3-save-action'].disabled,true);
 assert.match(nodes['b3-tab-content'].innerHTML,/10 m/);
});
