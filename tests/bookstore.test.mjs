import test from "node:test";
import assert from "node:assert/strict";
import {browseParams,bookstoreHref,displayTitle,canWishlistEdition} from "../lib/books/bookstore.ts";
test("filter parameters validated and title route preserves browse filters",()=>{const p=browseParams(" Tide ","LIGHT_NOVEL","digital","print/a", "2");assert.deepEqual(p,{q:"Tide",kind:"LIGHT_NOVEL",format:"digital",work:"print/a",page:2});assert.equal(bookstoreHref(p,null),"/portal?q=Tide&kind=LIGHT_NOVEL&format=digital");assert.equal(bookstoreHref(p,p.work,2),"/portal?q=Tide&kind=LIGHT_NOVEL&format=digital&work=print%2Fa&page=2");assert.equal(browseParams("", "wrong", "wrong", "x".repeat(161), "0").work,null);assert.equal(browseParams("", "wrong", "wrong", "", "999999").page,100000);});
test("demo suffix only omitted when verified demo flag",()=>{assert.equal(displayTitle({title:"Tide [SCHOOL DEMO]",demo:true}),"Tide");assert.equal(displayTitle({title:"Tide [SCHOOL DEMO]",demo:false}),"Tide [SCHOOL DEMO]");});

test("auto-apply filter URLs preserve the latest search and reset pagination",()=>{const p=browseParams("Tide","LIGHT_NOVEL","digital",undefined,"8");assert.equal(bookstoreHref(p,null,1),"/portal?q=Tide&kind=LIGHT_NOVEL&format=digital");assert.equal(bookstoreHref(browseParams("","all","all"),null,1),"/portal");});

test("wishlist only offers purchasable editions, not owned digital books or chapters",()=>{assert.equal(canWishlistEdition({format:"digital",owned:false}),true);assert.equal(canWishlistEdition({format:"digital",owned:true}),false);assert.equal(canWishlistEdition({format:"print",owned:false}),true);assert.equal(canWishlistEdition({format:"free",owned:false}),false);});
