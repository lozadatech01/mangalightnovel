"use client";
import Link, {useLinkStatus} from "next/link";
import type {ComponentProps} from "react";
function NavigationStatus(){
 const {pending}=useLinkStatus();
 return pending?<span role="status" className="reading-pending">Updating…</span>:null;
}
export default function JourneyLink({children,...props}:ComponentProps<typeof Link>){
 return <Link {...props}>{children}<NavigationStatus/></Link>;
}
