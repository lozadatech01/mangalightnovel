import {LocalPortalChrome} from "@/app/components/portal-chrome";
import WorkspaceSwitch from "./workspace-switch";
import SubmitButton from "@/app/components/feedback/submit-button";
import Link from "@/app/components/workspace-link";
import { signOut } from "@/app/actions/auth";
import { accountLabels, supplierWorkPanelName } from "@/lib/portal/config";

type SupplierPanelHeaderProps = {
  current: "overview" | "supply" | "application" | "messages" | "statements" | "payouts";
  displayName: string;
  accountType: string;
  canMessage?: boolean;
  title: string;
  description?: string;
};

export default function SupplierPanelHeader({
  current,
  displayName,
  accountType,

  title,
  description,
}: SupplierPanelHeaderProps) {
  const workPanel = supplierWorkPanelName(accountType);


  return <>
    <header className="sr-top sp-head">
      <div>
        <span className="sr-kicker">Loxada Ink · Supplier workspace</span>
        <h1>{title}</h1>
        <p>{displayName} · {accountLabels[accountType] ?? "Supplier"}</p>
        {description ? <p>{description}</p> : null}
      </div>
      <LocalPortalChrome><div><WorkspaceSwitch from="supplier"/><form action={signOut}>
        <SubmitButton className="sp-signout" pendingLabel="Signing out…">Sign out</SubmitButton>
      </form></div></LocalPortalChrome>
    </header>
    <LocalPortalChrome><nav className="sp-nav editorial-supplier-nav" aria-label="Supplier panel navigation">
      <Link href="/portal/supplier/overview" aria-current={current==="overview"?"page":undefined}>Overview</Link>
      {workPanel && <Link href="/portal/supply" aria-current={current==="supply"?"page":undefined}>{workPanel}</Link>}
      <Link href="/portal/messages" aria-current={current==="messages"?"page":undefined}>Messages</Link>
      <details className="supplier-business-menu" open={["statements","payouts","application"].includes(current)}><summary>Publishing &amp; finance</summary><div><Link href="/portal/print-quotes">Print quotes</Link>
      <Link href="/portal/contracts">Print contracts</Link>
      <Link href="/portal/settlements">Print settlements</Link>
      <Link href="/portal/statements" aria-current={current==="statements"?"page":undefined}>Statements</Link>
      <Link href="/portal/payouts" aria-current={current==="payouts"?"page":undefined}>Payouts</Link>
      <Link href="/portal/application" aria-current={current==="application"?"page":undefined}>Application</Link></div></details>
    </nav></LocalPortalChrome>
  </>;
}
