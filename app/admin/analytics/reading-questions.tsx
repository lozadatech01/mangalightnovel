import Link from "./journey-link";
import { engagementUrl,type EngagementView } from "@/lib/admin/title-engagement-model";
import styles from "./title-engagement.module.css";
export default function ReadingQuestions({view}:{view:EngagementView}){
 const questions=[
   {text:"How many reads did each publisher receive?",detail:"Start with publishers, then open a title and its chapters.",href:engagementUrl({...view,breakdown:"publisher",level:"year",measure:"starts"})},
   {text:"How many readers did each title reach?",detail:"Explore distinct readers by title and month.",href:engagementUrl({...view,breakdown:"title",level:"month",measure:"readers"})},
   {text:"How often do readers finish a title’s chapters?",detail:"Follow completion rates by title and quarter.",href:engagementUrl({...view,breakdown:"title",level:"quarter",measure:"rate"})}
 ];
 return <section className={styles.questions} aria-labelledby="reading-questions"><h2 id="reading-questions">What would you like to know about reading?</h2>
 {questions.map(q=><Link key={q.href} href={q.href} prefetch={false}><div><strong>{q.text}</strong><p>{q.detail}</p></div><span aria-hidden="true">→</span></Link>)}</section>;
}
