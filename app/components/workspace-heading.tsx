import Link from "@/app/components/workspace-link";
import {ArrowRight,BookOpen,Inbox,AlertCircle,Search} from "lucide-react";
export function WorkspaceHeading({title,description,eyebrow,action,href}:{title:string;description:string;eyebrow?:string;action?:string;href?:string}){
 return <header className="ink-main-heading"><div>{eyebrow&&<p className="ink-eyebrow">{eyebrow}</p>}<h1>{title}</h1><p className="ink-main-description">{description}</p></div>{action&&href&&<Link className="ink-main-primary" href={href}>{action}<ArrowRight size={17} aria-hidden="true"/></Link>}</header>;
}
export function WorkspaceEmpty({title,description,href,action,kind="records",error=false}:{title:string;description:string;href?:string;action?:string;kind?:"books"|"records"|"search";error?:boolean}){
 const Icon=error?AlertCircle:kind==="books"?BookOpen:kind==="search"?Search:Inbox;
 return <div className="ink-main-empty" role={error?"alert":undefined}><Icon size={36} strokeWidth={1.5} aria-hidden="true"/><h2>{title}</h2><p>{description}</p>{href&&action&&<Link className="ink-main-secondary" href={href}>{action}<ArrowRight size={16} aria-hidden="true"/></Link>}</div>;
}
