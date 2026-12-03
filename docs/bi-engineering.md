# BI & analytics engineering — second branch application
Skill v1.0.0 (2026-12-03). This is an implementation adapter, not a substitute for the complete skill package.

## Decision and data contract
Preserve the locked V1 baseline where not superseded by the selected V2 decisions: https://github.com/hilocarloarmenion03/admin/blob/second/loxada/v2/decisions.md . The latest diary is https://github.com/hilocarloarmenion03/admin/blob/second/loxada/diary.md .
Use the shared OLAP standard on second: https://github.com/hilocarloarmenion03/admin/blob/second/loxada/olap-reporting.md .
Separate operational CRUD and analytics. Define process, grain, dimensions, measure, coverage, authority, source and business date before adding a metric. Manila calendar, PHP centavos, independent department identities. No ads. Do not infer a unique cross-department person from email. HQ receives only approved released aggregates; no raw identity sharing.
Reuse existing migrations, marts, role gates and cube queries. Keep atomic events and periodic balances separate. Ratios recompute from numerator/denominator; distinct counts at their supported grain; inventory and active plans use closing balances, never sum across time.
Provide slice/dice/pivot/drill-up/down and exact authorized drill-through where meaningful. Missing combinations, withheld or unverified periods are unavailable, not zero. Preserve filters on drill and pivot. No fictional data. Validate coverage, duplicates, period boundaries, security and reconciliation. Keep evidence sources, source revisions and release approvals governed by existing operator workflows.
Forecasts: six consecutive verified closed months, compare trailing-three-month baseline to last-month naive baseline on three rolling observations; disclose both MAEs and do not claim predictive accuracy from this small sample. Diagnostic comparison is not causal inference. Prescriptive review is advisory, never a spending approval. No model or invented targets when coverage is missing.

## Release boundary
Release verified changes from second to production per AGENTS.md; verify database dependencies, exact deployment commit and canonical domain. Report incomplete live checks. Run node --test tests/insights.test.mjs with Node supporting TypeScript stripping, existing repo tests, build, SQL migration tests (where applicable), authenticated report and role-boundary checks before claiming full readiness. No fabricated production records.

## System-specific implementation
Manga: editorial workspace; reading starts at closed Manila month with independently recorded coverage cutoff, existing title/chapters and reader cube; printed sales from delivered editions, credits on effective date. V2 digital volumes individually sold, default 80/20 net split, no advertising. Financial forecasting requires reconciled finance sources. Do not restore obsolete Ad Settlements.
