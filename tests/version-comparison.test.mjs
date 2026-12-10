import test from "node:test";
import assert from "node:assert/strict";
import {compareSnapshots} from "../lib/portal/version-comparison.ts";
const s=(fields={},title="Title",state="draft")=>({title,state,fields});
test("compare only changed saved fields in profile order",()=>{
 assert.deepEqual(compareSnapshots(s({language:"en",format:"text",evidence:"old"}),s({language:"fil",format:"text",evidence:"new"},"New"),["format","language","evidence"]).map(c=>c.key),["@title","language","evidence"]);
});
test("ignore object key order but retain changes to ordered credits",()=>{
 assert.deepEqual(compareSnapshots(s({rights:{territory:"WORLD",channel:"web"}}),s({rights:{channel:"web",territory:"WORLD"}}),[]),[]);
 assert.equal(compareSnapshots(s({credits:[{first:"A"},{first:"B"}]}),s({credits:[{first:"B"},{first:"A"}]}),[]).length,1);
});
test("include additions, removals, and submission transition",()=>{
 const c=compareSnapshots(s({old:"x",value:0}),s({new:"y",value:0},"Title","submitted"),[]);
 assert.deepEqual(c,[{key:"@state",before:"draft",after:"submitted"},{key:"old",before:"x",after:undefined},{key:"new",before:undefined,after:"y"}]);
});
