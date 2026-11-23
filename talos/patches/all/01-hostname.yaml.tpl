# topf uses nodes[].host for display only, so pin the Talos hostname to it
apiVersion: v1alpha1
kind: HostnameConfig
auto: "off"
hostname: "{{ .Node.Host }}"
