import test from "node:test";
import assert from "node:assert/strict";
import {editorialGroups,editorialLocation} from "../lib/admin/navigation-model.ts";
test("admin top-level areas preserve every existing destination without duplicates",()=>{
 const hrefs=editorialGroups.flatMap(g=>g.items.map(i=>i[0]));
 const expected=["/admin","/admin/supply-work","/admin/supply-work?view=qualification","/admin/supply-work?view=release","/admin/catalog","/admin/print-release","/admin/relations","/admin/onboarding/invite","/admin/onboarding","/admin/contracts","/admin/settlements","/admin/orders","/admin/payment-checks","/admin/order-support","/admin/access-remedies","/admin/refund-exceptions","/admin/accounts","/admin/intelligence","/admin/analytics","/admin/analytics/printed-sales","/admin/finance-cube","/admin/reporting","/admin/reporting/finance","/admin/reporting/statements","/admin/reporting/payouts","/admin/accounts?view=analysis","/admin/supplier-activity","/admin/opportunities","/admin/disclosure-review"];
 assert.deepEqual(hrefs.sort(),expected.sort());
 for(const g of editorialGroups)for(const [href] of g.items){const [p,q]=href.split("?");assert.equal(editorialLocation(p,q?new URLSearchParams(q).get("view")??"":"").group.label,g.label);}
});
test("nested and filtered admin pages have specific active states",()=>{
 assert.equal(editorialLocation("/admin/onboarding/123","").item[0],"/admin/onboarding");
 assert.equal(editorialLocation("/admin/onboarding/invite","").item[0],"/admin/onboarding/invite");
 assert.equal(editorialLocation("/admin/supplier-activity/accounts","").item[0],"/admin/supplier-activity");
 assert.equal(editorialLocation("/admin/supply-work/chapter-preview","").group.label,"Publishing");
 assert.equal(editorialLocation("/admin/supply-work","qualification").group.label,"Suppliers");
});
