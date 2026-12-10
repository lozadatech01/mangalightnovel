import test from "node:test";
import assert from "node:assert/strict";
import {creatorDetailsComplete,creatorDraftSection} from "../lib/portal/creator-intake.ts";
test("valid saved manga and light novel details resume content",()=>{assert.equal(creatorDraftSection("A story",{content_kind:"MANGA",language:"en",format:"pages"}),"content");assert.equal(creatorDraftSection("A story",{content_kind:"LIGHT_NOVEL",language:"fil",format:"text"}),"content");});
test("incomplete or unsupported saved details stay in details",()=>{for(const fields of [{},{content_kind:"MANGA",language:"en",format:"text"},{content_kind:"LIGHT_NOVEL",language:"en",format:"epub"},{content_kind:"MANGA",language:"xx",format:"pages"}])assert.equal(creatorDraftSection("A story",fields),"details");assert.equal(creatorDetailsComplete(" ",{content_kind:"MANGA",language:"en",format:"pages"}),false);});
