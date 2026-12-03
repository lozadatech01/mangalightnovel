# Loxada department portal

- For any analytics or reporting work, follow the [Loxada OLAP reporting standard](https://github.com/hilocarloarmenion03/admin/blob/main/loxada/olap-reporting.md) and the [department BI guide](docs/bi-standard.md). Keep operational forms separate from reports.
- For supplier application decisions, only an exact pending submission can be reviewed. Preserve the submission revision check and the read-only record for saved decisions.
- Use real, authorized evidence in application reports. Leave unavailable measures explicitly unavailable. Keep fixtures and invented metrics out of app data, dashboards, and exports.
- Apply the [BI engineering implementation contract](docs/bi-engineering.md) for analytics work; read the latest V2 decisions and diary before changing metric or business semantics.
- Work on `second` and release every completed, verified update to the existing Vercel production project. Verify the production commit, READY state and main domain; report blockers and never claim an unverified release. Preserve department-specific UI, use **Create account** for public registration links/headings, and never introduce public HQ/staff registration.
