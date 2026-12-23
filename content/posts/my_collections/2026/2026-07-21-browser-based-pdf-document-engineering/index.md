---
title: "From Backend PDFs to Browser-Based Document Engineering"
date: 2026-07-21
draft: false
description: "What looked like an Export to PDF button turned into six months of TypeScript: generating a Model Card report in the browser, merging it with PDFs produced by a separate analytics service, and everything that breaks along the way."
tags: ["pdf", "typescript", "react", "pdfmake", "pdf-lib", "frontend", "html2canvas", "browser-apis"]
categories: ["LinkedIn", "Frontend"]
cover:
    image: cover.webp
    alt: "Browser-based PDF document engineering"
---

For most of my career, PDF generation meant backend code.

The first PDF systems I built were around 2008. Back then, generating documents on the server was the obvious choice: browsers were limited, JavaScript applications were relatively simple, and producing a complex document with charts, tables and formatting was usually a backend responsibility.

Over the last six months I worked on a [Model Card](https://go.documentation.sas.com/doc/en/mdlmgrcdc/v_069/mdlmgrug/n026ttfq4xcn5an19dpfo4jcyuqz.htm#p0fbp58crhese4n1pp8bhe9xl1ly) PDF export feature ([demo](https://communities.sas.com/t5/SAS-Communities-Library/Export-Your-Model-Card-PDF-Export-Available/ta/p/990922)), and it reminded me how much web development has changed. What initially looked like a straightforward "Export to PDF" button became one of the most technically interesting pieces of UI engineering I've worked on in years.

## The goal

The feature generates a comprehensive document containing six major sections:

- Overview
- Model Usage
- Data Summary
- Model Summary
- Model Audit
- Custom Charts

At a high level, users want a single professional document they can share with auditors, model governance teams, business stakeholders or regulators. At a technical level, the challenge was much more interesting.

## PDF generation isn't really one problem

When I started the project I thought the solution would be relatively simple: generate the document structure in the browser, capture some charts as images with [html2canvas](https://www.npmjs.com/package/html2canvas), append them to the PDF, export.

Reality had other plans.

The first five sections fit nicely into a browser-generated document. Tables, metadata, audit information, badges, summaries and images could all be assembled into a PDF using a client-side generation library, [pdfmake](https://www.npmjs.com/package/pdfmake).

The sixth section completely changed the architecture.

## The custom charts problem

The platform already contains advanced analytical visualisations, the kind you find in [SAS Visual Analytics](https://www.sas.com/en_gb/software/visual-analytics.html). My original assumption was that I could capture those visualisations using browser rendering techniques and insert them into the document as images.

For simpler content that approach works well. However, the analytical charts already had their own dedicated PDF export capability. Instead of taking screenshots and potentially losing fidelity, the better solution was to use the existing analytics export pipeline and consume the generated PDF output directly.

Suddenly the challenge was no longer "generate a PDF". The challenge became:

> Generate one PDF while incorporating pages that originate from another PDF generator.

That sounds small. It wasn't.

## When one PDF library isn't enough

One thing I learned quickly is that **PDF generation and PDF manipulation are two different problems.**

pdfmake was excellent at creating documents from scratch: pages, tables, headers, images, structured layouts. But it was not designed to take an existing binary PDF and modify it. For that I needed a second library, [pdf-lib](https://www.npmjs.com/package/pdf-lib).

The final implementation became a pipeline:

1. Generate the core report in the browser.
2. Request PDF output from the visual analytics service — the [getExportedReportPdf](https://developer.sas.com/rest-apis/visualAnalytics/getExportedReportPdf) REST endpoint.
3. Retrieve the binary PDF.
4. Merge both documents.
5. Recalculate page numbering.
6. Produce a seamless final export.

On paper those sound like six simple steps. In practice each one involved asynchronous operations, browser memory management, binary data handling, page sizing concerns, and a surprising number of edge cases.

## Browser development has changed

One realisation from this project was how powerful browsers have become. Fifteen years ago I would never have considered generating a sophisticated multi-section report entirely in the browser. Today we can:

- Generate large PDF documents
- Capture rendered UI components
- Process binary files
- Merge documents
- Handle asynchronous exports
- Provide real-time progress feedback

All without leaving the client application. The browser has effectively become an application platform rather than a document viewer.

## The part nobody sees: debugging

The most educational part wasn't writing code. It was debugging.

Modern frontend development has a very different feedback loop from backend development. A backend issue often gives you logs, stack traces, metrics and monitoring. A frontend issue might involve:

- Browser rendering behaviour
- Timing issues
- Canvas capture problems
- Cross-library interactions
- Asynchronous race conditions
- Layout calculations

Many days were spent deep inside Chrome DevTools trying to understand why something looked correct on screen but behaved differently once exported. The tooling available today is incredible, but finding the root cause is still largely detective work. The newer AI-assisted debugging capabilities are promising, but engineering judgement remains the most important tool.

## An unexpected personal milestone

This project was also personally significant: it is probably the longest period in my career focused almost entirely on frontend work.

The last time I spent this much time building a UI-heavy project was around 2009, working with jQuery and building messaging-style interfaces inspired by the applications of that era. Coming back to frontend development after many years was fascinating. React, TypeScript, modern build systems, component architectures, browser APIs and developer tooling have completely transformed the experience. Many of the problems still exist — the way we solve them has dramatically improved.

## What I learned

A few lessons stood out:

- "Export to PDF" is rarely just PDF generation.
- Existing systems often shape architecture more than new code does.
- Browser capabilities are far beyond what many engineers assume.
- PDF creation and PDF manipulation are separate concerns.
- The hardest engineering problems often look simple from the outside.
- Good user experiences are built on a large amount of invisible technical work.
- pdfmake has no CSS-like approach: you set size, colour and margins explicitly, object by object, in one big JSON document.

## Final thoughts

The feature eventually delivered exactly what users wanted: a single document that combines model information, governance details, audit history and analytical visualisations into a professional report.

But for me the real value was the journey. It was an opportunity to move outside my usual backend-heavy comfort zone, spend six months immersed in TypeScript and browser technologies, and rediscover how much engineering happens behind a simple button labelled *Export to PDF*.

Thanks to [Kristen Aponte](https://www.linkedin.com/in/kristenaponte), [Megan Fowler](https://www.linkedin.com/in/meganfowler1) and [Sophia Rowland](https://uk.linkedin.com/in/sophia-rowland) for all the help and the insightful discussions throughout this project.

---

*Originally published on [LinkedIn](https://www.linkedin.com/pulse/from-backend-pdfs-browser-based-document-engineering-%C3%B6zkan-pakdil-p5ije/) on 21 July 2026.*
