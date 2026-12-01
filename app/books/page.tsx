import Link from "next/link";
import BookOffers from "@/app/components/book-offers";
import {pageNumber} from "@/lib/books/model";
export default async function Browse({searchParams}:{searchParams:Promise<{q?:string;booksPage?:string}>}){
 const params=await searchParams;const q=typeof params.q==="string"?params.q.slice(0,100):"";
 return <main className="sr-shell press-library"><header className="sr-top"><div><div className="press-wordmark">Loxada <i>Ink</i></div><h1>Browse books</h1></div><Link href="/login">Sign in</Link></header>
 <form action="/books" className="sr-filter"><label>Search by title<input type="search" name="q" maxLength={100} defaultValue={q}/></label><button>Search</button></form>
 <BookOffers search={q} page={pageNumber(params.booksPage)} path="/books"/></main>;
}
