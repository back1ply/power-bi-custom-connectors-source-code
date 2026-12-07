---
type: Power Query Connector
title: Microsoft Outlook Mail
description: Connect to Outlook Mail mail folders
tags: [aad]
x-pqkb-publisher: Microsoft
x-pqkb-version: 1.0.12
sources:
- id: file-1
  resource: https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/MicrosoftGraphMail/MicrosoftGraphMail.pq
  title: MicrosoftGraphMail.pq
resource: https://content.prod.powerquery.microsoft.com/api/certifiedExtensions/MicrosoftGraphMail/1.0.12/MicrosoftGraphMail_1.0.12.pqx
generated:
  by: process:pqkb-build
  at: '2026-12-07T13:50:57Z'
verified:
  by: process:pqkb-refresh
  at: '2026-12-07T13:50:57Z'
stale_after: '2026-12-21T13:50:57Z'
---

| Publisher | Version | Authentication |
| --- | --- | --- |
| Microsoft | 1.0.12 | Aad |

# Source files

* [MicrosoftGraphMail.pq](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/MicrosoftGraphMail/MicrosoftGraphMail.pq)

# Certification checklist

Microsoft's published certification rules, checked by reading this version's source ([archived rules](https://web.archive.org/web/20240809185021/https://learn.microsoft.com/en-us/power-query/connector-certification)). Review means the code needs judgement; this is not Microsoft's review.

| Rule | Level | Status | Details |
| --- | --- | --- | --- |
| Use section document format. | MUST | Pass | Section document. [MicrosoftGraphMail.pq line 11](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/MicrosoftGraphMail/MicrosoftGraphMail.pq#L11) |
| Contain a version header above the section document. | MUST | Pass | Version header present. [MicrosoftGraphMail.pq line 1](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/MicrosoftGraphMail/MicrosoftGraphMail.pq#L1) |
| Provide function documentation metadata. | MUST | Pass | Documentation metadata present. [MicrosoftGraphMail.pq line 56](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/MicrosoftGraphMail/MicrosoftGraphMail.pq#L56) |
| Have a TestConnection handler. | MUST | Pass | TestConnection defined for MicrosoftGraphMail. [MicrosoftGraphMail.pq line 78](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/MicrosoftGraphMail/MicrosoftGraphMail.pq#L78) |
| Name shared functions DataSourceKind.FunctionName, without 'Power BI', 'Connector', or 'API'. | MUST | Pass | Shared functions: MicrosoftGraphMail.Contents. [MicrosoftGraphMail.pq line 13](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/MicrosoftGraphMail/MicrosoftGraphMail.pq#L13) |
| Set the Beta flag to true on the initial release. | MUST | Info | Beta = true in this version. [MicrosoftGraphMail.pq line 93](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/MicrosoftGraphMail/MicrosoftGraphMail.pq#L93) |
| Have icons. | SHOULD | Pass | Publish record sets icons. [MicrosoftGraphMail.pq line 96](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/MicrosoftGraphMail/MicrosoftGraphMail.pq#L96) |
| Provide a navigation table. | SHOULD | Fail | No navigation table found. |
| Place UI strings in resources.resx. | SHOULD | Pass | Uses Extension.LoadString. [MicrosoftGraphMail.pq line 31](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/MicrosoftGraphMail/MicrosoftGraphMail.pq#L31) |
| Send credentials only over HTTPS. | SECURITY | Review | Credentials used; no explicit https check found. [MicrosoftGraphMail.pq line 117](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/MicrosoftGraphMail/MicrosoftGraphMail.pq#L117) |
| Pass credentials in a GET query only through CredentialQueryString. | SECURITY | Pass | No credential in a Query record. |
| Gate tracing behind a flag that is off at submission. | SECURITY | N/A | No Diagnostics tracing. |
| Never evaluate user-provided or fetched expressions. | SECURITY | N/A | No Expression.Evaluate use. |
