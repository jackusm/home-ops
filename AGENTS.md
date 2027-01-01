# home-ops

Flux GitOps monorepo for a Talos Linux cluster: YAML is the product, Flux reconciles `main` to the live cluster, mise tasks drive cluster operations (`mise run //talos:apply` etc.; `mise tasks --all` to list).

## Commands

- Prereq: run commands through `mise run //…` so `.mise.toml` env applies (KUBECONFIG, SOPS_AGE_KEY_FILE, TALOSCONFIG); direct `flux`/`kubectl` calls outside mise need `export KUBECONFIG=$PWD/kubeconfig`.
- Inspect cluster failures (read-only): `kubectl get kustomizations,helmreleases -A` shows Ready conditions; `kubectl get events -A --sort-by=.lastTimestamp` for events.
- Full check: `flate test --base= --kube-version "$(grep -oP '^kubernetesVersion: \\K\\S+' talos/topf.yaml | sed 's/^v//')"` from the repo root (runs on PRs touching `kubernetes/**` or `talos/topf.yaml`; installs via `home-operations/flate` cask)
- Talos config: `mise run //talos:diff` to preview, `mise run //talos:apply` (all nodes) or `mise run //talos:apply-node <name> [mode]` — both show a diff and ask before writing
- Prerequisites: `mise install` (all tools pinned in `.mise.toml`); `git config core.hooksPath .githooks` (hook self-installs pre-commit via uv); `age.key` and `kubeconfig` at repo root

## Layout

| Path | What lives there |
| --- | --- |
| `talos/topf.yaml` | Cluster definition: versions (renovate-bumped), schematic, nodes |
| `bootstrap/helmfile.d/` | Pre-Flux bootstrap apps (cilium, coredns); `00-crds.yaml` is template-only, never `helmfile sync` it. |

## Conventions

- Comments are extremely terse: intent only, never cluster specifics (nodes, workloads, sizes) — that context belongs in commit messages.
- App layout: `kubernetes/apps/<namespace>/<app>/ks.yaml` (Flux Kustomization CR) + `<app>/app/kustomization.yaml` (helmrelease + OCIRepository/HelmRepository). Namespace in `<namespace>/namespace.yaml`.
- Every `kustomization.yaml` lists its children explicitly: namespace dirs in `kubernetes/apps/kustomization.yaml`, app `ks.yaml` in the namespace's kustomization, manifests in the app's own kustomization. An unlisted file is invisible to Flux.
- Root wiring: `kubernetes/flux/cluster/` chains external-secrets -> external-secrets-config -> cluster-apps.
- Versions annotated `# renovate:` (e.g. `talos/topf.yaml`, helmreleases) are auto-bumped; hand edits get clobbered.
- Secrets are sops-encrypted; kubernetes/bootstrap files (`*.sops.yaml`) encrypt only `data`/`stringData`, `talos/secrets.sops.yaml` is whole-document, and other talos files (`topf.yaml`, patches) encrypt only keys annotated `# sops:enc` (`mac_only_encrypted` leaves plaintext keys out of the MAC, so renovate keeps bumping versions inside encrypted files). The kube API domain exists in git only as `ENC[...]` ciphertext; change it with `sops edit talos/topf.yaml`, and annotate any new domain-bearing key `# sops:enc` before `sops encrypt --in-place`.

## Stateless GitOps

- Cattle, not pets: prefer the chart default; the ideal config is a lack of specifics.
- Pod "needs" affinity? That's unsized requests (maybe limits), not placement — fix resources first. Affinity only when topology is the requirement (coredns: DNS replicas must not share a node) — always with a why-comment.
- Spell out a pod rollout strategy only when rollout semantics matter; accept the chart default (Recreate in app-template). RollingUpdate when clients need continuity mid-rollout; Recreate when pods conflict (single RWO PVC, one VPN tunnel). A strategy papering over a config change incompatible with the old one means one-shot the rollout — the end state is configless anyway.
- Switching a live Deployment to Recreate via helm server-side apply fails on the stale `rollingUpdate` the old release left (the API re-defaults it under `RollingUpdate`, so it can't be stripped alone). One-shot: merge-patch `{"strategy":{"type":"Recreate","rollingUpdate":null}}`, then `flux reconcile helmrelease <name> --force` past Stalled.
- requests/limits on every helmrelease is house style; keep it and let the scheduler place.
- `strategy:` on Flux Kustomization install/upgrade is remediation policy (RetryOnFailure/RemediateOnFailure), not pod rollout — different layer, don't conflate.

## Git and PR

- Merge target: `main`; Renovate automerges dependency PRs on weekends with semantic commits.
- Required checks: flux-local test + diff (`.github/workflows/flux-local.yaml`).
- pre-commit runs gitleaks on every commit.

## Landmines

- Kubernetes version bumps: change `kubernetesVersion` in `talos/topf.yaml`, run `mise run //talos:upgrade-k8s` BEFORE `mise run //talos:apply`; applying first pushes mismatched component images to old kubelets
- talosupgrade uses `nodrain: true` because draining deadlocks upgrades (evicted pods have nowhere to land); do not "fix" it to drain.
- Longhorn engine-image pods are hard-coded BestEffort upstream (no Resources field in `engine_image_controller.go`); a live DS patch gives them 64Mi/256Mi so Talos's OOM controller stops killing them first — re-patch after every Longhorn upgrade that changes the engine image hash.
- `kubernetes/apps/default/teldrive/ks.yaml` substitutes only `cluster-secrets` into postBuild; app-owned secrets must never become a substituteFrom source.
- kube-prometheus-stack `dependsOn` grafana-operator because it renders GrafanaDashboard CRs; keep the dependency when rewiring.
- Flux leader-election flags are `--leader-election-*`; `--leader-elect-*` is rejected as unknown.

## Boundaries

- Always: start read-only: `kubectl get kustomizations,helmreleases -A` shows every failing Flux resource and CR condition before you touch the cluster.
- Ask first: every mutating task (`mise run //kubernetes:reconcile`, `//bootstrap:*`, `//talos:apply*`, `//talos:reset*`, `//talos:upgrade*`); `sops` on any `*.sops.yaml` (opens an editor on live secrets).
- Never: push or merge to `main` (Flux deploys it); commit `age.key`, `kubeconfig`, plaintext secrets, or `*.decrypted~*.yaml`; edit anything under `talos/rendered/`.

## Pointers

- `talos/patches/README.md` - `all/` / `control-plane/` / `node/<host>/` patch layers read by topf. Read before touching node config.
- `.github/workflows/flux-local.yaml` - the only validation that exists. Read before assuming a local test command.
