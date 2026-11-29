import Link from "next/link";

const sections = [
  {href:"/admin/accounts",title:"Accounts",description:"Find readers, authors and publishers. Manage sign-in and access."},
  {href:"/admin/relations",title:"Suppliers",description:"Review applications and submissions, send invitations and open conversations."},
  {href:"/admin/analytics",title:"Analytics",description:"Explore reading activity by publisher, title, chapter and time period."}
];
export default function AdminHome(){
  return <main className="press-home"><header><h1>Editorial desk</h1></header>
    <div className="press-directory">{sections.map(s=><Link key={s.href} href={s.href}>
      <div><h2>{s.title}</h2><p>{s.description}</p></div><span aria-hidden="true">↗</span>
    </Link>)}</div>
  </main>;
}
