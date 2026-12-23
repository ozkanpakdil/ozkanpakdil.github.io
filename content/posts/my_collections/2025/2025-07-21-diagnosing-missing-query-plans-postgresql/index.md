---
title: "Diagnosing Missing Query Plans in Redgate Monitor for PostgreSQL"
date: 2025-07-21
draft: false
description: "Why a PostgreSQL query plan sometimes isn't there — auto_explain thresholds, sample rate, nested statements — and the Diagnose dialog we built in MUI and React to stop DBAs hunting through documentation."
tags: ["postgresql", "auto-explain", "query-plans", "performance", "monitoring", "react", "mui", "redgate-monitor"]
categories: ["LinkedIn", "Databases"]
cover:
    image: cover.webp
    alt: "Diagnose button replacing the missing query plan in Redgate Monitor for PostgreSQL"
---

Here is what my last two weeks went into at [Redgate](https://www.red-gate.com/products/redgate-monitor/). We are planning to bring more helpful guidance for PostgreSQL in Redgate Monitor.

At Redgate we're always looking for ways to make performance monitoring more intuitive and actionable. One area where users often needed more clarity was understanding *why* a query plan wasn't available for a PostgreSQL query in the Top Queries table.

![Top Queries in Redgate Monitor for PostgreSQL](top-queries.webp)

## The problem: missing query plans

Query plans are essential for understanding how PostgreSQL executes a query and where the performance bottlenecks might be. But there are several reasons why a plan might not be available:

- The query didn't meet the `auto_explain.log_min_duration` threshold
- The `auto_explain.sample_rate` was too low
- Nested statements weren't being logged
- Or simply, the query was too infrequent to be captured

Previously, users were left guessing or diving into documentation to troubleshoot these issues.

## The solution: a context-aware dialog

Now, when a query plan isn't available, Redgate Monitor displays a **Diagnose** button in place of the usual *View query plan* options. Clicking it opens a diagnostic dialog that:

- Lists the most common reasons a query plan might be missing
- Provides a **Show settings** option that compares your current PostgreSQL configuration with Redgate's recommended values
- Highlights mismatches clearly, so you know exactly what needs to change

No more guesswork.

![The Diagnose dialog listing likely causes and configuration mismatches](diagnose-dialog.webp)

## Built with MUI and React

The Diagnose dialog was built with [MUI (Material UI)](https://mui.com/) and [React](https://react.dev/). We made sure it is not only functional but visually consistent with the rest of the application.

## Why this matters

This feature was born out of real-world feedback and collaboration. We went back and forth on the details — which settings to show, how to present them, how much guidance to give — until we landed on something that is both informative and easy to use. It's a small change, but one that can make a real difference in how quickly and confidently you can troubleshoot PostgreSQL performance issues.

## Try it out

The new Diagnose button is live in [Redgate Monitor 14](https://download.red-gate.com/checkforupdates/RedgateMonitorWebService/RedgateMonitorWebService_14.0.71.22437.exe). If you're monitoring PostgreSQL instances, give it a try and see how it helps you resolve query plan issues faster.

There is more detail in the documentation: [PostgreSQL Top Queries — Diagnosing Missing Query Plans](https://documentation.red-gate.com/monitor14/postgresql-top-queries-239668446.html#PostgreSQLTopqueries-DiagnosingMissingQueryPlans).

---

*Originally published on [LinkedIn](https://www.linkedin.com/pulse/diagnosing-missing-query-plans-redgate-monitor-%C3%B6zkan-pakdil-2jl5e/) on 21 July 2025.*
