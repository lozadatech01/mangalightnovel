import {LocalPortalChrome} from "@/app/components/portal-chrome";
import {signOut} from "@/app/actions/auth";
import SubmitButton from "@/app/components/feedback/submit-button";
import WorkspaceSwitch from "./workspace-switch";
import Link from "@/app/components/workspace-link";
export default function BookNavigation({current}:{current:"Browse"|"Library"|"Orders"}){
 return <LocalPortalChrome><nav className="sp-nav reader-navigation" aria-label="Reader workspace">
  {([["Browse","/portal"],["Library","/portal/library"],["Orders","/portal/orders"]] as const).map(([name,href])=><Link key={href} href={href} aria-current={name===current?"page":undefined}>{name}</Link>)}
    
 <details><summary>Account</summary><div className="reader-account-menu"><WorkspaceSwitch from="customer"/><form action={signOut}><SubmitButton pendingLabel="Signing out…">Sign out</SubmitButton></form></div></details>
 </nav></LocalPortalChrome>;
}
