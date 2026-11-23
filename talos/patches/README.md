# Talos Patching

This directory contains the layered patches that topf merges into every
node's machine configuration:
<https://postfinance.github.io/topf/main/configuration-model/>

Within each directory, patches are applied in lexicographical order — prefix
filenames with a number to make the merge order explicit. Later patches win
when the same field is set.

- `all/`: patches that are applied to every node
- `control-plane/`: patches that are applied to control-plane nodes
- `worker/`: patches that are applied to worker nodes (none yet; the
  directory is optional and topf tolerates a missing one)
- `node/<host>/`: patches for a single node, keyed by the `host` value in
  `topf.yaml`

Notes:

- `all/00-install-disk.yaml` must stay in sync with the per-node disks: it
  overrides topf's built-in `/dev/sda` installer default. Its
  `UnattendedInstallConfig` form is required for Talos >= 1.14 and is
  mutually exclusive with the deprecated `machine.install` block.
- `all/01-hostname.yaml.tpl` is a Go template, rendered once per node.
- Preview the merged result per node with `mise run //talos:render` (writes
  `talos/rendered/`, which is gitignored).
