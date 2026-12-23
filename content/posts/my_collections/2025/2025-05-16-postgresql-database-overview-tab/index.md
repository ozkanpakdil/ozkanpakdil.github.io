---
title: "PostgreSQL Database Overview Tab in Redgate Monitor"
date: 2025-05-16
draft: false
description: "A preview of the PostgreSQL Database Overview tab: every database on a server in one place, with table and index sizes, key performance metrics, and the index sampling work behind the smarter recommendations."
tags: ["postgresql", "monitoring", "indexes", "database-overview", "redgate-monitor"]
categories: ["LinkedIn", "Databases"]
cover:
    image: cover.webp
    alt: "PostgreSQL Database Overview feature in Redgate Monitor"
---

This week we announced the preview release of the **PostgreSQL Database Overview** feature in [Redgate Monitor](https://www.red-gate.com/products/redgate-monitor/). You can try it by downloading [Redgate Monitor Web Service 14.0.58.16747](https://download.red-gate.com/checkforupdates/RedgateMonitorWebService/RedgateMonitorWebService_14.0.58.16747.exe).

## What's new

PostgreSQL allows multiple databases per server, but until now accessing them in Redgate Monitor meant scrolling to the bottom of the server overview page — not ideal. With the new **Databases** tab we're making it much easier and faster to reach all your PostgreSQL databases in one place.

You'll find the new tab at the top of the server overview page, as shown below.

![The new Databases tab on the server overview page](databases-tab.webp)

Once inside the tab you get a list of all databases on the server. Clicking any database opens its overview.

![Selected database overview page](database-overview.webp)

## What's included

The overview provides in-depth insight such as:

- Total size of tables and indexes
- Key performance metrics
- Index sampling and monitoring improvements

We've been working hard on index sampling to give DBAs better visibility and smarter recommendations. After extensive benchmarking and team discussions our goal is clear: deliver the most performant and insightful index monitoring experience possible.

Stay tuned.

---

*Originally published on [LinkedIn](https://www.linkedin.com/pulse/postgresql-database-overview-tab-%C3%B6zkan-pakdil-84b8e/) on 16 May 2025.*
