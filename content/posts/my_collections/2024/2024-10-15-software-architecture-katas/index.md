---
title: "Software Architecture Katas: A Field Guide to Six Architecture Patterns"
date: 2024-10-15
draft: false
description: "Layered, modular monolith, microkernel, microservices, event-driven and space-based: a concise reference for architecture katas, with the tradeoffs of each and a note on why the patterns are not mutually exclusive."
tags: ["architecture", "design-patterns", "microservices", "modular-monolith", "event-driven", "katas", "software-design"]
categories: ["LinkedIn", "Practices"]
cover:
    image: cover.webp
    alt: "Software architecture katas"
---

At [Redgate](https://www.red-gate.com/), we have 10% "level-up" time, which is a wonderful addition. It sits on Friday afternoons and lets us work on subjects we don't typically engage with every day — learning a new language, or picking up skills relevant to a fast-changing industry. The initiative is highly appreciated, and we also have yearly "level-up" days filled with conferences and knowledge sharing ([more on that here](https://www.red-gate.com/blog/level-up-2024-tech-a-conference-by-redgaters-for-redgaters)).

Recently I have been involved with **architecture katas**, a design practice where we focus on one problem each month. We gather to design and apply an architecture specifically for that problem. Sometimes we dissect internal products, other times we tackle completely external ones. It is a valuable exercise beyond coding.

What follows is a concise definition of general-purpose architectures, prepared by **Jack Jarvis** — thanks to [Ali Soltani](https://uk.linkedin.com/in/infoalisoltani) for leading the initiative.

It's a quick summary of major architecture patterns, intended as a reference for the katas. It is mostly summarised from [*Software Architecture Patterns*](https://learning.oreilly.com/library/view/software-architecture-patterns/9781491971437/) by Mark Richards, plus [this article](https://medium.com/design-microservices-architecture-with-patterns/microservices-killer-modular-monolithic-architecture-ac83814f6862) for the modular monolith.

One caveat before the list: these patterns are **not mutually exclusive** — they can apply at different levels of the same application. It is quite common, for example, to have a microservices application where each service uses a layered architecture internally.

## Layered

![Layered architecture](layered.webp)

An architecture split into layers based on concerns such as presentation and persistence. Requests travel through each layer in turn, and each layer only has access to the layer below. That way the presentation layer doesn't need to know anything about the database.

This suits small, monolithic applications. Its main advantage is being simple and easily testable. It can become difficult to work with in large applications, though, because a change to one aspect of the domain can mean changes across all the layers.

## Modular monolith

![Modular monolith](modular-monolith.webp)

A monolithic application split into modules, each covering a specific area of the domain. The code inside each module may itself follow another architecture, such as layered.

Compared to microservices, a modular monolith avoids the complexity of communication between services while retaining separation of functionality by domain. But because it is a single deployable unit, you lose the scalability and independent deployability that microservices give you.

## Microkernel

![Microkernel architecture](microkernel.webp)

An architecture centred on a core system of functionality whose behaviour can be extended by plug-in components.

This is common in desktop applications such as IDEs, but it suits anywhere extensibility is desirable. It is not very scalable, since the core system is generally a monolith, and designing a core that allows useful plugins to be built can be complex.

## Microservices

![Microservices architecture](microservices.webp)

An architecture where the application is decomposed into service components, each with its own database. The key point is that each component is independently deployable and loosely coupled, so components can be versioned and worked on separately as long as the contracts between them are maintained.

This is highly scalable, and since updates roll out per component it is easier to release with minimal downtime. The downside is the added complexity of maintaining contracts between services, and getting the granularity of the services right.

## Event-driven

![Event-driven architecture](event-driven.webp)

An architecture consisting of a collection of event processors that fire and consume events on a shared channel. The processors communicate only by listening to events on that channel.

This suits applications where processing is largely asynchronous. The main benefit is that event processors are loosely coupled and independent. It can, however, make the system as a whole harder to debug and test.

## Space-based

![Space-based architecture](space-based.webp)

An architecture where, instead of a shared database, each component keeps its own copy of the data in memory, synchronised between services asynchronously by a "virtualized middleware" layer.

This suits cases where the database becomes a performance bottleneck — scenarios demanding high performance under variable load, like an auction site. The main downside is development complexity.

---

These are the katas we have covered so far. There are more architecture patterns to go.

*Originally published on [LinkedIn](https://www.linkedin.com/pulse/software-architecture-katas-%C3%B6zkan-pakdil-22ree/) on 15 October 2024.*
