---
title: "Weekly Update: Evolving Our Bedrock Model Endpoints"
date: 2025-11-04
draft: false
description: "Splitting one Claude endpoint into three on AWS Bedrock: model lifecycle strategy, the IAM quirks of global versus regional inference profiles, and benchmark findings that sent our interactive flows to Haiku 4.5."
tags: ["aws", "bedrock", "claude", "anthropic", "api-gateway", "iam", "llm", "latency", "model-lifecycle"]
categories: ["LinkedIn", "AI"]
cover:
    image: cover.webp
    alt: "AI backend getting healthier with separate Bedrock model endpoints"
---

Last week I focused on refining the API layer for Anthropic models on [AWS Bedrock](https://aws.amazon.com/bedrock/): introducing new endpoints for our query analysis project in [Redgate Monitor](https://www.red-gate.com/products/redgate-monitor/), validating IAM policies, and benchmarking model performance to inform our roadmap.

## Endpoint strategy and model lifecycle

We now support three distinct endpoints, to keep migration smooth and control explicit as models evolve:

| Endpoint | Model | Why it exists |
|---|---|---|
| `/claude` | Claude 3.7 Sonnet | [Retiring](https://docs.aws.amazon.com/bedrock/latest/userguide/model-lifecycle.html#versions-for-legacy) 28 April 2026. Maintained for continuity during the transition. |
| `/claude45` | Claude 4.5 Sonnet | Higher quality, deeper reasoning. |
| `/claude45haiku` | Claude 4.5 Haiku | Faster responses, slightly reduced reasoning depth. |

Each endpoint wraps the correct Bedrock model ID and rate limits, so traffic can be tuned independently and a model can be retired safely.

While configuring these we leaned heavily on API Gateway's built-in testing tools. IAM role policy setup was particularly tricky: **global models required different permissions than regional ones.** We resolved it by mapping `inference-profile` and `foundation-model` permissions together. All endpoints now behave as expected.

## Why separate endpoints?

We avoid silent model upgrades by giving integrators a clear choice:

- **Stability** → `/claude`
- **Depth** → `/claude45`
- **Speed** → `/claude45haiku`

This design supports rolling upgrades and deprecations without breaking downstream consumers.

## Performance testing

I ran structured prompts across all three endpoints — code explanation, summarisation, and edge-case factual queries — and measured:

- Latency (time to first byte and round trip)
- Token generation speed
- JSON output consistency

Key findings:

- **Haiku 4.5** returned results significantly faster for short analytical tasks.
- **Sonnet 4.5** offered deeper reasoning, with added latency.
- **Claude 3.7** remained stable but showed no advantage over 4.5.

We have now defaulted internal tooling to `/claude45haiku` for interactive flows, while reserving `/claude45` for complex reasoning tasks. `/claude` stays available for legacy support.

## Outcomes

- Fewer 400/500 errors — model IDs and payloads are now validated by default
- Better UX responsiveness with Haiku
- Secure, explainable error handling
- A clear migration path ahead of Claude 3.7's retirement

## What's next

- Publish latency and quality benchmarks (Sonnet vs Haiku)
- Add an async pattern (queue + status endpoint) for long-running tasks
- Parameterise model IDs and rate limits through config or SSM, so swapping a model needs no code change
- Enable structured JSON logging for observability and cost tracking

Progressing steadily toward a resilient, fast and future-proof AI integration layer.

---

*Originally published on [LinkedIn](https://www.linkedin.com/pulse/weekly-update-evolving-our-bedrock-model-endpoints-%C3%B6zkan-pakdil-vjtde/) on 4 November 2025.*
