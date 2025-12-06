# Bifrost Context for Gemini

This document provides a comprehensive overview of the Bifrost project, its architecture, codebase structure, and development workflows. Use this context to assist with code generation, architectural analysis, and operational tasks.

## 1. Project Overview

**Bifrost** is a global **Payments-as-Infrastructure** platform designed to be multi-cloud, decentralized, and highly resilient. It operates on a **Cellular Architecture** inspired by biological systems, where independent units (Cells) provide isolation and infinite scalability.

### Core Architectural Drivers

- **Locality-Aware:** Traffic is routed to the physical region where data resides.
- **Offline-First:** "Survival Units" (Cells) can process transactions even when disconnected from the global backbone.
- **Zero Trust:** Identity-based security (mTLS) via **Svalinn** for all internal and external communication.
- **Infrastructure as Data:** Infrastructure is provisioned dynamically by global operators (**Sindri**) and local operators (**Brokkr**).

## 2. System Components (The Nine Worlds)

The platform is composed of nine distinct systems, named after Norse mythology:

| Component     | Role            | Description                                                                       | Tech Stack                            |
| :------------ | :-------------- | :-------------------------------------------------------------------------------- | :------------------------------------ |
| **Bifrost**   | **Platform**    | The aggregate system; the bridge between the physical and digital finance worlds. | Polyglot                              |
| **Huginn**    | **Compute**     | Stateless transaction orchestrator. The "Brain" that processes rules.             | Go, gRPC, ISO8583                     |
| **Muninn**    | **Edge SDK**    | Smart client for devices/POS. Handles CSLB (Client-Side Load Balancing).          | Kotlin, Swift, C++                    |
| **Yggdrasil** | **Data Mesh**   | Distributed data plane. Sidecar proxy for caching and persistence.                | Rust (Core), Go (Sidecar), YugabyteDB |
| **Heimdall**  | **Discovery**   | Global service discovery. Serves signed topology maps to SDKs via CDN.            | Go, Cloudflare                        |
| **Svalinn**   | **Security**    | Global PKI/CA. Manages mTLS identities and rotation.                              | Go, Vault, SPIFFE                     |
| **Sindri**    | **Grand Forge** | Global Infrastructure Provisioner. Creates physical clusters (Stamps).            | Go, Crossplane, CAPI                  |
| **Brokkr**    | **Local Forge** | Local K8s Operator. Manages logical Cells within a Stamp.                         | Go, Operator SDK                      |
| **Vanir**     | **Master Data** | Source of truth for Merchants and Placement rules.                                | Go, YugabyteDB                        |

## 3. Domain Glossary

- **Cell (Unified Business Cell):** The atomic unit of scale. Contains everything needed to process a transaction (Compute + Data + Network).
- **Stamp (Infrastructure Stamp):** A physical unit (K8s Cluster) that hosts multiple Cells. Managed by Sindri.
- **Mitosis:** The process of replicating Cells to scale horizontally. Managed by Brokkr.
- **SiP (Stand-in Processing):** Offline contingency mode where transactions are buffered locally.
- **Grand Forge:** The global pipeline for provisioning new Stamps (Sindri).
- **Cell Mitosis Protocol:** The local pipeline for provisioning new Cells (Brokkr).

## 4. Repository Structure

The repository is a monorepo containing documentation, frontend code, and infrastructure definitions.

```text
/Users/edercnj/workspaces/bifrost/
├── docs/                   # Architectural Decision Records (ADRs) and System Specs
│   ├── architecture/       # Detailed designs for each component (Huginn, Muninn, etc.)
│   └── prompts/            # AI prompts for architecture validation and generation
├── src/                    # Application Source Code
│   └── bifrost-landing/    # Vanilla JS/HTML Landing Page (POC)
├── infra/                  # Infrastructure as Code
│   └── terraform/
│       ├── modules/        # Reusable TF modules (network, k8s_stamp)
│       └── envs/           # Environment instantiations (dev, prod)
├── tests/                  # Automated Tests
│   └── infra/              # Go Terratest suites for infrastructure
└── AGENTS.md               # Guidelines for AI Agents and Developers
```

## 5. Development Workflows

### Frontend (Landing Page)

- **Location:** `src/bifrost-landing/`
- **Run:** `python3 -m http.server 8000` inside the directory.
- **Stack:** Vanilla HTML/CSS/JS. No bundler.

### Infrastructure (Terraform)

- **Location:** `infra/terraform/`
- **Validate:** `terraform validate` inside specific module directories.
- **Format:** `terraform fmt -recursive`

### Testing (Terratest)

- **Location:** `tests/infra/`
- **Run Unit-like tests:** `go test -run TestK8sStampModuleValidate -count=1`
- **Run Integration tests:** `go test ./...` (Requires AWS Credentials)

## 6. Coding Conventions

- **Terraform:** Snake_case for variables/outputs. Consistent tagging (`environment`, `service_name`).
- **Go:** Standard `gofmt`. Use `testify` for assertions.
- **Docs:** Markdown format. Mermaid.js for diagrams. Adhere to "Golden Source" standards defined in `docs/`.
- **Commits:** Conventional Commits format (`feat:`, `fix:`, `docs:`).

## 7. Key Files for Context

- `docs/architecture/Bifrost/Bifrost.md`: High-level platform overview.
- `AGENTS.md`: Developer and Agent behavioral guidelines.
- `src/bifrost-landing/app.js`: Logic for the frontend POC.
