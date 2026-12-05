import {test} from "node:test";
import assert from "node:assert/strict";
import {pageCounts,phpCentavos,manilaDateTime} from "../lib/portal/digital-workflow.ts";
test("chapter counts preserve exact ordering",()=>assert.deepEqual(pageCounts("20, 24,18"),[20,24,18]));
test("invalid chapter plans reject",()=>{for(const x of ["","1,","0","1.5","1001","1e2",Array(101).fill("1").join(","),Array(11).fill("1000").join(",")])assert.equal(pageCounts(x),null,x)});
test("integer centavo price and tax",()=>{assert.equal(phpCentavos("12.34"),1234);assert.equal(phpCentavos("0",true),0);assert.equal(phpCentavos("0"),null);assert.equal(phpCentavos("1000000"),100000000);for(const x of ["1.001","-1","1e2","1000001","0.001"])assert.equal(phpCentavos(x),null)});
test("Manila date rejects impossible dates and timezone injection",()=>{assert.equal(manilaDateTime("2026-12-05T20:00"),"2026-12-05T20:00+08:00");for(const x of ["2026-02-30T10:00","2026-12-05T25:00","2026-12-05T20:00Z",""])assert.equal(manilaDateTime(x),null)});
