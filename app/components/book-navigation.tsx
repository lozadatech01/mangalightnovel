import Link from "next/link";
export default function BookNavigation({current}:{current:"Browse"|"Library"|"Orders"}){
 return <nav className="sp-nav" aria-label="Reader workspace">
  {([["Browse","/portal"],["Library","/portal/library"],["Orders","/portal/orders"]] as const).map(([name,href])=><Link key={href} href={href} aria-current={name===current?"page":undefined}>{name}</Link>)}
    <Link href="/portal/supplier">Supplier workspace</Link>
 </nav>;
}
