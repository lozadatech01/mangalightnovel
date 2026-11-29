"use client";
export default function AnalyticsError({reset}:{reset:()=>void}){
 return <main className="ink-directory"><h1>Analytics</h1><p role="alert">The report could not be opened.</p><button type="button" onClick={reset}>Try again</button></main>;
}
