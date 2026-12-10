"use client";

import CreatorRightsFields from "./creator-rights-fields";
import CreatorDetailsForm from "./creator-details-form";
import "./supplier-form.css";
import { decodeRights, readRights } from "@/lib/portal/creator-intake";
import { useActionState, useId, useState } from "react";
import {useFormHistory} from "@/lib/portal/form-history";
import { saveSupplyWork } from "@/app/actions/supply-work";
import { displayValue, supplyFieldsForStep, type CreatorTitleStep, type SupplyProfile, type Values } from "@/lib/portal/supply-model";

type SupplyFormProps = {
  profile: SupplyProfile;
  item: string;
  invitation: string | null;
  revision: number;
  title: string;
  values: Values;
  canSubmit: boolean;
  titleStep?: CreatorTitleStep;
  savedDraft?: boolean;
};
export default function SupplyForm(props:SupplyFormProps){
 if(props.titleStep==="details")return <CreatorDetailsForm item={props.item} invitation={props.invitation} revision={props.revision} title={props.title} values={props.values} savedDraft={!!props.savedDraft}/>;
 return <GeneralSupplyForm {...props}/>;
}
function GeneralSupplyForm({ profile, item, invitation, revision, title, values, canSubmit, titleStep }: SupplyFormProps) {
  const [result, action, saving] = useActionState(saveSupplyWork, { error: "" });
  const helpId = useId();
  const savedRights = readRights(values);
  const required=supplyFieldsForStep(profile.fields,titleStep).filter(f=>f.required&&(titleStep!=="rights"||f.key==="claim_evidence"));
  const initialKind=String(values.content_kind??"");
  const [kind,setKind]=useState(initialKind);
  const format=kind==="MANGA"?"pages":kind==="LIGHT_NOVEL"?"text":"";
  const initialMissing=required.filter(f=>f.key==="format"&&titleStep==="details"?!initialKind:!displayValue(f,values[f.key]).trim()).map(f=>f.label);
  const [missing,setMissing]=useState(initialMissing);
  const titleLimit = 160;

  const updateMissing=(form:HTMLFormElement)=>{const data=new FormData(form);const k=String(data.get("content_kind")??"");if(titleStep==="details")setKind(k);setMissing(required.filter(f=>f.key==="format"&&titleStep==="details"?!(k==="MANGA"||k==="LIGHT_NOVEL"):!String(data.get(f.key)??"").trim()).map(f=>f.label));};
  const history=useFormHistory(["title",...supplyFieldsForStep(profile.fields,titleStep).filter(f=>titleStep!=="rights"||f.key==="claim_evidence").map(f=>f.key)],updateMissing);
  return <form className="sp-form ink-supplier-form" data-step={titleStep??"general"} ref={history.ref} action={action} key={result.reset} onFocusCapture={e=>history.begin(e.currentTarget)} onChange={e=>{updateMissing(e.currentTarget);history.record(e.currentTarget);}} onSubmit={()=>history.clear()}>
    <input type="hidden" name="item" value={item} />
    <input type="hidden" name="invitation" value={invitation ?? ""} />
    <input type="hidden" name="expected" value={revision} />
    {titleStep ? <input type="hidden" name="titleStep" value={titleStep} /> : null}
    {result.error ? <p role="alert" className="sr-alert">{result.error}</p> : null}
    {titleStep !== "rights" ? <label>Title<input name="title" required minLength={2} maxLength={titleLimit}
      defaultValue={result.attempted?.title ?? title} /></label> : null}
    {titleStep==="rights"&&<div className="ink-form-heading"><div><h2>Publishing rights</h2><p>Tell us who can authorize publication and the scope of your permission.</p></div></div>}
    {titleStep === "rights" ? <CreatorRightsFields initial={decodeRights(result.attempted?.creatorRights ?? "") ?? savedRights} saved={savedRights} /> : null}
    {titleStep === "rights" && typeof values.contributors === "string" ? <p className="sr-note">Earlier versions contain the original notes. Add the people and territory here to use the structured form.</p> : null}
    {supplyFieldsForStep(profile.fields, titleStep).filter(field => titleStep !== "rights" || field.key === "claim_evidence").map(field => {
      if(titleStep==="details"&&field.key==="format")return <div key="format"><span className="sr-note">Content format (determined by content type)</span><input type="hidden" name="format" value={format}/><p><strong>{format==="pages"?"Page images":format==="text"?"Text":"Choose the content type first"}</strong></p>{values.format==="epub"&&<p className="sr-note">EPUB is not supported in the current digital workflow. Saving uses the supported format above; prior versions are retained.</p>}</div>;
      const value = result.attempted?.[field.key] ?? displayValue(field, values[field.key]);
      const description = field.help ? `${helpId}-${field.key}` : undefined;
      const legacyChoice = field.choices && value && !Object.hasOwn(field.choices, value);
      const input = { name: field.key, defaultValue: value, "aria-describedby": description };
      const control = <>
        <label>{field.label}
          {field.type === "choice"
            ? <select {...input} required={titleStep==="details"&&field.required}><option value="">Select</option>
                {legacyChoice ? <option value={value} disabled>{value} (previous value)</option> : null}
                {Object.entries(field.choices ?? {}).filter(([code])=>titleStep!=="details"||field.key!=="format"||code!=="epub"||code===value).map(([code, label]) => <option key={code} value={code}>{label}</option>)}
              </select>
            : field.type === "long"
              ? <textarea {...input} maxLength={field.maxLength} rows={3} />
              : field.type === "money" || field.type === "integer"
                ? <input {...input} type="number" min={field.type === "money" ? 0 : 1}
                    max={field.type === "money" ? "9999999999.99" : 999999999} step={field.type === "money" ? "0.01" : "1"} />
                : <input {...input} type={field.type === "date" ? "date" : "text"} maxLength={field.maxLength} />}
        </label>
        {field.help ? <p className="sr-note" id={description}>{field.help}</p> : null}
      </>;
      return titleStep === "rights" && !field.required
        ? <details key={field.key} open={Boolean(value)}>
            <summary>Add supporting references (optional)</summary>
            <div className="mt-3">{control}</div>
          </details>
        : <div key={field.key}>{control}</div>;
    })}
    {titleStep==="rights"&&<p className="sr-note">Submitting sends this version to the editorial team. Your manuscript remains private until delivery is authorized.</p>}
    {titleStep!=="rights"&&required.length>0&&<p role="status">{required.length-missing.length} of {required.length} required details entered. {missing.length?"Still needed: "+missing.join(", "):"Ready to save and continue."}</p>}
    {titleStep!=="rights"&&<div className="sr-actions"><button type="button" disabled={saving||!history.undo} onClick={()=>history.step(-1)}>Undo edit</button><button type="button" disabled={saving||!history.redo} onClick={()=>history.step(1)}>Redo edit</button><small>Unsaved field changes only; saved revisions are not altered.</small></div>}
    <div className={"sr-actions"+(titleStep==="rights"?" rights-form-actions":"")}>
      <button name="intent" value="draft" disabled={saving||(titleStep==="details"&&missing.length>0)}>{saving ? "Saving…" : titleStep === "details" ? "Save and continue" : "Save draft"}</button>
      {canSubmit && titleStep !== "details" ? <button name="intent" value="submit" disabled={saving}>{titleStep==="rights"?"Submit rights for review":"Submit for review"}</button> : null}
    </div>
  </form>;
}
