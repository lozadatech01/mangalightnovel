import Link from "next/link";
import SectionLinks, { SupplierTabs } from "@/app/admin/components/section-links";
import { signOut } from "@/app/actions/auth";
import { requireAdmin } from "@/lib/auth/authorization";

export default async function EditorialLayout({children}:{children:React.ReactNode}) {
 const user=await requireAdmin();
 return <div className="press-workspace">
   <a className="press-skip" href="#editorial-content">Skip to content</a>
   <header className="press-masthead">
     <Link className="press-wordmark" aria-label="Loxada Ink home" href="/admin">Loxada <i>Ink</i></Link>
     <nav aria-label="Editorial navigation"><SectionLinks homeLabel="Overview"/></nav>
     <details className="press-account"><summary>Account</summary><div>
       <strong>Department admin</strong><p>{user.email}</p>
       <form action={signOut}><button type="submit">Sign out</button></form>
     </div></details>
   </header>
   <div id="editorial-content" tabIndex={-1} className="press-content"><SupplierTabs/>{children}</div>
 </div>;
}
