import SubmitButton from "@/app/components/feedback/submit-button";
import Link from "next/link";
import {register} from "@/app/actions/auth";
import NewPasswordFields from "./password-fields";

const errors:Record<string,string>={
 invalid:"Check the form, password confirmation, and minimum 12-character password.",
 failed:"Could not create this account. Review the details and try again.",
 configuration:"Account registration is unavailable."
};
export default async function CreateInkAccount({searchParams}:{searchParams:Promise<{error?:string;role?:string}>}){
 const {error,role}=await searchParams;
 return <main className="ink-signup"><div className="ink-signup-shell">
  <section className="ink-signup-intro"><div>
   <div className="press-wordmark">Loxada <i>Ink</i></div>
   <h1>Join Loxada Ink</h1>
   <p>One Manga &amp; Light Novel space for people who read and for independent authors who want to submit original work.</p>
  </div>
  <p className="ink-signup-note">Browse digital and printed editions. Authorized previews are free. Authors and publishers can apply after confirming their email.</p>
  </section>
  <section className="ink-signup-form">
   <h2>Create your account</h2><p>Start with a few details. You can sign in after completing email verification.</p>
   {error&&<p className="ink-message" role="alert">{errors[error]??errors.failed}</p>}
   <form action={register}>
    <label>Account type<select name="account_type" defaultValue={role==="creator" || role==="publisher" ? role : "reader"}>
     <option value="reader">Reader</option>
     <option value="creator">Independent author</option>
     <option value="publisher">Publisher</option>
    </select></label>
    <label htmlFor="ink-email">Email address<input id="ink-email" name="email" type="email" autoComplete="email" maxLength={254} required/></label>
    <NewPasswordFields/>
    <SubmitButton pendingLabel="Creating account…">Create account</SubmitButton>
   </form>
   <p className="ink-subtext">Creating an author account does not authorize publication. Publishing rights and manuscripts are reviewed separately.</p>
   <Link href="/login" className="ink-text-link">Already registered? Sign in</Link>
  </section>
 </div></main>;
}
