---
type: Power Query Connector
title: Celonis EMS
description: Connect to Celonis EMS
tags: [usernamepassword]
x-pqkb-publisher: Celonis
x-pqkb-version: 3.0.1
sources:
- id: file-1
  resource: https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Celonis.m
  title: Celonis.m
- id: file-2
  resource: https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Table.ToNavigationTable.pqm
  title: Table.ToNavigationTable.pqm
resource: https://content.prod.powerquery.microsoft.com/api/certifiedExtensions/Celonis/3.0.1/Celonis_3.0.1.pqx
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
| Celonis | 3.0.1 | UsernamePassword |

# Source files

* [Celonis.m](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Celonis.m)
* [Table.ToNavigationTable.pqm](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Table.ToNavigationTable.pqm)

# Certification checklist

Microsoft's published certification rules, checked by reading this version's source ([archived rules](https://web.archive.org/web/20240809185021/https://learn.microsoft.com/en-us/power-query/connector-certification)). Review means the code needs judgement; this is not Microsoft's review.

| Rule | Level | Status | Details |
| --- | --- | --- | --- |
| Use section document format. | MUST | Pass | Section document. [Celonis.m line 2](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Celonis.m#L2) |
| Contain a version header above the section document. | MUST | Pass | Version header present. [Celonis.m line 1](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Celonis.m#L1) |
| Provide function documentation metadata. | MUST | Pass | Documentation metadata present. [Celonis.m line 51](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Celonis.m#L51) |
| Have a TestConnection handler. | MUST | Pass | TestConnection defined for Celonis. [Celonis.m line 25](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Celonis.m#L25) |
| Name shared functions DataSourceKind.FunctionName, without 'Power BI', 'Connector', or 'API'. | MUST | Pass | Shared functions: Celonis.Navigation, Celonis.KnowledgeModels. [Celonis.m line 58](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Celonis.m#L58) |
| Set the Beta flag to true on the initial release. | MUST | Info | Beta = false in this version. [Celonis.m line 35](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Celonis.m#L35) |
| Have icons. | SHOULD | Pass | Publish record sets icons. [Celonis.m line 39](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Celonis.m#L39) |
| Provide a navigation table. | SHOULD | Pass | Builds a navigation table. [Celonis.m line 79](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Celonis.m#L79) |
| Place UI strings in resources.resx. | SHOULD | Pass | Uses Extension.LoadString. [Celonis.m line 30](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Celonis.m#L30) |
| Send credentials only over HTTPS. | SECURITY | Pass | Validates the https scheme. [Celonis.m line 66](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Celonis.m#L66) |
| Pass credentials in a GET query only through CredentialQueryString. | SECURITY | Pass | No credential in a Query record. |
| Gate tracing behind a flag that is off at submission. | SECURITY | N/A | No Diagnostics tracing. |
| Never evaluate user-provided or fetched expressions. | SECURITY | Pass | Only the module loader evaluates packaged files. [Celonis.m line 462](https://github.com/back1ply/power-bi-custom-connectors-source-code/blob/main/connectors/Celonis/Celonis.m#L462) |
