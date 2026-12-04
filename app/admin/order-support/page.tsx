import BookSupport,{type Query} from "@/app/components/book-support";
export default async function Page({searchParams}:{searchParams:Promise<Query>}){return <BookSupport staff={true} query={await searchParams}/>;}
