# Manga & Light Novel UI/UX breadth-first review

Scope: existing four roles, preserve business and backend. Every level is audited across all roles before starting the next. Build/test success is not authenticated visual acceptance. Status is tracked at level granularity, not as an ever-growing feature list.

| Level | Scope | Status |
|---|---|---|
| 0 | Public entry, sign-in, role selection, onboarding routing, account switching | First implementation pass |
| 1 | All four role shells and primary/contextual navigation | First implementation pass |
| 2 | Main landing workspaces and major section indexes for Reader, Author, Publisher, Administrator | Review next |
| 3 | End-to-end recurring tasks and handoffs (title delivery, checkout, editorial review, procurement, reporting) | Existing workflows; review after level 2 |
| 4 | Individual detail views, forms, tables, errors, mobile/keyboard states | Review after level 3 |
| 5 | Authenticated desktop/mobile acceptance, first-use walkthrough, fix actual defects | Open |

## Rules
- Affordance/signifiers: visible interactions look clickable, read-only records do not; consistent primary, secondary and destructive treatments.
- Workflow: prerequisites shown before actions, state-aware onboarding, next action and reason; no new business roles or authority.
- Hierarchy/visual weight: recognizable title, selected area and primary action; group relevant functions, use spacing before borders; low-priority history behind disclosure. Global navigation stronger than local navigation.
- Preserve real URLs and role-based guards. No false feature claims; read-only financial history remains accessible via the account menu for suppliers waiting for verification.
- Validate target recognition, 44px interaction targets, keyboard focus, narrow viewport and actual action outcome.

## Level 0–1 pass
- Registration shows distinct reader/author/publisher choices and the existing invitation/qualification prerequisites. No registration policy change. Sign-in label describes email address.
- Author and publisher entry routes gate normal workspace by existing verification; completed qualification is under account menu. Unverified supplier navigation exposes Getting started and Messages with existing financial records in a secondary menu.
- Reader: Browse, Library, Orders; contextual Order history / Purchase support with exact active state.
- Admin: Overview, Publishing, Suppliers, Reader care, Accounts, Finance, Intelligence. Finance review/settlements/statements/payouts/reporting/disclosure separated from analytics; qualification under Suppliers; all 29 existing destinations retained. Active routes include query views and nested detail pages. No redundant rail on single-section groups. Account menu consolidates identity, switch and sign out.
- Prior deep Author Content studio work preserved; do not revisit lower levels until all main workspaces are reviewed.
References: https://www.nngroup.com/articles/ten-usability-heuristics/ ; https://www.nngroup.com/articles/local-navigation/ ; https://www.nngroup.com/articles/ia-study-guide/ ; https://design-system.service.gov.uk/patterns/navigate-a-service/ .

## Manual QA exceptions — supplier Publishing/Finance and image save
User screenshots showed inconsistent black native fields on light pages, green/blue actions, empty financial records without useful next steps, an oversized print quote form, and image save rejected. These are concrete defects discovered during manual QA, not a new depth-first scope.
- Supplier Publishing and Finance use coherent headings, form surfaces, accent, readable records and contextual empty states. Quote index lists eligible titles and shows a form only after selecting one; statements display human-readable months; no-statement state is not represented as zero earnings; empty payouts/settlements point to the relevant preceding step. Existing supplier and staff contract/settlement permissions and RPCs retained.
- Image storage filename validation had a double-escaped literal dot; correct to [.] in both the constraint and owner-checked save RPC. Rollback verified valid path accepted, wrong title path rejected and missing storage object rejected. Actual file upload still needs browser verification. Client file errors distinguish size, decoding, storage, server validation, and save uncertainty. Images exceeding request limit may be optimized locally (up to 15 MB original, 768 KiB submitted), preview before save. No originals sent externally.
- Content format choice: manga image; light novel write/paste or UTF-8 TXT import. PDF and EPUB not yet implemented, explicitly unavailable rather than fake file pickers. Current reading/delivery model stores ordered page images or text; future PDF/EPUB import must parse privately, preserve order and make author review/confirm before the existing rights delivery, not introduce an unsupported published file. Package registry unavailable in local environment; no new dependencies added. Do not declare full breadth-first level 2 complete from this targeted fix.

