import Form from "next/form";
import Link from "./workspace-link";
import {Search} from "lucide-react";
import {browseParams,bookstoreHref,genres,genreLabel,toggleBrowseFilter,type BookKind,type BookFormat,type BookGenre} from "@/lib/books/bookstore";

export default function StoreFilters({query,kind,format,genre,route="/portal",publicView=false}:{query:string;kind:BookKind;format:BookFormat;genre:BookGenre;route?:"/portal"|"/books";publicView?:boolean}){
 const p=browseParams(query,kind,format,undefined,undefined,genre);
 const kinds=[["MANGA","Manga"],["LIGHT_NOVEL","Light novels"]] as const;
 const formats:ReadonlyArray<readonly [BookFormat,string]>=publicView?[["digital","Digital"],["print","Print"]]:[["digital","Digital"],["print","Print"],["free","Free reading"]];
 function chip<K extends "kind"|"format"|"genre">(key:K,value:typeof p[K],label:string){
  const selected=p[key]===value;
  const href=bookstoreHref(toggleBrowseFilter(p,key,value),null,1,route);
  return <Link key={value} className="store-chip" href={href} scroll={false} prefetch={false} data-selected={selected} aria-current={selected?"true":undefined} aria-label={selected?"Remove "+label+" filter":"Filter by "+label}>{label}</Link>;
 }
 return <div className="store-search-form">
  <Form action={route} scroll={false} className="store-search-line">
   <label className="store-search-field"><span className="sr-only">Search by title</span><Search size={18} aria-hidden="true"/><input key={query} type="search" name="q" placeholder="Search titles" defaultValue={query} maxLength={100}/></label>
   {kind!=="all"&&<input type="hidden" name="kind" value={kind}/>}
   {format!=="all"&&<input type="hidden" name="format" value={format}/>}
   {genre!=="all"&&<input type="hidden" name="genre" value={genre}/>}
   <button className="store-primary store-search-submit" type="submit">Search</button>
  </Form>
  <div className="store-filter-groups">
   <div className="store-quick-filters"><div className="store-chip-row" role="group" aria-label="Story type"><span className="store-chip-label" aria-hidden="true">Story</span><div className="store-chip-list">{kinds.map(([value,label])=>chip("kind",value,label))}</div></div>
   <div className="store-chip-row" role="group" aria-label="Format"><span className="store-chip-label" aria-hidden="true">Format</span><div className="store-chip-list">{formats.map(([value,label])=>chip("format",value,label))}</div></div></div>
   <div className="store-chip-row store-genre-group" role="group" aria-label="Genre"><span className="store-chip-label" aria-hidden="true">Genre</span><div className="store-chip-list">{genres.filter(value=>value!=="all").map(value=>chip("genre",value,genreLabel(value)))}</div></div>
  </div>
 </div>;
}
