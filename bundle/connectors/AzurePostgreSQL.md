---
type: Power Query Connector
title: Azure Database for PostgreSQL
description: Connect to Azure Database for PostgreSQL
tags: [aad, usernamepassword]
x-pqkb-publisher: Microsoft
x-pqkb-version: 1.3.3
sources:
- id: file-1
  resource: https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/AzurePostgreSQL/AzurePostgreSQL.pq
  title: AzurePostgreSQL.pq
resource: https://content.prod.powerquery.microsoft.com/api/certifiedExtensions/AzurePostgreSQL/1.3.3/AzurePostgreSQL_1.3.3.pqx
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
| Microsoft | 1.3.3 | Aad, UsernamePassword |

# Source files

* [AzurePostgreSQL.pq](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/AzurePostgreSQL/AzurePostgreSQL.pq)

# Certification checklist

Microsoft's published certification rules, checked by reading this version's source ([archived rules](https://web.archive.org/web/20240809185021/https://learn.microsoft.com/en-us/power-query/connector-certification)). Review means the code needs judgement; this is not Microsoft's review.

| Rule | Level | Status | Details |
| --- | --- | --- | --- |
| Use section document format. | MUST | Pass | Section document. [AzurePostgreSQL.pq line 3](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/AzurePostgreSQL/AzurePostgreSQL.pq#L3) |
| Contain a version header above the section document. | MUST | Pass | Version header present. [AzurePostgreSQL.pq line 2](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/AzurePostgreSQL/AzurePostgreSQL.pq#L2) |
| Provide function documentation metadata. | MUST | Pass | Documentation metadata present. [AzurePostgreSQL.pq line 132](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/AzurePostgreSQL/AzurePostgreSQL.pq#L132) |
| Have a TestConnection handler. | MUST | Pass | TestConnection defined for AzurePostgreSQL. [AzurePostgreSQL.pq line 169](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/AzurePostgreSQL/AzurePostgreSQL.pq#L169) |
| Name shared functions DataSourceKind.FunctionName, without 'Power BI', 'Connector', or 'API'. | MUST | Pass | Shared functions: AzurePostgreSQL.Database. [AzurePostgreSQL.pq line 44](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/AzurePostgreSQL/AzurePostgreSQL.pq#L44) |
| Set the Beta flag to true on the initial release. | MUST | Info | No Beta flag in the Publish record. |
| Have icons. | SHOULD | Pass | Publish record sets icons. [AzurePostgreSQL.pq line 195](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/AzurePostgreSQL/AzurePostgreSQL.pq#L195) |
| Provide a navigation table. | SHOULD | Pass | Navigation comes from the source function. [AzurePostgreSQL.pq line 56](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/AzurePostgreSQL/AzurePostgreSQL.pq#L56) |
| Place UI strings in resources.resx. | SHOULD | Pass | Uses Extension.LoadString. [AzurePostgreSQL.pq line 70](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/AzurePostgreSQL/AzurePostgreSQL.pq#L70) |
| Send credentials only over HTTPS. | SECURITY | Review | Credentials used; no explicit https check found. [AzurePostgreSQL.pq line 56](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/AzurePostgreSQL/AzurePostgreSQL.pq#L56) |
| Pass credentials in a GET query only through CredentialQueryString. | SECURITY | Pass | No credential in a Query record. |
| Gate tracing behind a flag that is off at submission. | SECURITY | N/A | No Diagnostics tracing. |
| Never evaluate user-provided or fetched expressions. | SECURITY | N/A | No Expression.Evaluate use. |
