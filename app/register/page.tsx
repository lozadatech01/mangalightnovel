import SubmitButton from "@/app/components/feedback/submit-button";
import Link from "next/link";
import {register} from "@/app/actions/auth";
import NewPasswordFields from "./password-fields";
import {BookOpen,PenLine,Building2} from "lucide-react";
import "./entry-choices.css";

const errors:Record<string,string>={
 invalid:"Check the form, password confirmation, and minimum 12-character password.",
 failed:"Could not create this account. Review the details and try again.",
 configuration:"Account registration is unavailable."
};
export default async function CreateInkAccount({searchParams}:{searchParams:Promise<{error?:string;role?:string}>}){
 const {error,role}=await searchParams;
 return <main className="ink-signup"><div className="ink-signup-shell">
  <section className="ink-signup-intro"><div>
   <div className="press-wordmark">MangaLightnovel</div>
   <h1>Join MangaLightnovel</h1>
   <p>One Manga &amp; Light Novel space for people who read and for independent authors who want to submit original work.</p>
  </div>
  <p className="ink-signup-note">Browse digital and printed editions. Authorized previews are free. Authors complete a one-time qualification review. Publishers also require the department’s invitation and approval.</p>
  </section>
  <section className="ink-signup-form">
   <h2>Create account</h2><p>Start with a few details. You can sign in after completing email verification.</p>
   {error&&<p className="ink-message" role="alert">{errors[error]??errors.failed}</p>}
   <form action={register}>
    <fieldset className="ink-role-choices"><legend>How will you use MangaLightnovel?</legend>{[{id:"reader",label:"Read books",desc:"Browse, buy and read manga or light novels.",Icon:BookOpen},{id:"creator",label:"Publish my own work",desc:"Create an author account, then complete one-time qualification.",Icon:PenLine},{id:"publisher",label:"Represent a publisher",desc:"Register an applicant account; department invitation and verification are required.",Icon:Building2}].map(({id,label,desc,Icon})=><label key={id} className="ink-role-choice"><input type="radio" name="account_type" value={id} defaultChecked={id===(role==="creator"||role==="publisher"?role:"reader")} required/><Icon size={22} aria-hidden="true"/><span><strong>{label}</strong><small>{desc}</small></span></label>)}</fieldset>
    <label htmlFor="ink-email">Email address<input id="ink-email" name="email" type="email" autoComplete="email" maxLength={254} required/></label>
    <NewPasswordFields/>
    <SubmitButton pendingLabel="Creating account…">Create account</SubmitButton>
   </form>
   <p className="ink-subtext">After registration, verify your email. Supplier approval does not authorize individual titles for publication.</p>
   <Link href="/login" className="ink-text-link">Already registered? Sign in</Link>
  </section>
 </div></main>;
}
