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
