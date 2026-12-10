"use client";
import {useRouter} from "next/navigation";
import {useTransition} from "react";
export default function RefreshApplication(){const router=useRouter();const [pending,start]=useTransition();return <button type="button" className="application-secondary" disabled={pending} onClick={()=>start(()=>router.refresh())}>{pending?"Checking…":"Check application status"}</button>;}