## Level 2 — main-workspace pass across all roles
- Reader: prioritize book discovery/search and sale editions on Browse; saved items and account activity remain available in Library; purchased volumes have direct first-chapter action and expandable chapter list (not a resume-progress claim); order list emphasizes status/total, retains payment checks, support and details. Existing RPCs, local saved items and search history preserved. No invented covers.
- Author and Publisher: task-oriented title index with prominent create only after existing qualification, clear draft/submitted filters and record actions. Overview prioritizes title work and conversation, not repeated account status. Publishing/Finance index refinements from prior QA remain.
- Administrator: overview surfaces nonzero attention queues, then operational areas and quieter reference/analysis links. Counts are not new authority. Submission index has recognizable review action and context; published book index heading aligned. Other detailed admin queue/form views remain for subsequent breadth-first passes.
- User flagged Publishing rights and Delivery & release screens (Dec 9). Record for Level 3 workflow / Level 4 detail audit, not another isolated deep-screen change now. No business rules, permissions or schema changes in this batch. Authenticated visual acceptance remains outstanding.

## Manual QA exception — inline title history
User requested an immediately testable change comparison. Author and Publisher title history stays collapsed, then opens a descending timeline with one historical comparison at a time. Lazy owner-checked reads through existing supplier_work_read; no browser-supplied actor, no writes. Compare the exact saved metadata and submission state against the latest saved head; detect changed head, distinguish missing values, preserve ordered credits, ignore JSON object key order. Full older metadata is accessible inline as read only. Explicitly not a manuscript backup or restoration feature. No new business function or schema change. Resume level 2 after this targeted refinement.

## Overview refinement — supplier workspace
User chose to retain Overview after manual review. Move the standalone solid creation action into My titles as a quieter outlined New title link. Use one shared centered reading column for the welcome heading and both cards; preserve responsive wrapping, title metrics and conversation state. The primary creation action on the actual My titles index is unchanged. Shared Author/Publisher overview only; no business logic change. Verify authenticated visual appearance after deployment.

## My titles lifecycle index — manual QA revision
User retained the existing list layout but requested meaningful publishing stages and contextual next actions. Owner-checked bounded manga_my_title_lifecycle RPC reads current-revision feedback, existing digital workflow status, exact print quotation/contract and released edition bindings across all revisions. Does not grant authority or mutate business state. Filter All/Drafts/In progress/Published; Published means actual released edition records (including prior revisions and subsequently paused/ended sales), not guaranteed active stock or reading access. A new draft may overlap Published. Existing Overview submitted link retains all submissions filter. Status unknown/stale is not presented as a review outcome; filters are scoped to loaded page. Archived not implemented because there is no archive lifecycle. Title creation and detail workflows remain unchanged; no new cover, permanent management workspace or performance feature. Distinguish status, secondary timestamps and contextual row action; avoid competing solid buttons except actual attention/delivery actions. Browser acceptance remains pending.

## Title details — form consistency and resume
Manual QA showed bare form controls after removal of the enclosing card. Added self-contained shared supplier form styles for labels, editable controls, actions, focus, disabled states, spacing and light color scheme. Author Details uses a dedicated controlled form: title, content type and language, read-only automatic format, compact disabled undo/redo, readiness indicator and one primary action. Unchanged valid saved draft links directly to Content without writing a revision; edits/new drafts still use existing owner-checked server save. Continue draft resolves the next stage from actual saved title metadata on the server; invalid or unsupported details keep Content/Rights locked for draft. Does not infer that manuscript preparation is finished or change publishing approval. Existing history and business permissions preserved. Browser visual acceptance remains outstanding. No database changes.

## Private manuscript document import
Author Content studio supports PDF to ordered manga images or selectable light-novel text, EPUB XHTML spine text, CBZ/ZIP and multiple image files, UTF-8 TXT. Same-origin pinned PDF.js assets; local browser conversion; no external conversion or active EPUB HTML. Preview imported pages before explicitly appending to selected volume/chapter. Per-page owner-checked append RPC via existing private save; never overwrite an existing page; partial progress reported and reload required after an interruption. Bounds: 40 MB input, 100 prepared pages per import, 1000/chapter, 10000/title, archive entry size and decompression checks. No DRM, OCR, preservation of EPUB styling or images, native document viewer, automatic chapter mapping, or changes to publishing rights/delivery. Verify real browser import before acceptance.
