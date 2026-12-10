// Compare saved data, not formatted labels. Object key order is irrelevant;
// array order remains significant (credits and ordered lists may change).
export type Snapshot = {title:string;state:string;fields:Record<string,unknown>};
export type Change = {key:string;before:unknown;after:unknown};
function canonical(value:unknown):unknown{
 if(Array.isArray(value))return value.map(canonical);
 if(value!==null&&typeof value==="object")return Object.fromEntries(Object.entries(value).sort(([a],[b])=>a.localeCompare(b)).map(([k,v])=>[k,canonical(v)]));
 return value;
}
export function compareSnapshots(previous:Snapshot,current:Snapshot,fieldOrder:readonly string[]):Change[]{
 const keys=[...new Set([...fieldOrder,...Object.keys(previous.fields),...Object.keys(current.fields)])];
 const pairs:Change[]=[{key:"@title",before:previous.title,after:current.title},{key:"@state",before:previous.state,after:current.state},...keys.map(key=>({key,before:previous.fields[key],after:current.fields[key]}))];
 return pairs.filter(x=>JSON.stringify(canonical(x.before))!==JSON.stringify(canonical(x.after)));
}
