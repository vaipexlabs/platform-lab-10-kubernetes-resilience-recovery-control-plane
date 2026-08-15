# Vaipex Kubernetes Resilience & Recovery Control Plane

An open reference implementation for defining recovery objectives, protecting
Kubernetes workloads, and proving that services and data can be restored after
failure.

Developed by **Vaipex Labs** for the developer, platform engineering, site
reliability, and cloud-native communities.

![Focus](https://img.shields.io/badge/Focus-Resilience%20%26%20Recovery-6D42E8)
![Platform](https://img.shields.io/badge/Platform-Kubernetes-326CE5?logo=kubernetes&logoColor=white)
![Recovery](https://img.shields.io/badge/Recovery-RTO%20%7C%20RPO-16A085)
![License](https://img.shields.io/badge/License-Apache%202.0-blue)

[Project at a Glance](#project-at-a-glance) ·
[Why This Project Exists](#why-this-project-exists) ·
[How It Works](#how-it-works) ·
[Control Architecture](#control-architecture) ·
[Prerequisites](#prerequisites) ·
[Local Recovery Environment](#local-recovery-environment) ·
[Backup Repository](#backup-repository) ·
[Velero Control Plane](#velero-control-plane) ·
[Design Principles](#design-principles) ·
[Delivery Roadmap](#delivery-roadmap) ·
[Contributing](#contributing)

## Project at a Glance

| Area | Capability |
| --- | --- |
| Recovery objectives | Define service ownership, criticality, target RTO, and target RPO |
| Workload protection | Back up Kubernetes resources and persistent application data |
| Recovery repository | Store portable backups in an S3-compatible object store |
| Failure simulation | Exercise recovery by deleting a protected namespace |
| Restore automation | Recreate resources and data through a repeatable recovery workflow |
| Recovery assurance | Verify service availability, data integrity, and objective attainment |
| Evidence | Produce a machine-readable record of each recovery decision |
| Developer experience | Provide an automated local demonstration, status output, and cleanup |

## Why This Project Exists

A successful backup job does not prove that a service can be recovered. Teams
also need to know whether the backup contains the required resources and data,
whether the restore procedure works, how long recovery actually takes, and
whether the recovered state satisfies the business recovery point.

This project treats recovery as a platform capability rather than a collection
of manual commands. It turns recovery objectives into an executable contract
and produces evidence by repeatedly restoring and validating a real stateful
workload.

## How It Works

![Vaipex Kubernetes Resilience and Recovery Control Plane flow](docs/images/vaipex-resilience-recovery-flow.svg)

The intended operating model is:

> Define the recovery objective, protect the workload, simulate loss, restore
> service and data, and measure the result instead of assuming recoverability.

## Control Architecture

![Vaipex Kubernetes Resilience and Recovery Control Plane architecture](docs/images/vaipex-resilience-recovery-architecture.svg)

| Component | Responsibility |
| --- | --- |
| kind | Provide a reproducible local Kubernetes recovery environment |
| Reference workload | Supply stateful application resources and data to protect |
| Velero | Coordinate Kubernetes backup and restore operations |
| MinIO | Provide a local S3-compatible backup repository |
| Recovery automation | Execute backup, disruption, restoration, and validation workflows |
| Evidence contract | Compare actual recovery results with declared RTO and RPO objectives |

## Prerequisites

The local environment is deliberately versioned so recovery behavior can be
reproduced instead of depending on an unknown cluster configuration.

Install the required commands on macOS:

```bash
brew install kind kubectl jq
```

Docker Desktop must also be installed and running. This project currently pins:

| Dependency | Version |
| --- | --- |
| kind | `v0.32.0` |
| Kubernetes node | `v1.36.1` |
| kind node image | Digest-qualified in `versions.env` |

Validate repository structure without creating a cluster:

```bash
./scripts/validate-repository.sh
```

Validate the complete local workstation before a deployment milestone:

```bash
./scripts/preflight.sh
```

All project pins and shared environment names live in `versions.env`. The kind
topology is declared in `kind/cluster.yaml`.

## Local Recovery Environment

Create the version-pinned kind cluster and wait for its node to become Ready:

```bash
./scripts/create-cluster.sh
```

The command is idempotent: if the named cluster already exists, it preserves
the cluster and reports its current state. Inspect it again at any time:

```bash
./scripts/cluster-status.sh
```

Expected evidence includes the `kind-vaipex-resilience-recovery` context, a
Ready control-plane node, and the `vaipex.io/recovery-lab=true` node label.

Delete only this project's local cluster when finished:

```bash
./scripts/delete-cluster.sh
```

## Backup Repository

MinIO provides the lab's local S3-compatible backup repository. Credentials
remain in an ignored local file and become a Kubernetes Secret during install:

```bash
cp .env.example .env
# Replace MINIO_ROOT_PASSWORD in .env with a local value of at least 12 characters.
./scripts/install-minio.sh
```

The installer deploys a restricted non-root StatefulSet, waits for MinIO to
become healthy, creates the `velero` bucket, and enables bucket versioning.
Inspect the resulting storage, workload, service, and initialization evidence:

```bash
./scripts/minio-status.sh
```

To use the MinIO web console, run the following command and open
<http://localhost:19001>. Sign in with the credentials from `.env`.

```bash
./scripts/forward-minio-console.sh
```

## Velero Control Plane

Install Velero and connect it to the private, versioned MinIO bucket:

```bash
./scripts/install-velero.sh
```

The installer downloads the pinned Velero CLI into ignored `.tools/`, verifies
its published SHA-256 checksum, and deploys digest-qualified controller and AWS
object-store plugin images. The node agent is enabled so future milestones can
protect persistent volume data through filesystem backups.

Confirm that the controller, node agent, and backup storage location are ready:

```bash
./scripts/velero-status.sh
```

Run any Velero CLI command against the lab's pinned cluster context through the
project wrapper:

```bash
./scripts/velero.sh backup-location get
```

The `velero` namespace permits privileged workloads because the node agent must
access the kind node's host filesystem. That exception is isolated to Velero;
the MinIO namespace continues to enforce the restricted Pod Security profile.

## Design Principles

- Recovery objectives are explicit, version-controlled, and owned.
- A completed backup is an input to recovery assurance, not its conclusion.
- Recovery is tested with destructive but bounded failure scenarios.
- Restored data is validated for integrity, not merely existence.
- RTO and RPO are measured from observable timestamps.
- Every recovery attempt produces human-readable and machine-readable evidence.
- Local demonstrations remain safe, reproducible, and easy to clean up.
- Production adopters can replace tools without changing the recovery contract.

## Project Boundaries

### In scope

- A stateful Kubernetes reference workload.
- Local backup storage using MinIO.
- Velero resource and persistent-data backup and restore.
- Namespace-loss simulation.
- Recovery-time and recovery-point measurement.
- Data-integrity and workload-health validation.
- Successful and rejected recovery demonstrations.
- CI validation, operational guidance, and explicit cleanup.

### Out of scope

- A production multi-region disaster-recovery topology.
- Cloud-provider-specific storage replication.
- Database-native point-in-time recovery engines.
- Enterprise backup retention, legal hold, or archival policy.
- A universal RTO/RPO model for every service tier.

## Delivery Roadmap

- [x] Define the problem, users, recovery model, boundaries, and control architecture.
- [x] Establish the repository license and ignore policy.
- [x] Add version-pinned prerequisites and repository validation.
- [x] Create the local kind recovery environment.
- [x] Deploy MinIO as the backup repository.
- [x] Install and configure Velero.
- [ ] Add a stateful reference workload and deterministic business data.
- [ ] Define service-tier, ownership, RTO, and RPO metadata.
- [ ] Automate backup creation and evidence collection.
- [ ] Simulate namespace loss and restore the workload.
- [ ] Verify resource health and recovered data integrity.
- [ ] Measure actual RTO and RPO against declared objectives.
- [ ] Demonstrate successful recovery and a rejected invalid backup.
- [ ] Add CI validation, a two-minute demonstration, operational guidance, and cleanup.
- [ ] Replace the delivery roadmap with a polished community-facing README.

## Contributing

Community contributions will be welcome as the reference implementation takes
shape. Please keep changes aligned with the project boundaries and recovery
contract.

Licensed under the [Apache License 2.0](LICENSE).
