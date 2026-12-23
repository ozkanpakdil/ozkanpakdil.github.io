---
title: "PostgreSQL Index Monitoring Update: Overview Tabs, Index Details and a New SQL Formatter"
date: 2025-06-30
draft: false
description: "A recap of the PostgreSQL work shipped in Redgate Monitor between May and June 2025: the Database Overview tab, table-level activity, index details, and an auto-formatting SQL viewer with working hover tooltips."
tags: ["postgresql", "indexes", "monitoring", "sql-formatter", "vacuum", "performance", "redgate-monitor"]
categories: ["LinkedIn", "Databases"]
cover:
    image: cover.webp
    alt: "PostgreSQL index monitoring in Redgate Monitor"
---

It's been a while since I last shared updates on our latest releases. Here's a quick recap of what we've rolled out recently for PostgreSQL in [Redgate Monitor](https://www.red-gate.com/products/redgate-monitor/).

## May release: Database Overview tab

We introduced the **Database Overview** tab, providing a high-level summary of database activity and performance.

![Databases on the monitored PostgreSQL entity](database-overview-tab.webp)

## 19 May: auto formatter

At the bottom of the interface you'll now find the index definition. While implementing this we overhauled the SQL code display across Redgate Monitor, adding:

- Line numbering
- Auto-formatting
- Code wrapping

These changes significantly improve readability across Top Queries and other key areas.

**Before**

![Unformatted SQL](sql-before.webp)

**After**

![Auto-formatted SQL](sql-after.webp)

## 12 June: Table Overview

This update brought detailed insights into table-level activity, including:

- **Query execution insights** — visualisations of index and sequential scan patterns
- **Table activity** — metrics on writes, updates, HOT updates and deletes
- **Vacuum details** — table-specific vacuum statistics for better maintenance visibility

![Table overview page](table-overview.webp)

## 24 June: Index Details

Our most recent release includes a comprehensive Index Details view, featuring:

- **Index metrics** — hit, read and fetch rates, and more
- **Usage statistics** — scan counts and access patterns

![Index details page](index-details.webp)

## Behind the scenes

This wasn't a simple cosmetic update. One of the biggest challenges was making sure our SQL analyzer kept providing accurate hover tooltips after auto-formatting. Formatting changes the structure and layout of the SQL code, so we had to refine how tooltip coordinates are calculated to keep everything aligned.

Thanks to the team's dedication the experience is now smoother and more polished than ever. We're excited about how these improvements help users understand and interact with their queries.

You can find all the new enhancements at [monitor.red-gate.com/GlobalDashboard](https://monitor.red-gate.com/GlobalDashboard), and the latest build that includes them is [Redgate Monitor Web Service 14.0.66.20235](https://download.red-gate.com/checkforupdates/RedgateMonitorWebService/RedgateMonitorWebService_14.0.66.20235.exe).

Stay tuned — more enhancements are on the way.

---

*Originally published on [LinkedIn](https://www.linkedin.com/pulse/postgresql-index-monitoring-update-%C3%B6zkan-pakdil-j4fle/) on 30 June 2025.*
