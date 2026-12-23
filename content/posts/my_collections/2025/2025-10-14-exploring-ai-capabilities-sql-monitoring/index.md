---
title: "Exploring AI Capabilities in SQL Monitoring: A Journey with AWS Bedrock and Claude"
date: 2025-10-14
draft: false
description: "The first iteration of AI-assisted query analysis in Redgate Monitor: Bedrock and Claude behind API Gateway, what prompt engineering actually costs you, and why the same prompt can return a different answer shape every time."
tags: ["aws", "bedrock", "claude", "llm", "prompt-engineering", "api-gateway", "database-monitoring", "redgate-monitor"]
categories: ["LinkedIn", "AI"]
cover:
    image: cover.webp
    alt: "Exploring AI capabilities for SQL monitoring with AWS Bedrock and Claude"
---

I'm excited to share some insights from my recent work on integrating AI capabilities into [Redgate Monitor](https://www.red-gate.com/products/redgate-monitor/), where we've been exploring how large language models can improve the database monitoring experience.

## The tech stack

Our exploration involved several moving parts:

- **AWS Bedrock** — Amazon's managed service for accessing foundation models
- **AWS API Gateway** — for secure, scalable endpoints with rate limiting and SSO-backed authentication
- **Claude (Anthropic)** — our chosen LLM for intelligent query analysis, for now

I am planning to test others before release. I was also surprised to see DeepSeek in the [Bedrock catalogue](https://docs.aws.amazon.com/bedrock/latest/userguide/models-supported.html) — a nice reminder of how quickly that catalogue is growing.

![The Bedrock model catalogue, roughly 80 models at the time](bedrock-model-catalog.webp)

## The challenge

We set out to investigate how AI could help database administrators better understand and optimise their SQL queries. That meant building an integration that could:

- Securely communicate with AWS Bedrock through API Gateway
- Craft detailed prompts that provide context and clear instructions to the LLM
- Parse and present AI responses in a meaningful way for our users

## Key implementation highlights

### Prompt engineering

One of the most critical aspects was developing detailed prompts with clear directions. The quality of the output depends heavily on how well we frame the question and how much context about the task we supply.

I have to say LLMs are trustable fifty-fifty at this stage: the same prompt with just a different SQL returns differently formatted responses — different Markdown, different structure. This part will probably take longer to develop than we think, because different LLMs may require different instructions for the same result.

### Security and configuration

For the first iteration we used environment variables for flexible endpoint configuration, allowing seamless transitions between development, staging and production. This approach lets us adapt to different AWS regions or service updates without code changes. In future releases we will probably add a settings UI for these parameters.

### Feature flagging

To enable controlled rollout and experimentation we introduced feature flags. That lets us test AI capabilities with selected users, gather feedback, and iterate before a wider deployment.

## The journey continues

This project shows how traditional database monitoring tools can evolve by incorporating AI. While we are still exploring the possibilities, the potential for helping DBAs quickly understand complex query patterns and receive intelligent optimisation suggestions is promising.

The combination of Bedrock's managed infrastructure, Claude's language understanding, and thoughtful integration design creates a solid foundation for innovative features in database management and monitoring.

---

*Originally published on [LinkedIn](https://www.linkedin.com/pulse/exploring-ai-capabilities-sql-monitoring-journey-aws-bedrock-pakdil-yjase/) on 14 October 2025.*
