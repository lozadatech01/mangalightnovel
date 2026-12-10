import {BookOpen} from "lucide-react";
import {displayTitle,kindLabel} from "@/lib/books/bookstore";
import {demoCover} from "@/lib/books/covers";
export default function BookJacket({title}:{title:{title:string;kind?:string;demo:boolean;work_id?:string;edition_id?:string}}){
 const src=demoCover(title);
 return <div className={"store-jacket"+(src?" store-jacket-illustrated":"")} data-kind={title.kind} aria-hidden="true">{src?<img src={src} alt="" width={400} height={600} loading="lazy" decoding="async"/>:<div className="store-jacket-inner"><span>MangaLightnovel</span><BookOpen size={24} strokeWidth={1.3}/><strong>{displayTitle(title)}</strong><small>{kindLabel(title.kind??"")}</small></div>}</div>;
}
