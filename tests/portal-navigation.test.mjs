import test from "node:test";
import assert from "node:assert/strict";
import {portalMode,activePortalPath,customerItems,supplierItems,mangaSupplierGroups,activeSupplierGroup} from "../lib/portal/navigation-model.ts";
test("supplier context requires a direct supplier or verified linked type and supplier route",()=>{
 assert.equal(portalMode("/portal",false,"publisher","manga"),"customer");
 assert.equal(portalMode("/portal/contracts",false,"publisher","manga"),"supplier");
 assert.equal(portalMode("/portal/contracts",false,null,"manga"),"customer");
 assert.equal(portalMode("/portal",true,null,"anime"),"supplier");
 assert.equal(portalMode("/portal/library",false,"publisher","manga"),"customer");
 assert.equal(portalMode("/portal/plan",false,"licensor","anime"),"customer");
 assert.equal(portalMode("/portal/checkout",false,"wholesaler","merch"),"customer");
 assert.equal(portalMode("/portal/read/chapter",false,null,"manga"),"immersive");
});
test("navigation highlights exact workspace not unrelated prefix",()=>{
 assert.equal(activePortalPath("/portal/orders","/portal","customer"),false);
 assert.equal(activePortalPath("/portal/books/edition","/portal","customer"),true);
 assert.equal(activePortalPath("/portal/order-support","/portal/orders","customer"),true);
 assert.equal(activePortalPath("/portal/checkout","/portal/bag?q=abc","customer"),true);
 assert.equal(activePortalPath("/portal","/portal/supplier/overview","supplier"),true);
 assert.equal(activePortalPath("/portal","/portal/supplier/overview","customer"),false);
});
test("customer and supplier menus preserve department-specific routes",()=>{
 assert.deepEqual(customerItems("anime").map(x=>x.href),["/portal","/portal/plan"]);
 assert.equal(customerItems("merch","art print","2")[1].href,"/portal/bag?q=art+print&page=2");
 assert.equal(supplierItems("manga","My titles").secondary.length,6);
 assert.equal(supplierItems("anime","My projects").primary.some(x=>x.href==="/portal/statements"),false);
});

test("Manga supplier groups cover every existing workspace exactly once",()=>{
 const groups=mangaSupplierGroups("My titles");
 const expected=[...supplierItems("manga","My titles").primary,...supplierItems("manga","My titles").secondary].map(x=>x.href).sort();
 assert.deepEqual(groups.flatMap(x=>x.items.map(y=>y.href)).sort(),expected);
 assert.equal(activeSupplierGroup("/portal/print-quotes",groups)?.label,"Publishing");
 assert.equal(activeSupplierGroup("/portal/settlements",groups)?.label,"Finance");
 assert.equal(activeSupplierGroup("/portal/application",groups)?.label,"Overview");
 assert.equal(activeSupplierGroup("/portal/supply",groups)?.label,"My titles");
 assert.equal(activeSupplierGroup("/portal/messages",groups)?.label,"Messages");
 assert.equal(activeSupplierGroup("/portal",groups)?.label,"Overview");
});
