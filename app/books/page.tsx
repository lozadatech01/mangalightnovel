import CustomerCatalog from "@/app/components/customer-catalog";
export default async function Browse({searchParams}:{searchParams:Promise<{q?:string;page?:string;booksPage?:string;genre?:string;kind?:string;format?:string;work?:string}>}){
 const p=await searchParams;
 return <CustomerCatalog id="" displayName="" publicView query={p.q} page={p.page} booksPage={p.booksPage} genre={p.genre} kind={p.kind} format={p.format} work={p.work}/>;
}
