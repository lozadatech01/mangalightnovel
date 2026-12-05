// Parse the exact normal-flow delivery request. All authorization and source checks remain in SQL.
export function pageCounts(raw:string):number[]|null{
 const parts=raw.trim().split(/\s*,\s*/);
 if(parts.length<1||parts.length>100||parts.some(x=>!/^\d{1,4}$/.test(x)))return null;
 const values=parts.map(Number);
 return values.some(x=>x<1||x>1000)||values.reduce((a,b)=>a+b,0)>10000?null:values;
}
export function phpCentavos(raw:string,allowZero=false):number|null{
 if(!/^\d{1,7}(\.\d{1,2})?$/.test(raw))return null;
 const [a,b=""]=raw.split(".");
 const n=Number(a)*100+Number(b.padEnd(2,"0"));
 return n< (allowZero?0:1)||n>100000000?null:n;
}
export function manilaDateTime(raw:string):string|null{
 if(!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(raw))return null;
 const d=new Date(raw+"+08:00");
 if(!Number.isFinite(d.getTime()))return null;
 const local=new Date(d.getTime()+8*3600000).toISOString().slice(0,16);
 return local===raw?raw+"+08:00":null;
}
