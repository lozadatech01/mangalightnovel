import {cpSync,mkdirSync,existsSync,rmSync} from "node:fs";
import {join} from "node:path";
const source="node_modules/pdfjs-dist",target="public/pdf-import";
rmSync(target,{recursive:true,force:true});mkdirSync(target,{recursive:true});
for(const name of ["build","cmaps","standard_fonts","wasm","iccs","LICENSE"]){const from=join(source,name);if(existsSync(from))cpSync(from,join(target,name),{recursive:true});}
if(!existsSync(join(target,"build","pdf.worker.mjs")))throw Error("PDF worker assets not installed");
