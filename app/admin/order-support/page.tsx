import Link from "next/link";
import BookSupport,{type Query} from "@/app/components/book-support";
export default async function Page({searchParams}:{searchParams:Promise<Query>}){return <><nav className="commercial"><Link href="/admin/refund-exceptions">Exceptional payment review →</Link></nav><BookSupport staff={true} query={await searchParams}/></>;}
