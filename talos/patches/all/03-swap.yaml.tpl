{{ if hasKey .Node.Data "swapPassphrase" -}}
# Nodes the provider flags as low-RAM (see talos/nodes-provider): swap + zswap.
# Zswap is inert without a swap device, so everything ships as one branch.
# Machined provisions the LUKS2 partition on config apply. Selector covers
# NVMe, SATA SSDs and virtio disks (VMs); the provider injects the shared
# passphrase from talos/swap.sops.yaml.
apiVersion: v1alpha1
kind: SwapVolumeConfig
name: swap1
provisioning:
  diskSelector:
    match: disk.transport == "nvme" || (disk.transport == "sata" && !disk.rotational) || disk.transport == "virtio"
  minSize: 2GiB
  maxSize: 2GiB
encryption:
  provider: luks2
  cipher: aes-xts-plain64
  keySize: 512
  keys:
    - slot: 0
      static:
        passphrase: {{ .Node.Data.swapPassphrase | quote }}
---
apiVersion: v1alpha1
kind: ZswapConfig
maxPoolPercent: 20
---
# Strategic patch: no kind = base v1alpha1 document.
machine:
  sysctls:
    vm.swappiness: "130"
    vm.page-cluster: "0"
---
apiVersion: v1alpha1
kind: KubeletConfig
config:
  memorySwap:
    swapBehavior: LimitedSwap
{{- end }}
