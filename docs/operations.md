# Operations Guide

## Operating contract

The lab protects the `vaipex-recovery-demo` namespace through Velero filesystem
backups stored in the versioned `velero` bucket on MinIO. The declared service
objectives live in `recovery/objectives.json`; every exercise compares measured
results with those targets.

## Health checks

```bash
./scripts/cluster-status.sh
./scripts/minio-status.sh
./scripts/velero-status.sh
./scripts/validate-workload.sh
```

The expected healthy state is a Ready kind node, a Ready MinIO StatefulSet, an
Available Velero backup storage location, a Ready node agent, and a matching
workload data checksum.

## Backup inspection

```bash
./scripts/velero.sh backup get
./scripts/velero.sh backup describe BACKUP_NAME --details
./scripts/velero.sh backup logs BACKUP_NAME
kubectl --context kind-vaipex-resilience-recovery -n velero get podvolumebackups
```

A backup is eligible for restoration only when its phase is `Completed` and at
least one associated filesystem volume backup is also `Completed`.

## Restore inspection

```bash
./scripts/velero.sh restore get
./scripts/velero.sh restore describe RESTORE_NAME --details
./scripts/velero.sh restore logs RESTORE_NAME
kubectl --context kind-vaipex-resilience-recovery -n velero get podvolumerestores
```

After restoration, `./scripts/validate-workload.sh` proves that Kubernetes
health, the HTTP interface, the JSON structure, the integrity marker, and the
expected SHA-256 checksum all agree.

## Troubleshooting

### Backup storage location is unavailable

Check MinIO first, then inspect the Velero object-store plugin:

```bash
./scripts/minio-status.sh
kubectl --context kind-vaipex-resilience-recovery -n velero logs deployment/velero
kubectl --context kind-vaipex-resilience-recovery -n velero describe backupstoragelocation/default
```

Confirm that `.env` contains the same credentials used to install MinIO and
Velero. Re-run `./scripts/install-velero.sh` to reconcile the generated Secret.

### Filesystem backup does not complete

```bash
kubectl --context kind-vaipex-resilience-recovery -n velero get podvolumebackups -o wide
kubectl --context kind-vaipex-resilience-recovery -n velero logs daemonset/node-agent
```

The node agent intentionally runs with privileged access because kind volumes
are mounted from the node filesystem. That exception is isolated to the
`velero` namespace.

### Recovery misses its objective

Inspect the latest JSON file in `artifacts/recovery/`. Separate time spent
deleting the namespace, scheduling restored workloads, transferring volume
data, and validating application health. Treat the result as improvement input,
not as a reason to weaken the declared objective.

## Cleanup

```bash
./scripts/delete-cluster.sh
```

This deletes only the `vaipex-resilience-recovery` kind cluster. The local
`.env`, checksum-verified CLI cache, and generated evidence are ignored by Git.

## Production adaptation

Before adopting this pattern outside a local lab:

- Replace single-node MinIO with a durable, encrypted, access-controlled object store.
- Separate backup credentials from workload and cluster administrator identities.
- Configure immutable retention, lifecycle policy, and cross-region replication.
- Use database-native backup or point-in-time recovery where crash-consistent files are insufficient.
- Schedule recovery exercises and retain evidence in an auditable system.
- Alert on missed backups, unavailable storage locations, and objective breaches.
- Test regional and control-plane failure modes in addition to namespace loss.
