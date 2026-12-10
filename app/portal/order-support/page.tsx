import BookSupport,{type Query} from "@/app/components/book-support";
export default async function Page({searchParams}:{searchParams:Promise<Query>}){return <BookSupport staff={false} query={await searchParams}/>;}
