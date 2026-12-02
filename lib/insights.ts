export type Month = { month: string; value: number | null };
export function closedMonths(now = new Date(), count = 6) {
 const manila = new Date(now.getTime() + 8 * 3600000);
 return Array.from({length: count}, (_, i) => new Date(Date.UTC(manila.getUTCFullYear(), manila.getUTCMonth() - count + i, 1)).toISOString().slice(0,10));
}
export function evaluate(history: Month[]) {
 const valid = (v: number | null): v is number => v !== null && Number.isSafeInteger(v) && v >= 0;
 const a = history.at(-2)?.value ?? null, b = history.at(-1)?.value ?? null;
 const change = valid(a) && valid(b) ? { previous:a, latest:b, delta:b-a, percent:a===0?null:(b-a)/a*100 } : null;
 const values = history.map(h=>h.value);
 if(history.length!==6 || !values.every(valid) || !history.every((h,i)=>i===0||new Date(h.month+"T00:00:00Z").getTime()===Date.UTC(Number(history[i-1].month.slice(0,4)),Number(history[i-1].month.slice(5,7)),1))) return {change,forecast:null};
 const mean=(v:number[])=>v.reduce((s,n)=>s+n,0)/v.length;
 const errors=values.slice(3).map((v,i)=>Math.abs(v-mean(values.slice(i,i+3))));
 return {change,forecast:{value:Math.round(mean(values.slice(-3))),mae:mean(errors)}};
}
