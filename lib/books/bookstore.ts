export const kinds=["all","MANGA","LIGHT_NOVEL"] as const;
export const formats=["all","digital","print","free"] as const;
export const genres=["all","action","adventure","comedy","drama","fantasy","horror","mystery","romance","sci-fi","slice-of-life"] as const;
export type BookGenre=typeof genres[number];
export const genreLabel=(genre:string)=>genre==="all"?"All genres":genre==="sci-fi"?"Sci-fi":genre==="slice-of-life"?"Slice of life":genre.charAt(0).toUpperCase()+genre.slice(1);
export type BookKind=typeof kinds[number];
export type BookFormat=typeof formats[number];
export type Title={work_id:string;title:string;kind:string;volume_count:number;free_count:number;formats:Exclude<BookFormat,"all">[];min_price:number|null;max_price?:number|null;owned:boolean;demo:boolean;genres?:Exclude<BookGenre,"all">[]};
export type Edition={id:string;title:string;position:number;format:Exclude<BookFormat,"all">;price:number|null;shipping:number;owned:boolean;demo:boolean;read_id:string|null};
export type StoreResult={titles:Title[];title:Title|null;entries:Edition[]};
export function browseParams(q?:string,kind?:string,format?:string,work?:string,page?:string,genre?:string){
 return {genre:genres.includes(genre as BookGenre)?genre as BookGenre:"all" as const,q:typeof q==="string"?q.trim().slice(0,100):"",kind:kinds.includes(kind as BookKind)?kind as BookKind:"all" as const,format:formats.includes(format as BookFormat)?format as BookFormat:"all" as const,work:typeof work==="string"&&work.trim()&&work.length<=160?work:null,page:typeof page==="string"&&/^[1-9]\d{0,5}$/.test(page)?Math.min(Number(page),100000):1};
}
export function bookstoreHref(p:ReturnType<typeof browseParams>,work:string|null=p.work,page=1,route:"/portal"|"/books"="/portal"){
 const query=new URLSearchParams();
 if(p.genre!=="all")query.set("genre",p.genre);if(p.q)query.set("q",p.q);if(p.kind!=="all")query.set("kind",p.kind);if(p.format!=="all")query.set("format",p.format);if(work)query.set("work",work);if(page>1)query.set("page",String(page));
 return route+(query.size?"?"+query.toString():"");
}
export const kindLabel=(kind:string)=>kind==="MANGA"?"Manga":kind==="LIGHT_NOVEL"?"Light novel":"Book";
export const formatLabel=(format:string)=>format==="digital"?"Digital":format==="print"?"Print":"Free reading";
export const displayTitle=(title:Pick<Title,"title"|"demo">)=>title.demo?title.title.replace(/\s*\[SCHOOL DEMO\]\s*$/i,""):title.title;

export const canWishlistEdition=(entry:Pick<Edition,"format"|"owned">)=>entry.format==="print"||(entry.format==="digital"&&!entry.owned);

export function normalizeFilters(input:{q:string;kind:BookKind;format:BookFormat}){const p=browseParams(input.q,input.kind,input.format);return {q:p.q,kind:p.kind,format:p.format};}
export function filterDescription(p:ReturnType<typeof browseParams>){return [p.q?"“"+p.q+"”":"",p.kind!=="all"?kindLabel(p.kind):"",p.format!=="all"?formatLabel(p.format):"",p.genre!=="all"?genreLabel(p.genre):""].filter(Boolean).join(" · ");}

export function priceVaries(t:Pick<Title,"min_price"|"max_price">){return t.min_price!==null&&(typeof t.max_price==="number"&&t.max_price>t.min_price);}

/** Toggle a single committed criterion, preserving the others and the submitted search. */
export function toggleBrowseFilter<K extends "kind"|"format"|"genre">(p:ReturnType<typeof browseParams>,key:K,value:ReturnType<typeof browseParams>[K]){
 return {...p,[key]:p[key]===value?"all":value,work:null,page:1};
}

/** Display-only removal of the reserved classroom title suffix for legacy records without a flag. Never use for identity, source evidence or persistence. */
export const displayRecordTitle=(title:string)=>title.replace(/\s*\[SCHOOL DEMO\]\s*$/i,"");
