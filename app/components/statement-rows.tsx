const money=new Intl.NumberFormat("en-PH",{style:"currency",currency:"PHP"});
type Row={terms_ref:string;earned_centavos:number;credited_centavos:number;rights_holder_centavos:number;loxada_centavos:number};
function amount(v:number){return Number.isSafeInteger(v)?money.format(v/100):"—";}
export function StatementRows({rows}:{rows:Row[]}){return <div className="release-table-wrap"><table><thead><tr><th>Agreement</th><th>Earned</th><th>Credits</th><th>Rights holder share</th></tr></thead><tbody>{rows.map((r,i)=><tr key={i}><td>{r.terms_ref}</td><td>{amount(r.earned_centavos)}</td><td>{amount(r.credited_centavos)}</td><td>{amount(r.rights_holder_centavos)}</td></tr>)}</tbody></table></div>;}
export type StatementRow=Row;
