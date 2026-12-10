import test from "node:test";
import assert from "node:assert/strict";
import {demoCover} from "../lib/books/covers.ts";
import {existsSync} from "node:fs";
import {browseParams,bookstoreHref,displayTitle,canWishlistEdition,normalizeFilters,filterDescription,priceVaries,toggleBrowseFilter} from "../lib/books/bookstore.ts";
test("filter parameters validated and title route preserves browse filters",()=>{const p=browseParams(" Tide ","LIGHT_NOVEL","digital","print/a", "2");assert.deepEqual(p,{genre:"all",q:"Tide",kind:"LIGHT_NOVEL",format:"digital",work:"print/a",page:2});assert.equal(bookstoreHref(p,null),"/portal?q=Tide&kind=LIGHT_NOVEL&format=digital");assert.equal(bookstoreHref(p,p.work,2),"/portal?q=Tide&kind=LIGHT_NOVEL&format=digital&work=print%2Fa&page=2");assert.equal(browseParams("", "wrong", "wrong", "x".repeat(161), "0").work,null);assert.equal(browseParams("", "wrong", "wrong", "", "999999").page,100000);});
test("demo suffix only omitted when verified demo flag",()=>{assert.equal(displayTitle({title:"Tide [SCHOOL DEMO]",demo:true}),"Tide");assert.equal(displayTitle({title:"Tide [SCHOOL DEMO]",demo:false}),"Tide [SCHOOL DEMO]");});

test("auto-apply filter URLs preserve the latest search and reset pagination",()=>{const p=browseParams("Tide","LIGHT_NOVEL","digital",undefined,"8");assert.equal(bookstoreHref(p,null,1),"/portal?q=Tide&kind=LIGHT_NOVEL&format=digital");assert.equal(bookstoreHref(browseParams("","all","all"),null,1),"/portal");});

test("wishlist only offers purchasable editions, not owned digital books or chapters",()=>{assert.equal(canWishlistEdition({format:"digital",owned:false}),true);assert.equal(canWishlistEdition({format:"digital",owned:true}),false);assert.equal(canWishlistEdition({format:"print",owned:false}),true);assert.equal(canWishlistEdition({format:"free",owned:false}),false);});

test("combined filters normalize input, preserve the other selected criterion and describe the applied result",()=>{const state=normalizeFilters({q:"  Glass  ",kind:"LIGHT_NOVEL",format:"digital"});assert.deepEqual(state,{q:"Glass",kind:"LIGHT_NOVEL",format:"digital"});assert.equal(bookstoreHref(browseParams(state.q,state.kind,"print"),null),"/portal?q=Glass&kind=LIGHT_NOVEL&format=print");assert.equal(filterDescription(browseParams(state.q,state.kind,state.format)),"“Glass” · Light novel · Digital");assert.equal(filterDescription(browseParams("","all","free")),"Free reading");});

test("public catalog filter and title links stay in the public route",()=>{const p=browseParams("seed","LIGHT_NOVEL","print");assert.equal(bookstoreHref(p,null,1,"/books"),"/books?q=seed&kind=LIGHT_NOVEL&format=print");assert.equal(bookstoreHref(p,"print/a",2,"/books"),"/books?q=seed&kind=LIGHT_NOVEL&format=print&work=print%2Fa&page=2");});

test("exact demo identity selects local illustrated asset, not unrelated title or non-demo work",()=>{const cover=demoCover({demo:true,work_id:"print/a169d1e3-8b33-4c9e-af84-a0c07d2b27be"});assert.equal(cover,"/covers/the-glass-seed.svg");assert.equal(demoCover({demo:true,edition_id:"d053d053-b8d4-4d16-907e-9184f2ba5f79"}),cover);assert.equal(demoCover({demo:false,work_id:"print/a169d1e3-8b33-4c9e-af84-a0c07d2b27be"}),undefined);assert.equal(demoCover({demo:true,work_id:"unrelated"}),undefined);for(const name of ["a-map-of-quiet-stars","clockwork-post-office","night-harbor-chapbooks","the-glass-seed","the-last-ferry-bell","tide-clock"])assert.ok(existsSync(new URL("../public/covers/"+name+".svg",import.meta.url)));});

test("price range label uses verified bounds",()=>{assert.equal(priceVaries({min_price:2500,max_price:2500}),false);assert.equal(priceVaries({min_price:2200,max_price:9500}),true);assert.equal(priceVaries({min_price:null,max_price:null}),false);assert.equal(priceVaries({min_price:1000}),false);});

test("genre combines with query, kind and format, persists across routes and validates",()=>{
 const p=browseParams("Tide","LIGHT_NOVEL","digital",undefined,"3","mystery");
 assert.equal(p.genre,"mystery");
 assert.equal(bookstoreHref(p,null,1,"/books"),"/books?genre=mystery&q=Tide&kind=LIGHT_NOVEL&format=digital");
 assert.equal(browseParams("",undefined,undefined,undefined,undefined,"invalid").genre,"all");
 assert.match(filterDescription(p),/Mystery/);
});

test("filter link toggles selected criterion off, preserves others and resets pagination",()=>{
 const p=browseParams("Tide","LIGHT_NOVEL","digital",undefined,"4","mystery");
 const off=toggleBrowseFilter(p,"genre","mystery");
 assert.equal(bookstoreHref(off,null,1,"/books"),"/books?q=Tide&kind=LIGHT_NOVEL&format=digital");
 assert.equal(off.page,1);
 assert.equal(bookstoreHref(toggleBrowseFilter(off,"genre","adventure"),null,1,"/books"),"/books?genre=adventure&q=Tide&kind=LIGHT_NOVEL&format=digital");
 assert.equal(bookstoreHref(toggleBrowseFilter(p,"format","digital"),null,1),"/portal?genre=mystery&q=Tide&kind=LIGHT_NOVEL");
 assert.equal(bookstoreHref(toggleBrowseFilter(p,"kind","LIGHT_NOVEL"),null,1),"/portal?genre=mystery&q=Tide&format=digital");
});
