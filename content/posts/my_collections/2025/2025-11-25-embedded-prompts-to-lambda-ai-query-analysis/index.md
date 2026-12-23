---
title: "From Embedded Prompts to Lambda: Architecting AI Query Analysis for Redgate Monitor"
date: 2025-11-25
draft: false
description: "Six weeks moving Redgate Monitor's AI query analysis from prompts hard-coded in the client to a serverless Lambda service on AWS: the timeline, the JWT/WAF/Bedrock architecture, the tradeoffs and what a Lambda-based prompt layer buys you."
tags: ["aws", "lambda", "bedrock", "llm", "serverless", "api-gateway", "prompt-engineering", "architecture", "redgate-monitor"]
categories: ["LinkedIn", "AI"]
cover:
    image: cover.webp
    alt: "Redgate Monitor AI query analysis running on a serverless Lambda architecture"
---

After six weeks of intensive development we released [Redgate Monitor](https://www.red-gate.com/products/redgate-monitor/)'s AI-powered query analysis, moving it from prompts embedded in the application to a serverless Lambda-based architecture on AWS. The shift buys us rapid AI iteration, at the price of some operational complexity.

In November 2025 we also presented this work at [PASS Data Community Summit](https://www.linkedin.com/showcase/pass-data-community-summit/) 2025 — walking through real-world query performance analysis scenarios built on exactly this architecture. Leo Smith recorded a demo of it [here](https://www.linkedin.com/posts/leosmith86_redgate-monitoring-ai-ugcPost-7398671262799220736-feQq).

![Redgate Monitor AI analyser result, as shown at PASS Data Community Summit 2025](ai-analyzer-pass-2025.webp)

## The problem: AI innovation at the speed of release cycles

Redgate Monitor's AI query analysis helps database administrators optimise their SQL queries. Initially, the AI prompts were embedded directly in the application code.

The limitation is easy to state: **every prompt change required a full release.** In AI development, where prompt engineering has a direct impact on answer quality, that is a serious constraint. You want to iterate on prompts in minutes, not in release trains.

## The solution: a serverless Lambda architecture

We extracted prompt generation into a dedicated AWS Lambda service, which enabled:

- Independent prompt iteration without shipping a new Monitor client
- Model switching through configuration — Sonnet, or anything in the AWS Bedrock catalogue
- Rapid deployment and testing

The tradeoff: more infrastructure complexity and more operational overhead.

## The implementation timeline

### Week 1: proof of concept (early October)

Tom provided an OpenAI API key so we could validate that LLM-powered query analysis could deliver real value. The results were promising enough to commit to the idea.

### Weeks 2–3: AWS Bedrock migration

We moved to AWS Bedrock with Claude Sonnet 3.7 and set up JWT authentication, rate limiting through AWS WAF, cost monitoring with CloudWatch, and the foundations of the Lambda architecture.

### Weeks 4–5: model optimisation

This phase was testing: prompt validation, performance benchmarking, and rate-limit tuning (we settled on 20 requests per 5 minutes).

### Week 6: prompt extraction

**Infrastructure** — we created `query-analysis-lambda` with dynamic prompt construction, parameter validation, and Monitor-specific authentication. We also added telemetry: how long the LLM takes to answer, and how many customers are using the new feature.

**Client** — we refactored the code so that prompt construction is delegated to Lambda, updated the endpoints, and added error handling and feature flags.

## The architecture

```
Monitor Client → API Gateway → Auth Lambda (JWT)
                     ↓
                 WAF (Rate Limiting)
                     ↓
           Monitor Query Optimiser Lambda
                     ↓
              AWS Bedrock
```

The components are a custom Lambda authorizer for JWT validation, WAF for per-user rate limiting, dynamic prompt construction, and CloudWatch-based spending controls.

Safeguards in place: JWT over OAuth2 and per-user rate limiting.

## Deployment status

We deployed to our [demo site](https://monitor.red-gate.com), with the AI configuration page at [monitor.red-gate.com/Configuration/AI-Settings](https://monitor.red-gate.com/Configuration/AI-Settings). The customer package is [RedgateMonitorWebService 14.3.0.4480](https://download.red-gate.com/checkforupdates/RedgateMonitorWebService/RedgateMonitorWebService_14.3.0.4480.exe).

## What we heard at PASS 2025

The early response was very positive. Customers told us they were excited to see AI-powered analysis directly on their queries, and that this direction matches what they want from Redgate Monitor.

## Key takeaways

**Benefits**

- Prompt iteration measured in minutes rather than weeks
- Model flexibility through configuration
- Real-time cost visibility
- Automatic scaling

**Tradeoffs**

- Increased operational overhead
- Cross-repository testing complexity
- Robust error handling is no longer optional
- Documentation has to be kept in sync across two systems

The result: the agility gained for AI iteration has proven worth the added complexity.

## What's next

This architecture opens the door to A/B testing prompts, personalisation by expertise level, multi-model strategies, and continuous improvement based on user feedback.

**Tech stack:** Redgate Monitor (ASP.NET Core, React/TypeScript), AWS (Lambda, API Gateway, Bedrock, CloudWatch, WAF), Terraform, Redgate ID access tokens, GitHub Actions.

Special thanks to [Tom Hodgson](https://uk.linkedin.com/in/tom-hodgson-545b60197) for the initial proof-of-concept AWS skeleton and for being there when we needed him, and [Berkay Saka](https://uk.linkedin.com/in/berkay-saka-158a4379) for being a good team player, keeping us on the road, and delivering everything on time.

---

*Originally published on [LinkedIn](https://www.linkedin.com/pulse/from-embedded-prompts-lambda-architecting-ai-query-analysis-pakdil-qaj3e/) on 25 November 2025.*
