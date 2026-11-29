import type { ReactNode } from "react";

export default function AuthCard({children}:{children:ReactNode}) {
  return <main className="press-auth">
    <div className="press-cover">
      <div className="press-wordmark">Loxada <i>Ink</i></div>
      <div className="press-cover-title">Manga &amp;<br/>Light Novel</div>
      <div className="press-cover-art" aria-hidden="true" />
    </div>
    <section className="mn-login-sheet">{children}</section>
  </main>;
}
