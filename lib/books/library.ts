export type ReadingState="all"|"in_progress"|"not_started"|"completed"|"unavailable";
export type Checkpoint={attempt:string;page:number;total:number;completed:boolean};
export type Chapter={id:string;position:number;available:boolean;checkpoint:Checkpoint|null;started_at:string|null};
export type LibraryEntry={edition_id:string;title:string;kind:string;demo:boolean;volume_number:number;chapters:Chapter[];chapter_count:number;completed_count:number;state:Exclude<ReadingState,"all">};
export type LibraryResult={entries:LibraryEntry[];counts:Record<ReadingState,number>};
export const states:ReadingState[]=["all","in_progress","not_started","completed","unavailable"];
export const stateLabel:Record<ReadingState,string>={all:"All books",in_progress:"In progress",not_started:"Not started",completed:"Completed",unavailable:"Unavailable"};
export function libraryState(raw?:string):ReadingState{return states.includes(raw as ReadingState)?raw as ReadingState:"all";}
export function readingAction(entry:LibraryEntry){
 const available=entry.chapters.filter(c=>c.available).sort((a,b)=>a.position-b.position);
 if(!available.length)return null;
 const ongoing=available.filter(c=>c.checkpoint&&!c.checkpoint.completed).sort((a,b)=>(Date.parse(b.started_at??"")||0)-(Date.parse(a.started_at??"")||0));
 const chapter=ongoing[0]??available.find(c=>!c.checkpoint)??available[0];
 if(chapter.checkpoint&&!chapter.checkpoint.completed)return {chapter,label:"Continue reading",detail:"Chapter "+chapter.position+" · Page "+chapter.checkpoint.page+" of "+chapter.checkpoint.total};
 if(!chapter.checkpoint)return {chapter,label:entry.completed_count?"Continue to chapter "+chapter.position:"Start reading",detail:"Chapter "+chapter.position};
 return {chapter,label:"Read again",detail:"Chapter "+chapter.position};
}
export function chapterLabel(c:Chapter){
 if(!c.available)return "Unavailable";
 if(c.checkpoint?.completed)return "Completed";
 if(c.checkpoint)return "Page "+c.checkpoint.page+" of "+c.checkpoint.total;
 return "Not started";
}

export function librarySelection(raw?:string):{view:"books"|"wishlist"|"saved_chapters";state:ReadingState}{return raw==="wishlist"||raw==="saved_chapters"?{view:raw,state:"all"}:{view:"books",state:libraryState(raw)};}
