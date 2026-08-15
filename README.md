# Vaipex Kubernetes Resilience & Recovery Control Plane

An open reference implementation that turns Kubernetes backup and recovery into
an executable service contract. It protects a real stateful workload, simulates
bounded loss, restores service and data, validates integrity, and proves whether
declared recovery objectives were achieved.

Developed by **Vaipex Labs** for the developer, platform engineering, site
reliability, and cloud-native communities.

![Focus](https://img.shields.io/badge/Focus-Resilience%20%26%20Recovery-6D42E8)
![Platform](https://img.shields.io/badge/Platform-Kubernetes-326CE5?logo=kubernetes&logoColor=white)
![Recovery](https://img.shields.io/badge/Recovery-RTO%20%7C%20RPO-16A085)
![License](https://img.shields.io/badge/License-Apache%202.0-blue)

[What You Can Demonstrate](#what-you-can-demonstrate) ·
[Tools](#tools) ·
[How It Works](#how-it-works) ·
[Architecture](#architecture) ·
[Quick Start](#quick-start) ·
[Two-Minute Recovery Demo](#two-minute-recovery-demo) ·
[Recovery Evidence](#recovery-evidence) ·
[Operate and Extend](#operate-and-extend)

## What You Can Demonstrate

- Recovery objectives expressed as a version-controlled service contract.
- A stateful Kubernetes service with deterministic, checksum-protected data.
- S3-compatible, versioned backup storage isolated from the protected workload.
- Velero resource backup plus node-agent filesystem protection for PVC data.
- A bounded destructive test that deletes the complete application namespace.
- Automated restoration of Kubernetes resources, service health, and data.
- Integrity validation across HTTP behavior, JSON structure, marker, and SHA-256.
- Measured RTO and RPO compared with declared targets.
- A fail-closed control that rejects an unavailable or incomplete backup.
- Machine-readable recovery evidence suitable for governance and improvement.

## Tools

| Tool | Role |
| --- | --- |
| [kind](https://kind.sigs.k8s.io/) | Reproducible local Kubernetes environment |
| [Kubernetes](https://kubernetes.io/) | Workload orchestration and recovery target |
| [MinIO](https://min.io/) | Local S3-compatible, versioned backup repository |
| [Velero](https://velero.io/) | Kubernetes resource backup and restore controller |
| Velero node agent / Kopia | Persistent-volume filesystem data protection |
| `jq` | Recovery contract evaluation and JSON evidence generation |
| GitHub Actions | Continuous repository and policy validation |

All runtime images and the kind node are digest-pinned. The Velero CLI is
downloaded at a pinned version and checked against its published SHA-256 value.

## How It Works

![Vaipex Kubernetes Resilience and Recovery Control Plane flow](docs/images/vaipex-resilience-recovery-flow.svg)

The control loop is simple:

> Define the objective, protect service and data, simulate loss, restore from an
> eligible backup, validate integrity, and compare measured recovery with the
> contract.

## Architecture

![Vaipex Kubernetes Resilience and Recovery Control Plane architecture](docs/images/vaipex-resilience-recovery-architecture.svg)

MinIO and Velero run outside the protected `vaipex-recovery-demo` namespace.
Deleting that namespace therefore removes the application and its PVC while
preserving the recovery control plane and backup repository.

| Boundary | Responsibility |
| --- | --- |
| Recovery contract | Ownership, tier, RTO, RPO, integrity marker, and expected checksum |
| Reference service | Serve deterministic order data from an explicit local persistent volume |
| MinIO | Retain versioned backup objects in the private `velero` bucket |
| Velero | Capture and restore Kubernetes resources and namespace metadata |
| Node agent | Move persistent filesystem data into and out of backup storage |
| Recovery automation | Reject invalid input, execute disruption, restore, validate, and measure |

## Quick Start

### Prerequisites

On macOS:

```bash
brew install kind kubectl jq
```

Docker Desktop must be installed and running. The repository currently pins
kind `v0.32.0` and Kubernetes `v1.36.1`; `./scripts/preflight.sh` verifies the
local contract before creating anything.

### Start the complete lab

```bash
git clone https://github.com/vaipexlabs/platform-lab-10-kubernetes-resilience-recovery-control-plane.git
cd platform-lab-10-kubernetes-resilience-recovery-control-plane
cp .env.example .env
```

Replace `MINIO_ROOT_PASSWORD` in `.env` with a local value of at least 12
characters, then run:

```bash
./scripts/start.sh
```

The first run downloads container images and may take several minutes. Later
runs reuse the named cluster and reconcile the declared components.

## Two-Minute Recovery Demo

Once `start.sh` reports that the lab is ready, run:

```bash
./scripts/two-minute-demo.sh
```

The demonstration performs four visible control-plane decisions:

1. Validate repository pins, MinIO, Velero, the workload, and the data checksum.
2. Attempt a restore from an unavailable backup and prove it is rejected.
3. Back up the namespace and PVC, delete the namespace and local volume, restore them, and validate the recovered service.
4. Print JSON evidence showing actual RTO and RPO against their targets.

The exercise itself is designed to complete in roughly two minutes on a warm
local environment. Duration varies with Docker and host performance.

## Recovery Contract

[`recovery/objectives.json`](recovery/objectives.json) declares:

| Attribute | Value |
| --- | --- |
| Service | `recovery-demo` |
| Owner | `vaipex-platform-community` |
| Tier | `tier-1` |
| Target RTO | 600 seconds |
| Target RPO | 600 seconds |
| Protected data | Three deterministic order records plus a recovery-point timestamp |

The static order dataset is protected by an expected SHA-256 checksum. A
separate timestamp written immediately before protection represents the latest
recoverable business point and drives the measured RPO.

## Recovery Evidence

Generated evidence is written to ignored `artifacts/recovery/` files:

```json
{
  "result": "passed",
  "backup_name": "vaipex-recovery-20260815061624",
  "rto": { "target_seconds": 600, "actual_seconds": 264, "met": true },
  "rpo": { "target_seconds": 600, "actual_seconds": 156, "met": true }
}
```

The example above comes from a validated local run; every execution measures
fresh values. A completed backup alone is not
reported as success; the restored service must pass workload health, HTTP,
structure, marker, checksum, RTO, and RPO checks.

## Useful Commands

```bash
# Inspect each layer
./scripts/cluster-status.sh
./scripts/minio-status.sh
./scripts/velero-status.sh
./scripts/validate-workload.sh

# Create or inspect backups
./scripts/backup-workload.sh
./scripts/velero.sh backup get

# Open the MinIO console at http://localhost:19001
./scripts/forward-minio-console.sh

# Delete only this project's kind cluster
./scripts/delete-cluster.sh
```

## Security Boundaries

- Local MinIO credentials live in ignored `.env` and become Kubernetes Secrets.
- MinIO and the reference service enforce the restricted Pod Security profile.
- Service-account token mounting is disabled where Kubernetes API access is unnecessary.
- Velero's node-agent namespace permits privileged workloads because kind volume protection requires host filesystem access.
- Restore automation accepts only an existing Velero backup in `Completed` phase.
- This lab uses single-node local infrastructure and is not a production disaster-recovery topology.

## Operate and Extend

See the [operations guide](docs/operations.md) for inspection commands,
troubleshooting, cleanup, security considerations, and production adaptation.

Production adopters should replace local MinIO with durable encrypted object
storage, introduce immutable retention and credential isolation, use
database-native recovery where required, schedule exercises, and retain evidence
in an auditable system.

## Repository Structure

```text
docs/                 Architecture, flow, and operations guidance
kind/                 Version-pinned local cluster topology
kubernetes/           MinIO, Velero namespace, and stateful workload resources
recovery/             Service objectives and deterministic protected data
scripts/              Setup, backup, disruption, restore, validation, and cleanup
.github/workflows/    Continuous repository validation
```

## Contributing

Community contributions are welcome. Keep changes aligned with the recovery
contract, fail-closed controls, portable evidence model, and explicit local
cleanup boundary.

Licensed under the [Apache License 2.0](LICENSE).
